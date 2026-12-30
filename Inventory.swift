import Cocoa

// AppKit can retain a Dock-sized inset after the Dock hides. Keep the
// work area stable even when the user briefly reveals an auto-hidden Dock.
enum AutoHiddenDock: String {
  case left, right, bottom

  static var current: Self? {
    let domain = "com.apple.dock" as CFString
    guard CFPreferencesCopyAppValue("autohide" as CFString, domain) as? Bool == true
    else { return nil }
    let orientation = CFPreferencesCopyAppValue("orientation" as CFString, domain) as? String
    return Self(rawValue: orientation ?? "bottom")
  }

  // AppKit coordinates, before converting to the tiler's top-left origin.
  func reclaim(in visible: CGRect, screen: CGRect, safe: NSEdgeInsets) -> CGRect {
    var result = visible
    switch self {
    case .left:
      let gain = max(0, visible.minX - screen.minX - safe.left)
      result.origin.x -= gain
      result.size.width += gain
    case .right:
      result.size.width += max(0, screen.maxX - safe.right - visible.maxX)
    case .bottom:
      let gain = max(0, visible.minY - screen.minY - safe.bottom)
      result.origin.y -= gain
      result.size.height += gain
    }
    return result
  }
}

extension NSScreen {
  func workArea(dock: AutoHiddenDock?) -> CGRect {
    let visible = visibleFrame
    return dock?.reclaim(in: visible, screen: frame, safe: safeAreaInsets) ?? visible
  }
}

struct Region: Equatable {
  let display: String
  let bounds: CGRect
  let area: CGRect

  static func screens(padding: EdgePadding = .uniform(Int(defaultGap))) -> [Region] {
    guard let primary = NSScreen.screens.first else { return [] }
    func convert(_ frame: CGRect) -> CGRect {
      CGRect(
        x: frame.minX, y: primary.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
    }
    let dock = AutoHiddenDock.current
    return NSScreen.screens.compactMap { screen in
      guard
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
        let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
      else { return nil }
      let display = CFUUIDCreateString(nil, uuid)! as String
      let pixel = screen.convertRectFromBacking(CGRect(x: 0, y: 0, width: 1, height: 1)).size
      let area = padding.inset(convert(screen.workArea(dock: dock)), pointsPerPixel: pixel)
      return Region(
        display: display, bounds: convert(screen.frame), area: area)
    }
  }
}

// A focused window or drag target may have moved since the last layout pass.
// Check the owner too, since WindowServer can recycle window numbers.
func visibleFrame(of ref: WindowRef) -> CGRect? {
  guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, ref.id) as? [NSDictionary],
    let info = rows.first, info[kCGWindowNumber] as? ID == ref.id,
    info[kCGWindowOwnerPID] as? pid_t == ref.pid,
    info[kCGWindowLayer] as? Int == 0,
    (info[kCGWindowAlpha] as? Double ?? 1) > 0,
    info[kCGWindowIsOnscreen] as? Bool == true,
    let bounds = info[kCGWindowBounds] as? NSDictionary,
    let frame = CGRect(dictionaryRepresentation: bounds), !frame.isEmpty
  else { return nil }
  return frame
}

struct WindowRow: Equatable {
  let ref: WindowRef
  let app: String
  let bundle: String
  let board: BoardKey
  let frame: CGRect
  let visible: Bool
}

// WindowServer can retain an invisible surface (such as a closed panel) on
// the active desktop after its owner has removed it from Accessibility. A
// readable sibling on that desktop distinguishes it from a missing AX app.
struct WindowCoverage {
  private var hidden = [WindowRef: BoardKey]()
  private(set) var missingApps = [BoardKey: Set<String>]()
  private(set) var missingVisible = Set<WindowRef>()

