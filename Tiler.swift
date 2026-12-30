import Cocoa

// Every scan, command and Space move runs on the same serial queue. AppKit
// supplies screen geometry on its main thread before dispatching work here.
final class Tiler {
  private let access: WindowAccess
  private let onlyPIDs: Set<Int32>?
  private let memory: WorkspaceMemory?
  private(set) var engine: TileEngine
  private var lastInventory: Inventory? {
    didSet {
      knownWindowPIDs.removeAll(keepingCapacity: true)
      if let lastInventory {
        for row in lastInventory.rows where row.visible {
          knownWindowPIDs.insert(row.ref.pid)
        }
      }
    }
  }
  // Only aggregate data from the last automatic scan leaves the tiler queue.
  enum ScanReport: Equatable {
    case pending, sessionUnavailable, mouseDown, desktopsUnavailable, overview, noDesktop,
      windowsUnavailable
    case inspected(
      candidates: Int, standard: Int, resizable: Int, targets: Int, aligned: Int, deferred: Int = 0)

    var summary: String {
      switch self {
      case .pending: return "No scan yet"
      case .sessionUnavailable: return "Desktop session unavailable"
      case .mouseDown: return "Mouse button held"
      case .desktopsUnavailable: return "Desktop inventory unavailable"
      case .overview: return "Mission Control detected"
      case .noDesktop: return "No active ordinary desktop"
      case .windowsUnavailable: return "Cannot read windows"
      case .inspected(
        let candidates, let standard, let resizable, let targets, let aligned, let deferred):
        return
          "Visible candidates \(candidates) · standard \(standard) · resizable \(resizable)\nTile targets \(targets) · matching frames \(aligned) · deferred desktops \(deferred)"
      }
    }
  }
  private(set) var scanReport = ScanReport.pending
  private(set) var overviewID: ID?
  private(set) var lastInspection = Date.distantPast
  private var lastSnapshot: TileSnapshot?
  var windowsWithNeighbors: Set<WindowRef> { lastSnapshot?.windowsWithNeighbors ?? [] }
  private(set) var knownWindowPIDs = Set<Int32>()
  var missingVisible: Set<WindowRef> { access.coverage.missingVisible }
  private var misses = [ID: Miss]()
  private var pending = false
  private var deferred = DeferredLayouts()
  var waitingDesktops: [DeferredLayouts.Desktop] { deferred.desktops }
  private struct Miss {
    let ref: WindowRef
    let board: BoardKey
    let visible: Bool
    let initialSize: CGSize
    let request: CGRect
    let actual: CGRect
    let count: Int
  }

  init(
    access: WindowAccess, rules: Rules, layout: TileLayout = .pinwheel, gap: CGFloat = defaultGap,
    desktopLayouts: [Int: TileLayout] = [:], primaryPanes: [TileLayout: PrimaryPane] = [:],
    pinwheelDirection: PinwheelDirection = .clockwise, scrollStyle: ScrollStyle = .columns,
    recoverPaneSizes: Bool = true, onlyPIDs: Set<Int32>? = nil, memory: WorkspaceMemory? = nil
  ) {
    engine = TileEngine(
      layout: layout, gap: gap, desktopLayouts: desktopLayouts, primaryPanes: primaryPanes,
      pinwheelDirection: pinwheelDirection, scrollStyle: scrollStyle,
      recoverPaneSizes: recoverPaneSizes)
    self.access = access
    self.onlyPIDs = onlyPIDs
    self.memory = memory
    engine.rules = rules
  }

  // Read-only preflight for the live fixtures.
  func prepare(_ screens: [Region]) -> String? {
    guard AXIsProcessTrusted() else {
      return "Allow Wahoo Accessibility"
    }
    guard let inventory = Inventory(screens: screens, onlyPIDs: onlyPIDs),
      let snapshot = inventory.snapshot(access, rules: engine.rules)
    else { return "Cannot read windows" }
    guard snapshot.incomplete.isDisjoint(with: inventory.active) else {
      return "Cannot read all visible windows"
    }
    _ = engine.arrange(snapshot)
    lastSnapshot = snapshot
    return nil
  }

