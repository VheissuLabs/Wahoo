import CoreGraphics
import Foundation

@main enum WorkspaceChecks {
  static let first = BoardKey(display: "main", space: 713)
  static let second = BoardKey(display: "main", space: 194)
  static let external = BoardKey(display: "external", space: 247)
  static let uuid = UUID()
  static let secondUUID = UUID()
  static let externalUUID = UUID()
  static let area = CGRect(x: 12, y: 43, width: 2010, height: 1300)
  static let outer = CGRect(x: -2000, y: -300, width: 1920, height: 1080)
  static let secret = "Private Window Title — should never be saved"
  static let a = "test.terminal"
  static let b = "test.browser"
  static let c = "test.editor"
  static let chat = "com.apple.MobileSMS"

  static func window(
    _ bundle: String, _ id: ID, on key: BoardKey = first, visible: Bool = true,
    frame: CGRect = CGRect(x: 22, y: 67, width: 412, height: 302)
  ) -> TileWindow {
    TileWindow(
      id: id, pid: Int32(id) + 91000,
      name: WindowName(app: "Private App Name", bundle: bundle, title: secret),
      board: key, frame: frame, resizable: true, visible: visible)
  }

  static func scene(_ windows: [TileWindow], display: Bool = false) -> TileSnapshot {
    var scene = TileSnapshot(
      areas: [first: area, second: area], windows: windows,
      owners: Dictionary(uniqueKeysWithValues: windows.map { ($0.id, $0.pid) }),
      focused: windows.first?.id, displays: [first.display: area],
      numbers: [first.space: 1, second.space: 2], active: [first],
      spaceUUIDs: [first.space: uuid, second.space: secondUUID])
    if display {
      scene.areas[external] = outer
      scene.displays[external.display] = outer
      scene.numbers[external.space] = 3
      scene.active.insert(external)
      scene.spaceUUIDs[external.space] = externalUUID
    }
    return scene
  }

  static func apply(_ plan: [ID: CGRect], to scene: inout TileSnapshot) {
    for index in scene.windows.indices {
      if let target = plan[scene.windows[index].id] { scene.windows[index].frame = target }
    }
  }

  @discardableResult
  static func scan(
    _ memory: WorkspaceMemory, _ engine: inout TileEngine, _ scene: inout TileSnapshot,
    at time: Double = 0, editing: Bool = false
  ) -> WorkspaceRestore {
    let context = WorkspaceContext(scene)!
    precondition(
      memory.nextReturn(in: scene, context: context, engine: engine, editing: editing, now: time)
        == nil)
    let restore = memory.restoration(in: scene, context: context, engine: engine)
    apply(engine.arrange(scene, restoring: restore), to: &scene)
    memory.record(scene, context: context, engine: engine, now: time)
    return restore
  }

