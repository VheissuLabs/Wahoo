import Cocoa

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
    return NSScreen.screens.compactMap { screen in
      guard
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
        let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
      else { return nil }
      let display = CFUUIDCreateString(nil, uuid)! as String
      let pixel = screen.convertRectFromBacking(CGRect(x: 0, y: 0, width: 1, height: 1)).size
      let area = padding.inset(convert(screen.visibleFrame), pointsPerPixel: pixel)
      return Region(
        display: display, bounds: convert(screen.frame), area: area)
    }
  }
}

// A focused window or drag target may have moved since the last layout pass.
// Check the owner too, since WindowServer can recycle window numbers.
func visibleFrame(of ref: WindowRef) -> CGRect? {
  guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, ref.id) as? [[String: Any]],
    let info = rows.first, info[kCGWindowNumber as String] as? ID == ref.id,
    info[kCGWindowOwnerPID as String] as? pid_t == ref.pid,
    info[kCGWindowLayer as String] as? Int == 0,
    (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
    info[kCGWindowIsOnscreen as String] as? Bool == true,
    let bounds = info[kCGWindowBounds as String] as? NSDictionary,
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

  mutating func incomplete(
    rows: [WindowRow], active: Set<BoardKey>, inspected: Set<ID>
  ) -> Set<BoardKey> {
    var missing = Set<BoardKey>()
    missingApps.removeAll(keepingCapacity: true)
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
      } else if row.visible || !floats(row.app, title: "") {
        missing.insert(row.board)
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
      scene.windows.filter { $0.visible && engine.placement($0) == .tile }.map(\.board))
    let blocked = scene.active.intersection(scene.incomplete).intersection(visible)
    since = since.filter { blocked.contains($0.key) }
    for key in blocked where since[key] == nil { since[key] = now }
    let stable = since.filter { now - $0.value >= 2 }
    // Do one early recheck per new gap, without polling an unresponsive app
    // on every timer tick. Normal scans still run on window events.
    verifyAfter = since.values.map { $0 + 2 }.filter { $0 > now }.min()
    var apps = [Int: Set<String>]()
    for key in stable.keys {
      guard let number = scene.numbers[key.space] else { continue }
      apps[number, default: []].formUnion(coverage.missingApps[key] ?? [])
    }
    desktops = apps.keys.sorted().map { Desktop(number: $0, apps: apps[$0, default: []].sorted()) }
  }
}

// CG supplies actual frame and membership even when AXWindows is empty.
// Skip the transition if there is no stable mapping between displays and Spaces.
struct Inventory: Equatable {
  let areas: [BoardKey: CGRect]
  let numbers: [UInt64: Int]
  let screenBounds: [String: CGRect]
  let active: Set<BoardKey>
  let owners: [ID: Int32]
  let rows: [WindowRow]
  let front: Int32?

  init?(screens: [Region], onlyPIDs: Set<Int32>? = nil) {
    guard !screens.isEmpty, let groups = displays() as? [[String: Any]], !groups.isEmpty,
      let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], 0)
        as? [[String: Any]]
    else { return nil }
    var active = Set<BoardKey>()
    var areas = [BoardKey: CGRect]()
    var homes = [UInt64: [Region]]()
    var numbers = [UInt64: Int]()
    var number = 0
    for group in groups {
      guard let current = group["Current Space"] as? [String: Any],
        let id = current["id64"] as? UInt64,
        let spaces = group["Spaces"] as? [[String: Any]]
      else { return nil }
      let label = (group["Display Identifier"] as? String ?? "").lowercased()
      let matches =
        groups.count == 1 ? screens : screens.filter { $0.display.lowercased() == label }
      guard !matches.isEmpty else { return nil }
      for space in spaces {
        // Match nativeDesktops() using this same inventory. A second query
        // could see a different order during a display or Space transition.
        number += 1
        guard space["type"] as? Int == 0 else { continue }
        guard let sid = space["id64"] as? UInt64, sid > 0 else { continue }
        numbers[sid] = number
        homes[sid] = matches
        for region in matches {
          let key = BoardKey(display: region.display, space: sid)
          areas[key] = region.area
          if sid == id { active.insert(key) }
        }
      }
    }
    var rows = [WindowRow]()
    var owners = [ID: Int32]()
    let apps = Dictionary(
      uniqueKeysWithValues: NSWorkspace.shared.runningApplications
        .filter {
          ($0.activationPolicy == .regular || onlyPIDs?.contains($0.processIdentifier) == true)
            && !$0.isTerminated && $0.processIdentifier > 0
        }
        .map { ($0.processIdentifier, $0) })
    for info in windows {
      guard info[kCGWindowLayer as String] as? Int == 0,
        let pid = info[kCGWindowOwnerPID as String] as? Int32,
        onlyPIDs?.contains(pid) != false,
        let app = apps[pid], let id = info[kCGWindowNumber as String] as? ID, id > 0
      else { continue }
      owners[id] = pid
      guard !app.isHidden, (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
        let data = info[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: data),
        frame.width >= 100, frame.height >= 60, let membership = nativeMembership(id),
        membership.count == 1,
        let sid = membership.first, let candidates = homes[sid],
        let screen = candidates.max(by: { a, b in
          let x = a.bounds.intersection(frame)
          let y = b.bounds.intersection(frame)
          return x.width * x.height < y.width * y.height
        })
      else { continue }
      let board = BoardKey(display: screen.display, space: sid)
      let visible = info[kCGWindowIsOnscreen as String] as? Bool == true && active.contains(board)
      rows.append(
        WindowRow(
          ref: WindowRef(id: id, pid: pid), app: app.localizedName ?? "",
          bundle: app.bundleIdentifier ?? "",
          board: board, frame: frame, visible: visible))
    }
    screenBounds = Dictionary(
      screens.map { ($0.display, $0.bounds) }, uniquingKeysWith: { a, _ in a })
    self.areas = areas
    self.numbers = numbers
    self.active = active
    self.rows = rows
    self.owners = owners
    front = NSWorkspace.shared.frontmostApplication?.processIdentifier
  }

  func snapshot(_ access: WindowAccess) -> TileSnapshot? {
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
      rows: rows, active: active, inspected: Set(details.keys))
    let list = rows.compactMap { row -> TileWindow? in
      guard let detail = details[row.ref.id], detail.eligible else { return nil }
      let name = WindowName(app: row.app, bundle: row.bundle, title: detail.title ?? "")
      return TileWindow(
        id: row.ref.id, pid: row.ref.pid, name: name, board: row.board, frame: row.frame,
        resizable: detail.resizable == true, visible: row.visible)
    }
    let focus = list.first { $0.id == inspection.focus && $0.pid == front && $0.visible }?.id
    return TileSnapshot(
      areas: areas, windows: list, owners: owners, focused: focus, incomplete: incomplete,
      displays: screenBounds, numbers: numbers, active: active)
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
  let name = WindowName(
    app: app.localizedName ?? "", bundle: app.bundleIdentifier ?? "", title: detail.title ?? "")
  return TileWindow(
    id: w.id, pid: ref.pid, name: name, board: BoardKey(display: "", space: w.spaces[0]),
    frame: .zero, resizable: detail.resizable == true, visible: true)
}