  // A paused or terminated manager must not leave inaccessible windows behind.
  func unparkScroll() {
    guard let scene = lastSnapshot else { return }
    let requests = scene.windows.compactMap { window -> PlacementRequest? in
      guard engine.boards[window.board]?.selectedLayout == .scroll,
        let area = scene.areas[window.board], let frame = engine.targets[window.id],
        !area.contains(frame), nativeMembership(window.id) == [window.board.space]
      else { return nil }
      return PlacementRequest(window.ref, frame.clamped(to: area))
    }
    access.place(requests)
    lastInventory = nil
  }

  func stop() {
    unparkScroll()
    memory?.flush(force: true)
    access.release()
  }

  func invalidateDisplays() {
    memory?.cancelReturns()
    deferred = DeferredLayouts()
    engine.resetTransientLayouts()
    lastInventory = nil
    lastSnapshot = nil
    misses.removeAll()
  }

  func select(
    _ layout: TileLayout, gap: CGFloat? = nil, desktopLayouts: [Int: TileLayout]? = nil,
    primaryPanes: [TileLayout: PrimaryPane]? = nil, pinwheelDirection: PinwheelDirection? = nil,
    scrollStyle: ScrollStyle? = nil
  ) {
    memory?.cancelReturns()
    engine.select(
      layout, desktopLayouts: desktopLayouts, primaryPanes: primaryPanes,
      pinwheelDirection: pinwheelDirection, scrollStyle: scrollStyle)
    if let gap { engine.gap = gap }
    lastInventory = nil
    misses.removeAll()
  }

  func setRules(_ new: Rules, reapply: PlacementRule? = nil) {
    memory?.cancelReturns()
    let old = engine.rules
    let removed = old.entries.filter { !new.entries.contains($0) }
    let added = new.entries.filter { !old.entries.contains($0) }
    var changes = removed + added
    if let reapply { changes.append(reapply) }
    for changed in changes {
      engine.setRules(new, windows: lastSnapshot?.windows ?? [], affected: changed)
    }
    misses.removeAll()
    lastInventory = nil
  }

  struct WindowCommands {
    let placement: Placement
    var canToggle = true
    var canUndo = false
    var canMaximize = false
    var canMakePrimary = false
    var maximized = false
    var sizes = [TileResize]()
  }

  func commands(for ref: WindowRef) -> WindowCommands? {
    guard let lastSnapshot, let w = lastSnapshot.windows.first(where: { $0.ref == ref }),
      !lastSnapshot.incomplete.contains(w.board)
    else { return nil }
    var result = WindowCommands(
      placement: engine.placement(w),
      canToggle: engine.layout(for: w.board, in: lastSnapshot) != .float,
      canUndo: engine.canUndo(w.board), maximized: engine.maximized[w.board] == ref)
    if let board = engine.boards[w.board], engine.targets[ref.id] != nil {
      result.canMaximize = !board.fullWidth && board.tileOrder.count > 1
      if let primary = board.primaryID { result.canMakePrimary = primary != ref.id }
      result.sizes = TileResize.allCases.filter { change in
        var test = board
        return test.adjust(ref.id, by: change, limits: engine.limits)
      }
    }
    return result
  }

