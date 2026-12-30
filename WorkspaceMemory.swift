import Foundation

enum WorkspaceMode: String, CaseIterable {
  case off, stay, restore, follow

  var label: String {
    switch self {
    case .off: "Off"
    case .stay: "Keep on current desktop"
    case .restore: "Return when safe"
    case .follow: "Return and follow"
    }
  }
}

struct WorkspaceStatus: Equatable {
  var hasFile = false
  var setups = 0
  var warning: String?
}

struct WorkspaceReturn: Equatable {
  let window: WindowRef
  let source: BoardKey
  let destination: BoardKey

  enum Action { case keep, move, follow }

  // Decide at the last inspection, since focus can change during launch. A
  // visible destination on another display doesn't need a Space switch.
  func action(mode: WorkspaceMode, frontmost: Int32?, focused: ID?) -> Action {
    switch mode {
    case .off, .stay: return .keep
    case .restore: return .move
    case .follow:
      guard source.display == destination.display, frontmost == window.pid else { return .move }
      // An active app with no confirmed focus may have a sheet or panel up.
      return focused == window.id ? .follow : .keep
    }
  }

  // A number is only a way to ask Mission Control for a Space. The two
  // Space identities must still match what Workspace Memory inspected.
  func followTarget(in scene: TileSnapshot, desktops: [Desktop]) -> Desktop? {
    guard source.display == destination.display, source.space != destination.space,
      let from = desktops.first(where: { $0.id == source.space }), from.ordinary, from.active,
      let to = desktops.first(where: { $0.id == destination.space }), to.ordinary, !to.active,
      from.display == to.display, let start = from.uuid, let end = to.uuid, start != end,
      scene.spaceUUIDs[source.space] == start, scene.spaceUUIDs[destination.space] == end,
      scene.numbers[destination.space] == to.number
    else { return nil }
    return to
  }
}

// A missing UUID, duplicate UUID or incomplete inspection is never a
// reason to fall back to a desktop number or a window's title.
struct WorkspaceContext {
  let setup: WorkspaceSetup
  let addresses: [BoardKey: WorkspaceDesktop]
  let apps: [String: WindowRef]
  let duplicates: Set<String>

  init?(_ scene: TileSnapshot) {
    guard let setup = WorkspaceSetup(scene) else { return nil }
    self.setup = setup
    let spaces = Dictionary(grouping: scene.spaceUUIDs.keys, by: { scene.spaceUUIDs[$0] })
    var addresses = [BoardKey: WorkspaceDesktop]()
    for (key, area) in scene.areas where !area.isEmpty {
      guard let uuid = scene.spaceUUIDs[key.space], spaces[uuid]?.count == 1,
        scene.numbers[key.space] != nil
      else { continue }
      addresses[key] = WorkspaceDesktop(display: key.display, space: uuid)
    }
    self.addresses = addresses
    let groups = Dictionary(grouping: scene.windows, by: \.name.bundle)
    duplicates = Set(groups.filter { $0.value.count > 1 }.keys)
    var apps = [String: WindowRef]()
    for (bundle, windows) in groups {
      guard windows.count == 1, let w = windows.first, validWorkspaceApp(bundle),
        !scene.ambiguousApps.contains(bundle), w.resizable, scene.owners[w.id] == w.pid,
        addresses[w.board] != nil, !scene.incomplete.contains(w.board),
        w.visible || !scene.active.contains(w.board),
        w.name.isBrowser || !settingsTitle(w.name.title, app: w.name.app)
      else { continue }
      apps[bundle] = w.ref
    }
    self.apps = apps
  }
}