  static func main() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    func store(_ name: String) -> WorkspaceStore {
      WorkspaceStore(url: directory.appendingPathComponent(name + "/arrangements.json"))
    }
    try checkRelaunch(store("pair"))
    try checkFloating(store("floating"))
    try checkReturns(store("returns"))
    try checkFollow(store("follow"))
    try checkManualTransfer(store("manual"))
    try checkBothDesktops(store("both"))
    try checkProfiles(store("profiles"))
    try checkAmbiguity(store("duplicates"))
    try checkStorage(store("persistence"))
    try checkLayouts()
  }

  static func checkRelaunch(_ store: WorkspaceStore) throws {
    var engine = TileEngine(layout: .pinwheel, gap: 10, pinwheelDirection: .mirrored)
    var original = scene([window(a, 40502), window(b, 40401)])
    let memory = WorkspaceMemory(store: store)
    memory.configure(.off)
    scan(memory, &engine, &original)
    memory.flush(force: true)
    precondition(!store.exists)
    memory.configure(.stay)
    scan(memory, &engine, &original)
    let browser = original.windows[1]
    precondition(engine.edit(.swap(.left), on: browser, in: original) == nil)
    scan(memory, &engine, &original, editing: true)
    for _ in 0..<2 {
      precondition(engine.edit(.resize(.wider), on: original.windows[1], in: original) == nil)
      scan(memory, &engine, &original, editing: true)
    }
    let saved = original.windows.map(\.frame)
    precondition(saved[1].minX == area.minX && abs(saved[1].width - 1200) < 4)
    precondition(!store.exists)
    memory.flush(now: 1.4)
    precondition(!store.exists)
    memory.flush(now: 1.6)
    precondition(store.exists && memory.status.setups == 1 && memory.status.warning == nil)
    let data = try String(contentsOf: store.url, encoding: .utf8)
    for field in [secret, "Private App Name", "40502", "40401", "131502", "131401", "PID", "title"]
    {
      precondition(!data.contains(field))
    }
    let attributes = try FileManager.default.attributesOfItem(atPath: store.url.path)
    let parent = try FileManager.default.attributesOfItem(
      atPath: store.url.deletingLastPathComponent().path)
    precondition((attributes[.posixPermissions] as? Int) == 0o600)
    precondition((parent[.posixPermissions] as? Int) == 0o700)

    // Closing Rex must expand its neighbor without forgetting the pair.
    var lone = scene([original.windows[1]])
    scan(memory, &engine, &lone)
    precondition(lone.windows[0].frame == area)
    memory.flush(force: true)
    var again = scene([window(a, 3), lone.windows[0]])
    let once = scan(memory, &engine, &again)
    precondition(once.boards.count == 1 && again.windows.map(\.frame) == saved)
    precondition(scan(memory, &engine, &again).boards.isEmpty)
    for reverse in [true, false] {
      let relaunched = WorkspaceMemory(store: store)
      relaunched.configure(.stay)
      var cold = TileEngine(layout: .pinwheel, gap: 10, pinwheelDirection: .mirrored)
      let apps = [window(a, reverse ? 77 : 6), window(b, reverse ? 6 : 77)]
      var next = scene([apps[reverse ? 1 : 0]])
      scan(relaunched, &cold, &next)
      precondition(next.windows[0].frame == area)
      next = scene(apps)
      next.numbers = [first.space: 5, second.space: 1]
      next.incomplete = [first]
      precondition(scan(relaunched, &cold, &next).boards.isEmpty)
      next.incomplete.removeAll()
      let plan = scan(relaunched, &cold, &next)
      precondition(plan.boards.count == 1 && next.windows.map(\.frame) == saved)
      precondition(cold.edit(.swap(.right), on: next.windows[1], in: next) == nil)
      scan(relaunched, &cold, &next, editing: true)
      let swapped = next.windows.map(\.frame)
      for _ in 0..<5 { precondition(scan(relaunched, &cold, &next).boards.isEmpty) }
      precondition(swapped == saved.reversed() && next.windows.map(\.frame) == swapped)
    }
    let moved = WorkspaceMemory(store: store)
    moved.configure(.stay)
    var renamed = scene([window(a, 5), window(b, 2)])
    renamed.spaceUUIDs[first.space] = UUID()
    var fresh = TileEngine(layout: .pinwheel, gap: 10, pinwheelDirection: .mirrored)
    precondition(scan(moved, &fresh, &renamed).boards.isEmpty)
    print(
      "Mirrored 60/40, both launch orders, new owners, manual swaps, Space renumbering and incomplete scans passed"
    )
  }

  static func checkFloating(_ store: WorkspaceStore) throws {
    let memory = WorkspaceMemory(store: store)
    memory.configure(.stay)
    var engine = TileEngine(layout: .pinwheel)
    let rect = CGRect(x: 1420, y: 693, width: 602, height: 650)
    var original = scene([window(chat, 101, frame: rect), window(a, 22)])
    engine.rules.set(.float, for: original.windows[0].name, byTitle: false)
    scan(memory, &engine, &original)
    memory.flush(force: true)
    var next = scene([window(chat, 9)])
    let small = CGRect(x: -990, y: -50, width: 1005, height: 650)
    next.areas[first] = small
    next.displays[first.display] = small
    let saved = scan(memory, &engine, &next)
    precondition(saved.floats.count == 1)
    let actual = next.windows[0].frame
    precondition(small.contains(actual) && actual.maxX == small.maxX && actual.maxY == small.maxY)
    precondition(actual.width == 301 && actual.height == 325)
    next.windows[0].frame.origin.x -= 109
    precondition(scan(memory, &engine, &next).floats.isEmpty)
    precondition(next.windows[0].frame.minX == actual.minX - 109)
    // Replacing a saved float rule takes precedence over the old frame.
    engine.rules.set(.tile, for: next.windows[0].name, byTitle: false)
    var edited = scene([window(chat, 10)])
    precondition(scan(memory, &engine, &edited).floats.isEmpty)
    precondition(edited.windows[0].frame == area)
    print(
      "Floating positions, changed scale, negative origins, one-shot restoration and rule priority passed"
    )
  }

  static func checkReturns(_ store: WorkspaceStore) throws {
    let memory = WorkspaceMemory(store: store)
    var engine = TileEngine(layout: .pinwheel)
    memory.configure(.restore)
    var original = scene([window(a, 17, on: second)])
    original.active = [second]
    scan(memory, &engine, &original)
    memory.flush(force: true)
    let arrival = window(a, 26)
    var next = scene([arrival])
    let context = WorkspaceContext(next)!
    let move = WorkspaceReturn(window: arrival.ref, source: first, destination: second)
    for mode in [WorkspaceMode.stay, .restore] {
      let restarted = WorkspaceMemory(store: store)
      restarted.configure(mode)
      var cold = TileEngine(layout: .pinwheel)
      scan(restarted, &cold, &next)
      precondition(!restarted.due(now: 0.5))
      precondition(restarted.due(now: 0.8) == (mode == .restore))
      let request = restarted.nextReturn(in: next, context: context, engine: cold, now: 1)
      precondition(request == (mode == .restore ? move : nil))
      precondition(restarted.nextReturn(in: next, context: context, engine: cold, now: 3) == nil)
    }
    for cause in [
      "sibling", "manual", "incomplete", "hidden", "unknown", "changed owner", "removed",
      "changed app", "canceled", "stale",
    ] {
      let restarted = WorkspaceMemory(store: store)
      restarted.configure(.restore)
      scan(restarted, &engine, &next)
      var changed = next
      switch cause {
      case "sibling": changed = scene([arrival, window(a, 35)])
      case "incomplete": changed.incomplete.insert(second)
      case "unknown": changed.ambiguousApps.insert(a)
      case "changed owner": changed.owners[arrival.id] = 777
      case "changed app": changed = scene([window(b, arrival.id)])
      case "canceled": restarted.cancelReturns()
      case "hidden": changed.windows[0].visible = false
      case "removed": changed.spaceUUIDs[second.space] = UUID()
      default: break
      }
      let plan = restarted.nextReturn(
        in: changed, context: WorkspaceContext(changed)!,
        engine: engine, editing: cause == "manual", now: cause == "stale" ? 10 : 1)
      precondition(plan == nil && !restarted.due(now: 4), cause)
    }
    let live = WorkspaceMemory(store: store)
    live.configure(.restore)
    scan(live, &engine, &next)
    let request = live.nextReturn(in: next, context: context, engine: engine, now: 1)!
    live.returned(request)
    var arrived = scene([window(a, 26, on: second, visible: false)])
    scan(live, &engine, &arrived, at: 2)
    scan(live, &engine, &next, at: 3)
    precondition(!live.due(now: 10))
    live.flush(force: true)
    let saved = try store.load()
    precondition(saved.profiles.first?.homes.first?.desktop.space == uuid)
    print(
      "Return choice, launch delay, one attempt, explicit move, missing Space and sibling cancellation passed"
    )
  }

  static func checkFollow(_ store: WorkspaceStore) throws {
    var engine = TileEngine(layout: .pinwheel)
    let memory = WorkspaceMemory(store: store)
    memory.configure(.follow)
    var home = scene([window(a, 10, on: second)])
    home.active = [second]
    scan(memory, &engine, &home)
    let w = window(a, 20)
    var opened = scene([w])
    scan(memory, &engine, &opened)
    precondition(!memory.due(now: 0.5) && memory.due(now: 0.8))
    let deferred = memory.nextReturn(
      in: opened, context: WorkspaceContext(opened)!, engine: engine, action: .focus(.right),
      now: 0.9)
    precondition(deferred == nil && memory.due(now: 0.9))
    let request = memory.nextReturn(
      in: opened, context: WorkspaceContext(opened)!, engine: engine, now: 1)!
    precondition(request.window == w.ref && request.destination == second)
    for mode in WorkspaceMode.allCases {
      let expected: WorkspaceReturn.Action =
        mode == .follow ? .follow : mode == .restore ? .move : .keep
      precondition(request.action(mode: mode, frontmost: w.pid, focused: w.id) == expected)
    }
    precondition(request.action(mode: .follow, frontmost: w.pid, focused: nil) == .keep)
    precondition(request.action(mode: .follow, frontmost: w.pid, focused: 99) == .keep)
    precondition(request.action(mode: .follow, frontmost: 44, focused: nil) == .move)
    precondition(request.action(mode: .follow, frontmost: 44, focused: w.id) == .move)
    let display = WorkspaceReturn(window: w.ref, source: first, destination: external)
    precondition(display.action(mode: .follow, frontmost: w.pid, focused: w.id) == .move)
    let source = Desktop(id: first.space, number: 1, display: 0, active: true, uuid: uuid)
    let target = Desktop(id: second.space, number: 2, display: 0, active: false, uuid: secondUUID)
    precondition(request.followTarget(in: opened, desktops: [source, target]) == target)
    for changed in [
      Desktop(id: 121, number: 2, display: 0, active: false, uuid: secondUUID),
      Desktop(id: second.space, number: 2, display: 0, active: false, uuid: UUID()),
      Desktop(id: second.space, number: 3, display: 0, active: false, uuid: secondUUID),
      Desktop(id: second.space, number: 2, display: 1, active: false, uuid: secondUUID),
      Desktop(id: second.space, number: nil, display: 0, active: false, uuid: secondUUID),
    ] {
      precondition(request.followTarget(in: opened, desktops: [source, changed]) == nil)
    }
    // A missing shortcut or a rolled-back follow must not erase a home.
    memory.keptInPlace(request)
    scan(memory, &engine, &opened, at: 2)
    precondition(!memory.due(now: 4))
    memory.flush(force: true)
    let saved = try store.load()
    precondition(saved.profiles[0].homes.first?.desktop.space == secondUUID)
    let launch = window(a, 23)
    let active = scene([launch])
    let immediate = memory.nextReturn(
      in: active, context: WorkspaceContext(active)!, engine: engine, frontmost: launch.pid, now: 4)
    precondition(immediate?.window == launch.ref && immediate?.destination == second)
    var reopened = scene([window(a, 21)])
    scan(memory, &engine, &reopened, at: 5)
    precondition(memory.due(now: 6))
    let promoted = memory.nextReturn(
      in: reopened, context: WorkspaceContext(reopened)!, engine: engine,
      frontmost: reopened.windows[0].pid, now: 5.1)
    precondition(promoted?.window == reopened.windows[0].ref)
    memory.configure(.restore)
    precondition(!memory.due(now: 6))
    var edited = scene([window(a, 22)])
    scan(memory, &engine, &edited, at: 7)
    precondition(memory.due(now: 8))
    let canceled = memory.nextReturn(
      in: edited, context: WorkspaceContext(edited)!, engine: engine, action: .swap(.right), now: 8)
    precondition(canceled == nil && !memory.due(now: 9))
    print(
      "Foreground follow, background returns, desktop identity, disabled switching and relaunch passed"
    )
  }

  static func checkManualTransfer(_ store: WorkspaceStore) throws {
    for mode in [WorkspaceMode.restore, .follow] {
      let memory = WorkspaceMemory(store: store)
      memory.configure(mode)
      var engine = TileEngine(layout: .pinwheel)
      var original = scene([window(a, 71)])
      scan(memory, &engine, &original)
      // WindowServer can omit the dragged window during a Space transition.
      // The release can arrive before the destination has an AX window.
      var between = scene([])
      scan(memory, &engine, &between, at: 1, editing: true)
      var dropped = scene([window(a, 71, on: second)])
      dropped.active = [second]
      scan(memory, &engine, &dropped, at: 1.4)
      precondition(!memory.due(now: 3), "A manual drop was mistaken for a relaunch")
      memory.flush(force: true)
      let saved = try store.load()
      precondition(saved.profiles[0].homes.first?.desktop.space == secondUUID)
      var relaunched = scene([window(a, 72)])
      scan(memory, &engine, &relaunched, at: 4)
      let next = memory.nextReturn(
        in: relaunched, context: WorkspaceContext(relaunched)!, engine: engine, now: 5)
      precondition(next?.destination == second, "The next launch must use the new home")
      // A user can immediately move the same window back before the next
      // inspection of the automatic return.
      memory.returned(next!)
      scan(memory, &engine, &relaunched, at: 6)
      precondition(!memory.due(now: 7), "Automatic returns must be one-shot")
      // A switch can invalidate the mouse-up coordinates before AX
      // finishes identifying a brand new window.
      var immediate = scene([window(a, 73, on: second)])
      immediate.active = [second]
      memory.draggedAcrossSpaces()
      scan(memory, &engine, &immediate, at: 8)
      precondition(!memory.due(now: 9))
      memory.flush(force: true)
      let moved = try store.load()
      precondition(moved.profiles[0].homes.first?.desktop.space == secondUUID)
      var later = scene([window(a, 74)])
      scan(memory, &engine, &later, at: 10)
      precondition(memory.due(now: 11), "Manual override must not block the next launch")
      try store.forget()
    }
    print("Manual drops across transient Space gaps, new homes and immediate move-back passed")
  }

  static func checkBothDesktops(_ store: WorkspaceStore) throws {
    let memory = WorkspaceMemory(store: store)
    memory.configure(.restore)
    var engine = TileEngine(layout: .pinwheel)
    var left = scene([window(a, 10), window(b, 11)])
    scan(memory, &engine, &left)
    engine.swap(left.windows[0], with: left.windows[1].id)
    scan(memory, &engine, &left, editing: true)
    precondition(engine.edit(.resize(.wider), on: left.windows[0], in: left) == nil)
    scan(memory, &engine, &left, editing: true)
    let expected = left.windows.map(\.frame)
    var right = scene([window(c, 13, on: second), window("test.other", 12, on: second)])
    right.active = [second]
    scan(memory, &engine, &right)
    let pair = right.windows.map(\.frame)
    memory.flush(force: true)

    let cold = WorkspaceMemory(store: store)
    cold.configure(.restore)
    var restarted = TileEngine(layout: .pinwheel)
    var combined = scene([
      window(a, 50), window(b, 51), window(c, 52),
      window("test.other", 53, on: second, visible: false),
    ])
    scan(cold, &restarted, &combined)
    let request = cold.nextReturn(
      in: combined, context: WorkspaceContext(combined)!,
      engine: restarted, now: 1)!
    precondition(request.window.id == 52 && request.destination == second)
    combined.windows[2].board = second
    combined.windows[2].visible = false
    cold.returned(request)
    let recovered = scan(cold, &restarted, &combined, at: 2)
    precondition(recovered.boards.count == 2)
    precondition(combined.windows.map(\.frame) == expected + pair)
    precondition(scan(cold, &restarted, &combined, at: 3).boards.isEmpty)
    print("One automatic return recovered both the source split and inactive destination once")
  }

  static func checkProfiles(_ store: WorkspaceStore) throws {
    let memory = WorkspaceMemory(store: store)
    memory.configure(.restore)
    var engine = TileEngine(layout: .pinwheel, gap: 10)
    let apps = [window(a, 1), window(b, 2)]
    var laptop = scene(apps)
    scan(memory, &engine, &laptop)
    precondition(engine.edit(.resize(.wider), on: laptop.windows[0], in: laptop) == nil)
    scan(memory, &engine, &laptop, editing: true)
    let laptopFrames = laptop.windows.map(\.frame)
    var desk = scene(
      apps + [window(chat, 3, on: external, frame: outer.insetBy(dx: 300, dy: 80))], display: true)
    engine.rules.set(.float, for: desk.windows[2].name, byTitle: false)
    scan(memory, &engine, &desk)
    precondition(engine.edit(.swap(.right), on: desk.windows[0], in: desk) == nil)
    scan(memory, &engine, &desk, editing: true)
    let desktopFrames = desk.windows.map(\.frame)
    precondition(desktopFrames[0] != laptopFrames[0])
    memory.flush(force: true)
    precondition(memory.status.setups == 2)
    var unplugged = scene(apps)
    precondition(scan(memory, &engine, &unplugged).boards.count == 1)
    precondition(unplugged.windows.map(\.frame) == laptopFrames)
    var reconnected = scene(apps + [window(chat, 3)], display: true)
    precondition(scan(memory, &engine, &reconnected).boards.count == 1)
    precondition(
      Array(reconnected.windows.prefix(2)).map(\.frame) == Array(desktopFrames.prefix(2)))
    let move = memory.nextReturn(
      in: reconnected, context: WorkspaceContext(reconnected)!, engine: engine, now: 1)
    precondition(
      move
        == WorkspaceReturn(window: reconnected.windows[2].ref, source: first, destination: external)
    )
    let projected = try DisplayMove.projection(
      to: external, window: reconnected.windows[2], in: reconnected, engine: engine)
    precondition(outer.contains(projected.frame))
    memory.returned(move!)
    reconnected.windows[2].board = external
    reconnected.windows[2].frame = projected.frame
    scan(memory, &engine, &reconnected, at: 2)
    precondition(reconnected.windows.map(\.frame) == desktopFrames)
    // Shared Spaces can have two boards with the very same Space UUID.
    var shared = scene(apps, display: true)
    shared.areas[external] = nil
    shared.areas[BoardKey(display: external.display, space: first.space)] = outer
    precondition(WorkspaceSetup(shared) != WorkspaceSetup(reconnected))
    precondition(scan(memory, &engine, &shared).boards.isEmpty)
    precondition(!memory.due(now: 10))
    print(
      "Laptop, docked, shared Spaces, unplug, reconnect, cross-display projection and float recovery passed"
    )
  }

  static func checkAmbiguity(_ store: WorkspaceStore) throws {
    let initial = WorkspaceMemory(store: store)
    initial.configure(.restore)
    var engine = TileEngine(layout: .pinwheel)
    var layout = scene([window(a, 5), window(b, 6)])
    scan(initial, &engine, &layout)
    initial.flush(force: true)
    let memory = WorkspaceMemory(store: store)
    memory.configure(.restore)
    var duplicate = scene([window(a, 11), window(b, 12), window(b, 13, on: second, visible: false)])
    precondition(scan(memory, &engine, &duplicate).boards.isEmpty)
    precondition(!memory.due(now: 10))
    memory.flush(force: true)
    let saved = try store.load()
    precondition(saved.profiles.first?.layouts.isEmpty == true)
    precondition(saved.profiles.first?.homes.map(\.app) == [a])
    duplicate.windows.removeLast()
    duplicate.owners[13] = nil
    precondition(scan(memory, &engine, &duplicate).boards.isEmpty)
    var anonymous = scene([window("", 70), window("not a bundle", 71), window(chat, 72)])
    anonymous.ambiguousApps.insert(chat)
    precondition(WorkspaceContext(anonymous)!.apps.isEmpty)
    var incomplete = scene([window(a, 17), window(b, 19)])
    incomplete.spaceUUIDs[second.space] = uuid
    precondition(WorkspaceContext(incomplete)!.apps.isEmpty)
    incomplete.spaceUUIDs.removeAll()
    precondition(WorkspaceContext(incomplete)!.apps.isEmpty)
    print(
      "Ambiguous apps across Spaces, duplicate closure, missing identities and invalid bundles passed"
    )
  }

  static func checkStorage(_ store: WorkspaceStore) throws {
    let memory = WorkspaceMemory(store: store)
    memory.configure(.stay)
    var engine = TileEngine(layout: .pinwheel)
    var sample = scene([window(a, 6), window(b, 7)])
    scan(memory, &engine, &sample)
    memory.configure(.off)
    memory.flush(force: true)
    precondition(!store.exists)
    memory.configure(.stay)
    scan(memory, &engine, &sample)
    memory.flush(force: true)
    let original = try Data(contentsOf: store.url)
    let future = String(decoding: original, as: UTF8.self)
      .replacingOccurrences(of: "\"version\":1", with: "\"version\":99")
    let invalid = String(decoding: original, as: UTF8.self)
      .replacingOccurrences(of: "\"_0\":0.5", with: "\"_0\":-3000")
    precondition(Data(future.utf8) != original && Data(invalid.utf8) != original)
    for bad in [Data(), Data("not JSON".utf8), Data(future.utf8), Data(invalid.utf8)] {
      try bad.write(to: store.url)
      let reading = WorkspaceMemory(store: store)
      reading.configure(.stay)
      precondition(!reading.enabled && reading.status.warning != nil)
      reading.flush(force: true)
      precondition((try? Data(contentsOf: store.url)) == bad)
      reading.configure(.off)
      precondition(reading.status.hasFile)
    }
    memory.configure(.off)
    memory.forget()
    memory.flush(force: true)
    precondition(!store.exists && !memory.status.hasFile)
    let unrelated = store.url.deletingLastPathComponent().appendingPathComponent("another-file")
    try original.write(to: unrelated)
    try FileManager.default.createSymbolicLink(at: store.url, withDestinationURL: unrelated)
    memory.configure(.stay)
    precondition(!memory.enabled && memory.status.warning != nil)
    memory.configure(.off)
    memory.forget()
    precondition((try? Data(contentsOf: unrelated)) == original && !store.exists)
    memory.configure(.restore)
    for i in 0...WorkspaceArchive.maxProfiles {
      let screen = "display-\(i)"
      var different = scene([window(chat, ID(8 + i))])
      different.displays[screen] = outer
      different.areas[BoardKey(display: screen, space: 31)] = outer
      scan(memory, &engine, &different)
    }
    memory.flush(force: true)
    let capped = try store.load()
    precondition(capped.profiles.count == WorkspaceArchive.maxProfiles)
    precondition(!capped.profiles.contains { $0.setup.displays.contains("display-0") })
    print(
      "Opt-out, bounded retention, private file permissions, invalid/future files, links and forgetting passed"
    )
  }

  static func checkLayouts() throws {
    var checks = 0
    for layout in TileLayout.tilingLayouts {
      for direction in PinwheelDirection.allCases {
        for count in 2...12 {
          var engine = TileEngine(layout: layout, gap: 10, pinwheelDirection: direction)
          var s = scene((0..<count).map { window("test.app\($0)", ID($0 + 1)) })
          apply(engine.arrange(s), to: &s)
          guard engine.targets.count == count else { continue }
          let nameMap = Dictionary(uniqueKeysWithValues: s.windows.map { ($0.id, $0.name.bundle) })
          let address = WorkspaceDesktop(display: first.display, space: uuid)
          let slots = s.windows.map(\.id)
          for index in 0...4 {
            switch index {
            case 0: break
            case 1: engine.swap(s.windows[0], with: slots[count - 1])
            case 2:
              _ = engine.edit(.resize(.wider), on: s.windows[0], in: s)
            case 3:
              if layout == .pinwheel && count == 3 {
                let left = engine.boards[first]!.tree!.trio!.stackOnLeft
                precondition(engine.stack(s.windows[1], left: !left))
              } else {
                _ = engine.edit(.resize(.taller), on: s.windows[count - 1], in: s)
              }
            default: engine.swap(s.windows[0], with: slots[count / 2])
            }
            apply(engine.arrange(s), to: &s)
            guard let board = engine.boards[first],
              let saved = WorkspaceLayout(
                board: board, desktop: address, direction: direction, names: nameMap)
            else { preconditionFailure("Missing board \(layout) \(count)") }
            let encoded = try JSONEncoder().encode(saved)
            let loaded = try JSONDecoder().decode(WorkspaceLayout.self, from: encoded)
            precondition(loaded.valid)
            let ids = Dictionary(
              uniqueKeysWithValues: s.windows.map { ($0.name.bundle, 300 - $0.id) })
            var restored = TileEngine(layout: layout, gap: 10, pinwheelDirection: direction)
            var cold = scene(s.windows.map { window($0.name.bundle, ids[$0.name.bundle]!) })
            let match = loaded.resolve(ids, layout: layout, engine: restored)!
            let recovery = WorkspaceRestore(boards: [first: match])
            apply(restored.arrange(cold, restoring: recovery), to: &cold)
            precondition(
              cold.windows.map(\.frame) == s.windows.map(\.frame),
              "Changed layout \(layout) \(count) \(direction) edit \(index)")
            precondition(restored.arrange(cold).isEmpty)
            precondition(
              loaded.resolve(
                ids, layout: layout == .pinwheel ? .dwindle : .pinwheel, engine: restored) == nil)
            if layout == .pinwheel {
              restored.select(
                .pinwheel, pinwheelDirection: direction == .mirrored ? .clockwise : .mirrored)
              precondition(loaded.resolve(ids, layout: layout, engine: restored) == nil)
            }
            if let pane = layout.pane() {
              var different = pane
              different.percent -= 10
              restored.select(layout, primaryPanes: [layout: different])
              precondition(loaded.resolve(ids, layout: layout, engine: restored) == nil)
            }
            checks += 1
          }
        }
      }
    }
    precondition(checks > 450)
    print(
      "\(checks) tile order and divider round trips across all layouts, both directions and manual stacks passed"
    )
  }
}