  // Read just the potential source and destination frames. Hover never
  // requests AX inspection, writes positions or changes the saved baseline.
  func dropTarget(_ drag: WindowDrag) -> DropTarget? {
    guard let before = lastSnapshot else { return nil }
    func live(_ window: TileWindow) -> TileWindow? {
      guard let frame = visibleFrame(of: window.ref),
        nativeMembership(window.id) == [window.board.space]
      else { return nil }
      var updated = window
      updated.frame = frame
      return updated
    }
    if drag.dragToMaximize && !drag.option {
      for source in before.windows where source.visible {
        guard let tile = engine.targets[source.id], tile.contains(drag.start),
          drag.start.y - tile.minY <= 64,
          let zone = drag.topZone(on: source.board, in: before),
          zone.contains(drag.end) || engine.maximized[source.board] == source.ref,
          engine.maximized[source.board].map({ $0 == source.ref }) ?? true,
          let updated = live(source)
        else { continue }
        var current = before
        current.windows = [updated]
        current.focused = source.id
        if let target = engine.dropTarget(drag, from: before, to: current) { return target }
        if engine.maximized[source.board] == source.ref { return nil }
      }
    }
    if drag.option {
      // A floating window has no tile to hit-test. Match its original frame
      // and project the entire affected desktop using the cached neighbors.
      var current = before
      var changed = false
      for i in before.windows.indices {
        let w = before.windows[i]
        guard w.visible, w.resizable, w.frame.contains(drag.start), engine.placement(w) == .float,
          drag.edge(on: w.board, in: before) != nil, let updated = live(w),
          !updated.frame.near(w.frame, tolerance: 2)
        else { continue }
        current.windows[i] = updated
        changed = true
      }
      if changed { return engine.dropTarget(drag, from: before, to: current) }
    }
    guard drag.behavior == .swap,
      let destination = before.windows.first(where: {
        $0.visible && engine.targets[$0.id]?.contains(drag.end) == true
      }), !before.incomplete.contains(destination.board)
    else { return nil }
    var current = before
    current.windows = before.windows.compactMap { window in
      guard window.visible, window.board == destination.board, window.id != destination.id,
        engine.targets[window.id]?.insetBy(dx: -8, dy: -8).contains(drag.start) == true
      else { return nil }
      return live(window)
    }
    guard !current.windows.isEmpty, let other = live(destination) else { return nil }
    current.windows.append(other)
    return engine.dropTarget(drag, from: before, to: current)
  }