// Owned by the layout queue. One pass may restore a newly identified
// window or learn a deliberate change. It never continuously enforces a
// recorded layout against the user's subsequent edits.
final class WorkspaceMemory {
  private struct Pending {
    let move: WorkspaceReturn
    let app: String
    let source: WorkspaceDesktop
    let destination: WorkspaceDesktop
    let due: TimeInterval
    let initial: CGRect
  }
  private let store: WorkspaceStore
  private(set) var mode = WorkspaceMode.off
  private(set) var status = WorkspaceStatus() {
    didSet { if oldValue != status { update?(status) } }
  }
  var update: ((WorkspaceStatus) -> Void)?
  private var archive: WorkspaceArchive?
  private var setup: WorkspaceSetup?
  private var seen = Set<WindowRef>()
  private var missingSince = [WindowRef: TimeInterval]()
  private var arrivals = [WindowRef: BoardKey]()
  private var spaceDrag = false
  private var pending = [WindowRef: Pending]()
  // A failed follow is not a request to relearn the app's home. Protect it
  // until this window moves, closes or the user edits the arrangement.
  private var kept = [WindowRef: BoardKey]()
  private var sources = Set<BoardKey>()
  private var writeAfter: TimeInterval?

  init(store: WorkspaceStore = .local) {
    self.store = store
  }

  private func resetTracking() {
    seen.removeAll()
    missingSince.removeAll()
    arrivals.removeAll()
    pending.removeAll()
    sources.removeAll()
    kept.removeAll()
  }

  func configure(_ next: WorkspaceMode) {
    if next == .off {
      archive = nil
      setup = nil
      resetTracking()
      spaceDrag = false
      writeAfter = nil
      mode = .off
      status = WorkspaceStatus(hasFile: store.exists)
      return
    }
    if next != mode {
      cancelReturns()
      kept.removeAll()
    }
    mode = next
    guard archive == nil else { return }
    do {
      let saved = try store.load()
      archive = saved
      status = WorkspaceStatus(hasFile: store.exists, setups: saved.profiles.count)
    } catch {
      status = WorkspaceStatus(
        hasFile: store.exists,
        warning: "Wahoo couldn’t read saved workspaces. Memory is paused to protect the file.")
    }
  }

  func forget() {
    guard mode == .off else { return }
    do {
      try store.forget()
      status = WorkspaceStatus()
    } catch {
      status.warning =
        "Wahoo couldn’t delete saved workspaces. Check Application Support and try again."
    }
  }

  func flush(now: TimeInterval = ProcessInfo.processInfo.systemUptime, force: Bool = false) {
    guard let archive, let writeAfter, force || now >= writeAfter else { return }
    do {
      try store.save(archive)
      self.writeAfter = nil
      status = WorkspaceStatus(hasFile: true, setups: archive.profiles.count)
    } catch {
      self.writeAfter = now + 30
      status.warning =
        "Wahoo couldn’t save this workspace. Check Application Support and available space."
    }
  }

  var enabled: Bool { archive != nil }

  func due(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
    pending.values.contains { now >= $0.due }
  }

  func cancelReturns() {
    seen.formUnion(pending.keys)
    pending.removeAll()
  }

  func draggedAcrossSpaces() {
    guard enabled else { return }
    cancelReturns()
    // The first inspection after mouse-up may be the first time we
    // can identify a window that was dragged immediately after launch.
    spaceDrag = true
  }

  func keptInPlace(_ move: WorkspaceReturn) {
    kept[move.window] = move.source
  }

  // Mission Control can temporarily omit a window during a drag. Carry
  // only its exact process/window pair through that gap. A new owner or a
  // new window number is a different window, even for the same app.
  private func trackWindows(_ owners: [ID: Int32], now: TimeInterval) {
    for ref in seen {
      if let pid = owners[ref.id] {
        missingSince[ref] = nil
        if pid == ref.pid { continue }
      } else {
        let start = missingSince[ref] ?? now
        missingSince[ref] = start
        if now - start < 4 { continue }
      }
      seen.remove(ref)
      missingSince[ref] = nil
      arrivals[ref] = nil
      kept[ref] = nil
    }
  }