  mutating func incomplete(
    rows: [WindowRow], active: Set<BoardKey>, inspected: Set<ID>, rules: Rules = Rules()
  ) -> Set<BoardKey> {
    var missing = Set<BoardKey>()
    missingApps.removeAll(keepingCapacity: true)
    missingVisible.removeAll(keepingCapacity: true)
    var next = [WindowRef: BoardKey]()
    for row in rows where !inspected.contains(row.ref.id) {
      // Remember only while the exact same owner, ID and Space are hidden.
      // An unknown window first seen on an inactive Space may be a real tile.
      if !row.visible
        && (hidden[row.ref] == row.board
          || (active.contains(row.board)
            && rows.contains(where: {
              $0.visible && $0.board == row.board && $0.ref.pid == row.ref.pid
                && inspected.contains($0.ref.id)
            })))
      {
        next[row.ref] = row.board
      } else if !row.visible && active.contains(row.board) {
        // Closing the last window can leave an offscreen surface with no
        // AX sibling. Skip it for this scan only. On an inactive Space,
        // offscreen status alone cannot distinguish a panel from a tile.
        continue
      } else {
        // An unseen window on an inactive Space can be skipped if its app always floats.
        // A title-specific tile exception still needs inspection.
        if !row.visible {
          let name = WindowName(app: row.app, bundle: row.bundle, title: "")
          if rules.rule(for: name, byTitle: false)?.placement == .float,
            !rules.entries.contains(where: { $0.key == name.key && $0.placement == .tile })
          {
            continue
          }
        }
        missing.insert(row.board)
        if row.visible && active.contains(row.board) { missingVisible.insert(row.ref) }
        // The row has the owner even if AX couldn't provide the window.
        // Keep names in memory for the local explanation only.
        if active.contains(row.board), !row.app.isEmpty {
          missingApps[row.board, default: []].insert(row.app)
        }
      }
    }
    hidden = next
    return missing
  }
}

// A launch can precede the first WindowServer row. A visible row can in
// turn precede Accessibility without any change to its ID or frame.
struct WindowDiscovery {
  struct Retry: Equatable {
    let delay: TimeInterval
    let inspect: Bool
  }

  private static let offsets = [0.06, 0.14, 0.28, 0.50, 0.85, 1.35]
  private var launches = [Int32: TimeInterval]()
  private var waiting = [WindowRef: TimeInterval]()

  mutating func launched(_ pid: Int32, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
    if launches[pid] == nil { launches[pid] = now }
  }

  mutating func retry(
    found: Set<Int32>, missing: Set<WindowRef>,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> Retry? {
    // Absolute offsets prevent unrelated events from restarting the burst.
    // Keep exhausted IDs until they disappear or become accessible.
    guard !launches.isEmpty || !waiting.isEmpty || !missing.isEmpty else { return nil }
    func next(_ start: TimeInterval) -> TimeInterval? {
      Self.offsets.lazy.map { start + $0 }.first { $0 > now }
    }
    launches = launches.filter { !found.contains($0.key) && next($0.value) != nil }
    waiting = waiting.filter { missing.contains($0.key) }
    for ref in missing {
      launches[ref.pid] = nil
      if waiting[ref] == nil { waiting[ref] = now }
    }
    let app = launches.values.compactMap(next).min()
    let window = waiting.values.compactMap(next).min()
    guard let deadline = [app, window].compactMap({ $0 }).min() else { return nil }
    return Retry(delay: deadline - now, inspect: window == deadline)
  }
}

// Wait through normal app launches, popovers and Space animations. A real
// gap should have an explanation, without nagging about inactive desktops.
struct DeferredLayouts {
  static let message = "Waiting for window details"
  struct Desktop: Equatable {
    let number: Int
    let apps: [String]
    var label: String {
      let value = "Desktop \(number)"
      return apps.isEmpty ? value : value + " · " + apps.joined(separator: ", ")
    }
  }
  private var since = [BoardKey: TimeInterval]()
  private(set) var desktops = [Desktop]()
  private var verifyAfter: TimeInterval?

  func shouldVerify(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
    verifyAfter.map { now >= $0 } ?? false
  }

  mutating func inspect(
    _ scene: TileSnapshot, engine: TileEngine, coverage: WindowCoverage,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) {
    let visible = Set(
      scene.windows.filter { $0.visible && engine.placement($0, in: scene) == .tile }.map(\.board))
    let blocked = scene.active.intersection(scene.incomplete).intersection(visible)
    since = since.filter { blocked.contains($0.key) }
    for key in blocked where since[key] == nil { since[key] = now }
    let stable = since.filter { now - $0.value >= 2 }
    // Do one early recheck per new gap, without polling an unresponsive app
    // on every timer tick. Normal scans still run on window events.
    verifyAfter = since.values.map { $0 + 2 }.filter { $0 > now }.min()
    desktops = Self.details(for: Set(stable.keys), in: scene, coverage: coverage)
  }