  @discardableResult
  func scan(
    _ screens: [Region], force: Bool = false, drag: WindowDrag? = nil, action: LayoutAction? = nil,
    expected: WindowRef? = nil
  ) -> String? {
    guard desktopSessionAvailable() else {
      scanReport = .sessionUnavailable
      return action == nil ? nil : "Desktop unavailable"
    }
    memory?.flush()
    guard onlyPIDs != nil || NSEvent.pressedMouseButtons == 0 else {
      scanReport = .mouseDown
      return action == nil ? nil : "Mouse button held"
    }
    guard let inventory = Inventory(screens: screens, onlyPIDs: onlyPIDs) else {
      scanReport = .desktopsUnavailable
      return "Waiting for desktops"
    }
    overviewID = onlyPIDs == nil ? inventory.overviewID : nil
    if overviewID != nil {
      // Never teach the layout or workspace memory a Mission Control thumbnail.
      lastInventory = nil
      scanReport = .overview
      return action == nil ? nil : "Exit Mission Control first"
    }
    if inventory.active.isEmpty && onlyPIDs == nil {
      deferred = DeferredLayouts()
      scanReport = .noDesktop
      return action == nil ? nil : "Switch to an ordinary desktop"
    }
    if case .inspected = scanReport,
      action == nil && !force && drag == nil && !pending && !deferred.shouldVerify()
        && memory?.due() != true
        && inventory == lastInventory
        && Date().timeIntervalSince(lastInspection) < 5
    {
      return nil
    }
    guard let snapshot = inventory.snapshot(access, rules: engine.rules) else {
      scanReport = .windowsUnavailable
      return "Cannot read windows"
    }
    let windows = snapshot.byID
    let context = memory?.enabled == true ? WorkspaceContext(snapshot) : nil
    var restoring = WorkspaceRestore()
    if let memory, let context {
      if let move = memory.nextReturn(
        in: snapshot, context: context, engine: engine, editing: drag != nil, action: action,
        frontmost: memory.mode == .follow
          ? NSWorkspace.shared.frontmostApplication?.processIdentifier : nil)
      {
        let warning = restoreWindow(move, screens: screens, from: snapshot, memory: memory)
        // Never use a pre-move inventory for either the source or target.
        lastInventory = nil
        pending = true
        return warning
      }
      restoring = memory.restoration(in: snapshot, context: context, engine: engine)
    }
    if let drag, let before = lastSnapshot {
      if let transfer = DisplayMove.drop(drag, from: before, to: snapshot, engine: engine),
        let app = NSRunningApplication(processIdentifier: transfer.window.pid), !dockPin(app)
      {
        let result = sendToDisplay(transfer, screens: screens, from: snapshot)
        // A refused drop must not replay the old gesture on a later scan.
        if let result { trace(result) }
        return nil
      }
      if engine.finishDrag(drag, from: before, to: snapshot) { misses.removeAll() }
    }
    lastInspection = Date()
    lastInventory = inventory
    lastSnapshot = snapshot
    var plan = engine.arrange(snapshot, restoring: restoring)
    deferred.inspect(snapshot, engine: engine, coverage: access.coverage)
    // Use the frames already read by the scan or its verification pass.
    // A submitted AX request alone doesn't mean the window moved.
    var verifiedRows: [ID: WindowRow]?
    defer {
      var standard = 0
      var resizable = 0
      var targets = 0
      var aligned = 0
      for window in snapshot.windows where window.visible {
        standard += 1
        guard window.resizable else { continue }
        resizable += 1
        guard !snapshot.incomplete.contains(window.board), let target = engine.targets[window.id]
        else { continue }
        targets += 1
        let row = verifiedRows?[window.id]
        if let row, row.ref != window.ref || row.board != window.board { continue }
        if (row?.frame ?? window.frame).near(target) { aligned += 1 }
      }
      scanReport = .inspected(
        candidates: inventory.rows.lazy.filter(\.visible).count,
        standard: standard, resizable: resizable, targets: targets, aligned: aligned,
        deferred: snapshot.incomplete.intersection(snapshot.active).count)
    }
    var focusAfterPlacement: WindowRef?
    if let action {
      guard let id = snapshot.focused, let w = windows[id], w.visible,
        expected == nil || w.ref == expected
      else { return "Focused window changed" }
      guard !snapshot.incomplete.contains(w.board) else { return DeferredLayouts.message }
      if case .display(let step) = action {
        guard let app = NSRunningApplication(processIdentifier: w.pid), app.isActive else {
          return "Focused window changed"
        }
        do {
          let transfer = try DisplayMove.plan(
            step, window: w, in: snapshot, engine: engine, pinned: dockPin(app))
          return sendToDisplay(transfer, screens: screens, from: snapshot)
        } catch let problem as DisplayMove.Problem { return problem.rawValue } catch {
          return "Cannot plan display move"
        }
      } else if case .focus(let direction) = action {
        if let id = engine.neighbour(
          w, direction: direction, windows: snapshot.windows, swap: false),
          let other = windows[id]
        {
          if engine.boards[w.board]?.selectedLayout == .scroll, other.board == w.board {
            var next = snapshot
            next.focused = other.id
            plan = engine.arrange(next)
            focusAfterPlacement = other.ref
          } else {
            access.focus(other.ref)
          }
        }
      } else {
        if let error = engine.edit(action, on: w, in: snapshot) { return error }
        misses.removeAll()
        plan = engine.arrange(snapshot)
      }
    }
    pending = false
    // A background app may start accepting resize requests when it becomes
    // visible. Limit retries for the same window in the same context only.
    misses = misses.filter { id, miss in
      guard plan[id] != nil, let window = windows[id] else { return false }
      return window.ref == miss.ref && window.board == miss.board && window.visible == miss.visible
    }
    var requests = [PlacementRequest]()
    for (id, rect) in plan {
      guard let w = windows[id], w.resizable, nativeMembership(id) == [w.board.space] else {
        continue
      }
      if let old = misses[id], old.count >= 3, old.request == rect, old.actual.near(w.frame) {
        continue
      }
      requests.append(PlacementRequest(w.ref, rect))
    }
    guard !requests.isEmpty else {
      if let focusAfterPlacement { access.focus(focusAfterPlacement) }
      if let context, plan.isEmpty { memory?.record(snapshot, context: context, engine: engine) }
      return nil
    }
    guard onlyPIDs != nil || NSEvent.pressedMouseButtons == 0 else {
      pending = true
      return nil
    }
    access.place(requests)
    if let focusAfterPlacement { access.focus(focusAfterPlacement) }
    // Verify against WindowServer even on inactive Spaces. Bound retries and
    // learn app-imposed minimum sizes instead of fighting a fixed edge forever.
    guard let observed = Inventory(screens: screens, onlyPIDs: onlyPIDs) else {
      pending = true
      return nil
    }
    let rows = Dictionary(uniqueKeysWithValues: observed.rows.map { ($0.ref.id, $0) })
    verifiedRows = rows
    for r in requests {
      guard let row = rows[r.id], let prior = windows[r.id], row.ref.pid == r.pid,
        row.board == prior.board, row.visible == prior.visible
      else {
        continue
      }
      if row.frame.near(r.frame) {
        misses[r.id] = nil
        engine.finishedRestoring(r.id)
        continue
      }
      let old = misses[r.id]
      let same = old?.request == r.frame && old?.actual.near(row.frame) == true
      let count = same ? (old?.count ?? 0) + 1 : 1
      let initial = same ? (old?.initialSize ?? prior.frame.size) : prior.frame.size
      misses[r.id] = Miss(
        ref: row.ref, board: row.board, visible: row.visible, initialSize: initial,
        request: r.frame, actual: row.frame, count: count)
      if count == 2 && engine.targets[r.id] != nil {
        engine.learnMinimum(
          r.id, actual: row.frame, requested: r.frame, in: observed.areas[row.board],
          backgroundSize: row.visible ? nil : initial)
      }
      if count < 3 { pending = true } else { engine.finishedRestoring(r.id) }
    }
    if let context, !pending, observed.active == inventory.active,
      observed.areas == inventory.areas, observed.spaceUUIDs == inventory.spaceUUIDs,
      observed.owners == inventory.owners, observed.rows.count == inventory.rows.count,
      inventory.rows.allSatisfy({ row in
        rows[row.ref.id]?.board == row.board && rows[row.ref.id]?.visible == row.visible
      }), plan.allSatisfy({ rows[$0.key]?.frame.near($0.value) == true })
    {
      var verified = snapshot
      for i in verified.windows.indices {
        if let frame = rows[verified.windows[i].id]?.frame { verified.windows[i].frame = frame }
      }
      memory?.record(verified, context: context, engine: engine)
    }
    return nil
  }