  // Allow siblings and launch panels to settle unless following focus. An
  // explicit move or a second window cancels it. Never retry an attempted
  // transfer, even if macOS refused or only partially completed it.
  func nextReturn(
    in scene: TileSnapshot, context: WorkspaceContext, engine: TileEngine,
    editing: Bool = false, action: LayoutAction? = nil, frontmost: Int32? = nil,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> WorkspaceReturn? {
    guard enabled else { return nil }
    if setup != context.setup {
      setup = context.setup
      resetTracking()
    }
    trackWindows(scene.owners, now: now)
    let focusing = if case .focus = action { true } else { false }
    if editing || spaceDrag || (action != nil && !focusing) {
      spaceDrag = false
      cancelReturns()
      arrivals.removeAll()
      sources.removeAll()
      kept.removeAll()
      seen.formUnion(scene.windows.map(\.ref))
      return nil
    }
    guard mode == .restore || mode == .follow, let profile = profile(for: context) else {
      return nil
    }
    let windows = scene.byID
    kept = kept.filter { ref, board in (windows[ref.id]?.board ?? board) == board }
    pending = pending.filter { ref, candidate in
      // A blocked inspection must not turn into a surprise move long
      // after the user has started working in the reopened window.
      guard now <= candidate.due + 3, let w = windows[ref.id], w.ref == ref,
        w.name.bundle == candidate.app, w.board == candidate.move.source,
        w.visible, context.apps[w.name.bundle] == ref,
        scene.active.contains(w.board), !scene.incomplete.contains(candidate.move.destination),
        context.addresses[candidate.move.destination] == candidate.destination,
        context.addresses[w.board] == candidate.source,
        engine.placement(w, in: scene) == .tile || w.frame.near(candidate.initial)
      else { return false }
      return true
    }
    for w in scene.windows where w.visible && !seen.contains(w.ref) && pending[w.ref] == nil {
      guard context.apps[w.name.bundle] == w.ref, scene.active.contains(w.board),
        let source = context.addresses[w.board],
        let home = profile.homes.first(where: { $0.app == w.name.bundle }),
        let target = context.addresses.first(where: { $0.value == home.desktop })?.key,
        target != w.board, !scene.incomplete.contains(target),
        target.display == w.board.display || scene.active.contains(target)
      else { continue }
      pending[w.ref] = Pending(
        move: WorkspaceReturn(window: w.ref, source: w.board, destination: target),
        app: w.name.bundle, source: source, destination: home.desktop,
        due: now + 0.75, initial: w.frame)
    }
    // Let a directional focus command run first, then decide whether to
    // follow based on the next inspection of the actual focused window.
    guard !focusing else { return nil }
    // Prioritize the focused app even if it first appeared in the background.
    let foreground = pending.values.first {
      $0.move.action(mode: mode, frontmost: frontmost, focused: scene.focused) == .follow
    }
    guard
      let next = foreground
        ?? pending.values.filter({ now >= $0.due }).min(by: {
          $0.move.window.id < $1.move.window.id
        })
    else { return nil }
    pending[next.move.window] = nil
    seen.insert(next.move.window)
    return next.move
  }

  func returned(_ move: WorkspaceReturn) {
    // The source may have briefly tiled the returning app alongside a
    // saved pair. Restore that pair too, even though neither window is new.
    sources.insert(move.source)
    // Restore the destination once, without making an already returned
    // window eligible for a second transfer if the user moves it again.
    seen.insert(move.window)
    arrivals[move.window] = move.destination
  }

  private func profile(for context: WorkspaceContext) -> WorkspaceArchive.Profile? {
    archive?.profiles.first(where: { $0.setup == context.setup })
  }

  func restoration(in scene: TileSnapshot, context: WorkspaceContext, engine: TileEngine)
    -> WorkspaceRestore
  {
    var result = WorkspaceRestore()
    guard enabled else { return result }
    // Count ambiguous siblings as seen even when one closes a moment later.
    // Wait for a complete board before consuming a real restoration.
    var fresh = Set(context.apps.values).subtracting(seen)
    for w in scene.windows where !scene.incomplete.contains(w.board) {
      if arrivals.removeValue(forKey: w.ref) == w.board, context.apps[w.name.bundle] == w.ref {
        fresh.insert(w.ref)
      }
      seen.insert(w.ref)
    }
    let ready = sources.subtracting(scene.incomplete)
    sources.subtract(ready)
    guard !fresh.isEmpty || !ready.isEmpty, let profile = profile(for: context) else {
      return result
    }
    for (key, windows) in Dictionary(grouping: scene.windows, by: \.board) {
      guard let address = context.addresses[key], let area = scene.areas[key],
        !scene.incomplete.contains(key)
      else { continue }
      for w in windows where fresh.contains(w.ref) && engine.placement(w, in: scene) == .float {
        if let frame = profile.homes.first(where: {
          $0.app == w.name.bundle && $0.desktop == address
        })?.floating {
          result.floats[w.ref] = frame.frame(in: area)
        }
      }
      let tiles = windows.filter { engine.placement($0, in: scene) == .tile }
      guard tiles.count > 1,
        ready.contains(key) || tiles.contains(where: { fresh.contains($0.ref) }),
        tiles.allSatisfy({ context.apps[$0.name.bundle] == $0.ref && pending[$0.ref] == nil })
      else { continue }
      let ids = Dictionary(uniqueKeysWithValues: tiles.map { ($0.name.bundle, $0.id) })
      let layout = engine.layout(for: key, in: scene)
      for saved in profile.layouts where saved.desktop == address {
        if let group = saved.resolve(ids, layout: layout, engine: engine) {
          result.boards[key] = group
          break
        }
      }
    }
    return result
  }

  // Only learn verified geometry. Inactive desktops can be restored when
  // complete, but a transient offscreen AX result must never overwrite one.
  func record(
    _ scene: TileSnapshot, context: WorkspaceContext, engine: TileEngine,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) {
    guard enabled, setup == context.setup else { return }
    let existing = profile(for: context)
    var profile = existing ?? WorkspaceArchive.Profile(setup: context.setup)
    if !context.duplicates.isEmpty {
      profile.homes.removeAll { context.duplicates.contains($0.app) }
      profile.layouts.removeAll { !context.duplicates.isDisjoint(with: $0.apps) }
    }
    let groups = Dictionary(grouping: scene.windows, by: \.board)
    for key in scene.active {
      guard !scene.incomplete.contains(key), let address = context.addresses[key],
        let area = scene.areas[key], let windows = groups[key], let board = engine.boards[key],
        engine.maximized[key] == nil
      else { continue }
      let tiles = windows.filter { engine.placement($0, in: scene) == .tile }
      var names = [ID: String]()
      for w in windows where w.visible && pending[w.ref] == nil && kept[w.ref] == nil {
        let bundle = w.name.bundle
        guard context.apps[bundle] == w.ref else { continue }
        let floating: WorkspaceFrame?
        if engine.placement(w, in: scene) == .tile {
          guard engine.targets[w.id]?.near(w.frame) == true else { continue }
          names[w.id] = bundle
          floating = nil
        } else {
          guard let frame = WorkspaceFrame(w.frame, in: area) else { continue }
          floating = frame
        }
        profile.remember(.init(app: bundle, desktop: address, floating: floating))
      }
      if names.count == tiles.count,
        let layout = WorkspaceLayout(
          board: board, desktop: address, direction: engine.pinwheelDirection, names: names)
      {
        profile.remember(layout)
      }
    }
    guard profile != existing else { return }
    if profile.homes.isEmpty && profile.layouts.isEmpty {
      guard existing != nil else { return }
      archive?.profiles.removeAll { $0.setup == context.setup }
    } else {
      archive?.remember(profile)
    }
    // Flush on the next normal timer tick after the burst, or on quit.
    if writeAfter == nil { writeAfter = now + 1.5 }
  }
}