  static func details(for boards: Set<BoardKey>, in scene: TileSnapshot, coverage: WindowCoverage)
    -> [Desktop]
  {
    var apps = [Int: Set<String>]()
    for key in boards {
      guard let number = scene.numbers[key.space] else { continue }
      apps[number, default: []].formUnion(coverage.missingApps[key] ?? [])
    }
    return apps.keys.sorted().map { Desktop(number: $0, apps: apps[$0, default: []].sorted()) }
  }
}

// CG supplies actual frame and membership even when AXWindows is empty.
// Skip the transition if there is no stable mapping between displays and Spaces.
struct Inventory: Equatable {
  let overviewID: ID?

  // The Dock can keep a display-sized layer 20 window on an idle desktop.
  // Track the temporary overview surface instead. Its owner and layer vary
  // across systems, so use the observed pair rather than the OS version.
  static func overviewSurface(_ info: NSDictionary, screens: [Region]) -> ID? {
    guard let layer = info[kCGWindowLayer] as? Int, layer == 18 || layer == 19,
      info[kCGWindowOwnerName] as? String == (layer == 18 ? "Dock" : "WindowManager"),
      info[kCGWindowIsOnscreen] as? Bool == true,
      let data = info[kCGWindowBounds] as? NSDictionary,
      let frame = CGRect(dictionaryRepresentation: data),
      screens.contains(where: { $0.bounds.near(frame) })
    else { return nil }
    return info[kCGWindowNumber] as? ID
  }

  // Most samples read a single window. Only search for the overview surface
  // when the focused window changes geometry or that surface disappears.
  static func overviewSample(_ id: ID?, target: FocusTarget?, frame: CGRect?, screens: [Region])
    -> ID?
  {
    if let id {
      guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [NSDictionary]
      else { return id }
      if let row = rows.first, overviewSurface(row, screens: screens) == id { return id }
    } else if let target, let frame,
      !target.needsOverviewCheck(frame)
    {
      return nil
    }
    guard
      let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
        as? [NSDictionary]
    else { return id }
    return rows.lazy.compactMap { overviewSurface($0, screens: screens) }.first
  }

  let areas: [BoardKey: CGRect]
  let numbers: [UInt64: Int]
  let spaceUUIDs: [UInt64: UUID]
  let ambiguousApps: Set<String>
  let screenBounds: [String: CGRect]
  let active: Set<BoardKey>
  let owners: [ID: Int32]
  let rows: [WindowRow]
  let front: Int32?