  // An automatic return only uses single-window assignment. Never fall
  // back to a drag or select a replacement for a missing native Space.
  private func restoreWindow(
    _ move: WorkspaceReturn, screens: [Region], from scene: TileSnapshot, memory: WorkspaceMemory
  ) -> String? {
    let ref = move.window
    guard desktopSessionAvailable(), NSEvent.pressedMouseButtons == 0,
      onlyPIDs?.contains(ref.pid) != false,
      let window = scene.byID[ref.id], window.ref == ref, window.visible, window.resizable,
      window.board == move.source, scene.active.contains(move.source),
      let transfer = try? DisplayMove.projection(
        to: move.destination, window: window, in: scene, engine: engine),
      let app = NSRunningApplication(processIdentifier: ref.pid),
      onlyPIDs != nil || app.activationPolicy == .regular,
      app.bundleIdentifier == window.name.bundle, !app.isTerminated, !app.isHidden, !dockPin(app),
      let fresh = Inventory(screens: screens, onlyPIDs: onlyPIDs),
      fresh.active == scene.active, fresh.areas == scene.areas,
      fresh.spaceUUIDs == scene.spaceUUIDs,
      let checked = fresh.snapshot(access, rules: engine.rules),
      let context = WorkspaceContext(checked), context.apps[window.name.bundle] == ref,
      checked.incomplete.isDisjoint(with: [move.source, move.destination]),
      checked.byID[ref.id] == window,
      Set(checked.windows.filter { $0.board == move.destination }.map(\.ref))
        == Set(scene.windows.filter { $0.board == move.destination }.map(\.ref)),
      desktopWindows(ref.pid) == [
        DesktopWindow(id: ref.id, spaces: [move.source.space], onscreen: true)
      ], !app.isTerminated, !app.isHidden, !dockPin(app),
      desktopSessionAvailable(), NSEvent.pressedMouseButtons == 0
    else { return nil }
    var warning: String?
    if move.source.display == move.destination.display {
      let action = move.action(
        mode: memory.mode, frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
        focused: checked.focused)
      var follow: Desktop?
      let desktops = action == .follow ? nativeDesktops() : []
      switch action {
      case .keep:
        memory.keptInPlace(move)
        return nil
      case .move:
        // If activation raced the final inspection, don't send an
        // unconfirmed foreground window away in follow mode.
        if memory.mode == .follow && app.isActive {
          memory.keptInPlace(move)
          return nil
        }
      case .follow:
        guard let target = move.followTarget(in: checked, desktops: desktops),
          let number = target.number, AXIsProcessTrusted()
        else {
          memory.keptInPlace(move)
          return nil
        }
        guard CGPreflightPostEventAccess() else {
          memory.keptInPlace(move)
          return "Window kept here · check Wahoo Accessibility access"
        }
        guard desktopKey(number) != nil else {
          memory.keptInPlace(move)
          return (1...9).contains(number)
            ? "Window kept here · enable Control-\(number) in Mission Control"
            : "Window kept here · follow supports desktops 1–9"
        }
        if app.isActive && NSWorkspace.shared.frontmostApplication?.processIdentifier == ref.pid {
          follow = target
        }
      }
      guard move.source.space != move.destination.space,
        relocateSingleWindow(
          move.destination.space, assign: { assignProcessSpace(ref.pid, $0) },
          arrived: { nativeMembership(ref.id) == [move.destination.space] }) == nil
      else { return nil }
      if let follow {
        switch followWorkspaceWindow(
          move, to: follow, from: desktops, app: app, access: access)
        {
        case .followed: break
        case .rolledBack:
          memory.keptInPlace(move)
          return "Couldn’t switch desktops · window returned here"
        case .unconfirmed:
          warning = "Window moved · couldn’t confirm focus on the saved desktop"
        }
      }
    } else {
      guard scene.active.contains(move.destination),
        placeOnDisplay(transfer, screens: screens, from: scene)
      else { return nil }
    }
    engine.finishedMove(transfer, in: scene)
    misses[ref.id] = nil
    memory.returned(move)
    return warning
  }

  func sendToDisplay(_ transfer: DisplayMove, screens: [Region], from scene: TileSnapshot)
    -> String?
  {
    let ref = transfer.window
    guard desktopSessionAvailable(), NSEvent.pressedMouseButtons == 0,
      let fresh = Inventory(screens: screens, onlyPIDs: onlyPIDs),
      fresh.active == scene.active, fresh.areas == scene.areas,
      fresh.rows.contains(where: { $0.ref == ref && $0.visible && $0.board == transfer.source }),
      let details = access.inspect([ref]), let detail = details.windows?.first, detail.eligible,
      detail.resizable == true,
      onlyPIDs?.contains(ref.pid) ?? (fresh.front == ref.pid && details.focus == ref.id)
    else { return "Window or display changed" }
    let arrived = placeOnDisplay(transfer, screens: screens, from: scene)
    lastInventory = nil
    misses[ref.id] = nil
    guard arrived else { return "Could not confirm the display move" }
    engine.finishedMove(transfer, in: scene)
    return scan(screens, force: true)
  }

  private func placeOnDisplay(_ transfer: DisplayMove, screens: [Region], from scene: TileSnapshot)
    -> Bool
  {
    let ref = transfer.window
    access.place([PlacementRequest(ref, transfer.frame)])
    let arrived = waitUntil {
      guard let frame = visibleFrame(of: ref),
        let screen = scene.displays[transfer.destination.display],
        screen.contains(CGPoint(x: frame.midX, y: frame.midY)),
        nativeMembership(ref.id) == [transfer.destination.space]
      else { return false }
      return true
    }
    guard arrived else {
      // A refused move can still leave the source window resized. Restore
      // only while that exact window remains on its original active desktop.
      if let previous = scene.byID[ref.id], previous.ref == ref, desktopSessionAvailable(),
        NSEvent.pressedMouseButtons == 0,
        let current = Inventory(screens: screens, onlyPIDs: onlyPIDs),
        current.active == scene.active,
        current.rows.contains(where: { $0.ref == ref && $0.board == transfer.source && $0.visible })
      {
        access.place([PlacementRequest(ref, previous.frame)])
      }
      return false
    }
    return true
  }
}