  init?(screens: [Region], onlyPIDs: Set<Int32>? = nil) {
    // Keep WindowServer dictionaries native to avoid bridging every field on each poll.
    guard !screens.isEmpty, let groups = displays() as? [[String: Any]], !groups.isEmpty,
      let desktops = Desktop.indexed(groups),
      let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], 0)
        as? [NSDictionary]
    else { return nil }
    var active = Set<BoardKey>()
    var areas = [BoardKey: CGRect]()
    var homes = [UInt64: [Region]]()
    var numbers = [UInt64: Int]()
    var uuids = [UInt64: UUID]()
    // Resolve display bounds and desktop numbers from one SkyLight snapshot.
    let regions = groups.map { group in
      let label = (group["Display Identifier"] as? String ?? "").lowercased()
      return groups.count == 1 ? screens : screens.filter { $0.display.lowercased() == label }
    }
    guard regions.allSatisfy({ !$0.isEmpty }) else { return nil }
    for desktop in desktops {
      guard let number = desktop.number else { continue }
      let matches = regions[desktop.display]
      numbers[desktop.id] = number
      uuids[desktop.id] = desktop.uuid
      homes[desktop.id] = matches
      for region in matches {
        let key = BoardKey(display: region.display, space: desktop.id)
        areas[key] = region.area
        if desktop.active { active.insert(key) }
      }
    }
    var rows = [WindowRow]()
    var owners = [ID: Int32]()
    var ambiguous = Set<String>()
    var apps = [Int32: NSRunningApplication]()
    for app in NSWorkspace.shared.runningApplications {
      guard app.activationPolicy == .regular || onlyPIDs?.contains(app.processIdentifier) == true,
        !app.isTerminated
      else { continue }
      let pid = app.processIdentifier
      if pid > 0 { apps[pid] = app }
    }
    var overview: ID?
    for info in windows {
      let layer = info[kCGWindowLayer] as? Int
      if overview == nil && (layer == 18 || layer == 19) {
        overview = Self.overviewSurface(info, screens: screens)
      }
      guard layer == 0,
        let pid = info[kCGWindowOwnerPID] as? Int32,
        onlyPIDs?.contains(pid) != false,
        let app = apps[pid], let id = info[kCGWindowNumber] as? ID, id > 0
      else { continue }
      owners[id] = pid
      guard !app.isHidden, (info[kCGWindowAlpha] as? Double ?? 1) > 0,
        let data = info[kCGWindowBounds] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: data),
        frame.width >= 100, frame.height >= 60
      else { continue }
      guard let membership = nativeMembership(id) else {
        if let bundle = app.bundleIdentifier { ambiguous.insert(bundle) }
        continue
      }
      if membership.isEmpty { continue }
      guard membership.count == 1,
        let sid = membership.first, let candidates = homes[sid],
        let screen = candidates.max(by: { a, b in
          let x = a.bounds.intersection(frame)
          let y = b.bounds.intersection(frame)
          return x.width * x.height < y.width * y.height
        })
      else {
        // A fullscreen or sticky sibling is invisible to the tiler but
        // still makes the app unsafe to recognize as a single window.
        if let bundle = app.bundleIdentifier { ambiguous.insert(bundle) }
        continue
      }
      let board = BoardKey(display: screen.display, space: sid)
      let visible = info[kCGWindowIsOnscreen] as? Bool == true && active.contains(board)
      rows.append(
        WindowRow(
          ref: WindowRef(id: id, pid: pid), app: app.localizedName ?? "",
          bundle: app.bundleIdentifier ?? "",
          board: board, frame: frame, visible: visible))
    }
    screenBounds = Dictionary(
      screens.map { ($0.display, $0.bounds) }, uniquingKeysWith: { a, _ in a })
    self.overviewID = overview
    self.areas = areas
    self.numbers = numbers
    self.spaceUUIDs = uuids
    self.ambiguousApps = ambiguous
    self.active = active
    self.rows = rows
    self.owners = owners
    front = NSWorkspace.shared.frontmostApplication?.processIdentifier
  }

  func snapshot(_ access: WindowAccess, rules: Rules = Rules()) -> TileSnapshot? {
    let inspection: Inspection
    if rows.isEmpty {
      inspection = Inspection(focus: nil, windows: [])
    } else {
      guard let result = access.inspect(rows.map(\.ref), complete: true) else { return nil }
      inspection = result
    }
    let details = Dictionary(
      (inspection.windows ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let incomplete = access.coverage.incomplete(
      rows: rows, active: active, inspected: Set(details.keys), rules: rules)
    let list = rows.compactMap { row -> TileWindow? in
      guard let detail = details[row.ref.id], detail.eligible else { return nil }
      let name = access.name(for: row.ref, app: row.app, bundle: row.bundle, title: detail.title)
      return TileWindow(
        id: row.ref.id, pid: row.ref.pid, name: name, board: row.board, frame: row.frame,
        resizable: detail.resizable == true, visible: row.visible)
    }
    let focus = list.first { $0.id == inspection.focus && $0.pid == front && $0.visible }?.id
    var ambiguous = ambiguousApps
    for row in rows
    where details[row.ref.id] == nil && (row.visible || incomplete.contains(row.board)) {
      ambiguous.insert(row.bundle)
    }
    return TileSnapshot(
      areas: areas, windows: list, owners: owners, focused: focus, incomplete: incomplete,
      displays: screenBounds, numbers: numbers, active: active,
      spaceUUIDs: spaceUUIDs, ambiguousApps: ambiguous)
  }
}

func frontWindow(_ app: NSRunningApplication, window w: DesktopWindow, access: WindowAccess)
  -> TileWindow?
{
  guard app.activationPolicy == .regular,
    w.spaces.count == 1
  else { return nil }
  let ref = WindowRef(id: w.id, pid: app.processIdentifier)
  guard let result = access.inspect([ref]),
    result.focus == nil || result.focus == 0 || result.focus == ref.id,
    let detail = result.windows?.first(where: { $0.id == ref.id && $0.eligible })
  else { return nil }
  let name = access.name(
    for: ref, app: app.localizedName ?? "", bundle: app.bundleIdentifier ?? "", title: detail.title)
  return TileWindow(
    id: w.id, pid: ref.pid, name: name, board: BoardKey(display: "", space: w.spaces[0]),
    frame: .zero, resizable: detail.resizable == true, visible: true)
}
