import Cocoa

extension LiveTiler {
  // Give each disposable process a real bundle identifier. Only the
  // immediate children below are eligible for inspection or placement.
  static func testWorkspaceMemory(follow: Bool) throws {
    let fm = FileManager.default
    let root = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(
      UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let store = WorkspaceStore(url: root.appendingPathComponent("memory/arrangements.json"))
    let desktops = nativeDesktops()
    let regions = Region.screens()
    try requireTest(AXIsProcessTrusted(), "Test host needs Accessibility")
    try requireTest(desktopSessionAvailable(), "Desktop session unavailable")
    guard let main = NSScreen.screens.first, let primary = regions.first,
      primary.area.width >= 938, primary.area.height >= 588
    else { throw Failure.test("Needs 938 × 588 points on the main screen") }
    guard let active = desktops.first(where: { $0.display == 0 && $0.active && $0.ordinary }),
      let other = desktops.first(where: { $0.display == 0 && !$0.active && $0.ordinary })
    else { throw Failure.test("Needs two ordinary desktops on the main screen") }
    guard let otherUUID = other.uuid else { throw Failure.test("Destination has no Space UUID") }
    let area = CGRect(x: primary.area.minX + 28, y: primary.area.minY + 28, width: 910, height: 560)
    let screens = regions.map {
      Region(
        display: $0.display, bounds: $0.bounds, area: $0.display == primary.display ? area : $0.area
      )
    }
    func verifyDesktops() throws {
      try requireTest(
        desktopSessionAvailable() && nativeDesktops() == desktops,
        "Active or available desktops changed during the workspace test")
    }
    func fixture(_ name: String, foreground: Bool = false) throws -> Fixture {
      try verifyDesktops()
      let folder = root.appendingPathComponent(name + ".app/Contents")
      let exe = folder.appendingPathComponent("MacOS/" + name)
      if !fm.fileExists(atPath: exe.path) {
        try fm.createDirectory(
          at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: Bundle.main.executableURL!, to: exe)
        let info: [String: Any] = [
          "CFBundleIdentifier": "test.wahoo." + name, "CFBundleExecutable": name,
          "CFBundleName": name, "CFBundlePackageType": "APPL", "LSUIElement": true,
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
          .write(to: folder.appendingPathComponent("Info.plist"))
      }
      let child = try Fixture(
        origin: CGPoint(x: area.minX + 18, y: main.frame.maxY - area.minY - 230), executable: exe,
        foreground: foreground)
      guard child.process.isRunning, waitUntil({ nativeMembership(child.ref.id) == [active.id] })
      else {
        let actual = nativeMembership(child.ref.id)
        child.stop()
        throw Failure.test("Fixture started on \(actual ?? []) instead of \(active.id)")
      }
      return child
    }
    let left = CGRect(x: area.minX, y: area.minY, width: 540, height: 560)
    let right = CGRect(x: area.minX + 550, y: area.minY, width: 360, height: 560)
    let float = CGRect(x: area.minX + 271, y: area.minY + 290, width: 416, height: 218)
    let names = ["Editor", "Browser", "Chat"]
    var rules = Rules()
    rules.set(
      .float, for: WindowName(app: "Chat", bundle: "test.wahoo.Chat", title: ""), byTitle: false)
    func verify(
      _ children: [Fixture], _ frames: [CGRect], seed: Bool = false, expectReturn: Bool = false,
      mode: WorkspaceMode = .restore
    ) throws {
      let pids = Set(children.map { $0.ref.pid })
      let refs = children.map(\.ref)
      let access = WindowAccess()
      let memory = WorkspaceMemory(store: store)
      memory.configure(mode)
      let tiler = Tiler(
        access: access, rules: rules, layout: .pinwheel, gap: 10,
        pinwheelDirection: .mirrored, onlyPIDs: pids, memory: memory)
      defer { tiler.stop() }
      func current() throws -> Inventory {
        try verifyDesktops()
        guard children.allSatisfy({ $0.process.isRunning }),
          let current = Inventory(screens: screens, onlyPIDs: pids),
          Set(current.rows.map(\.ref)) == Set(refs)
        else { throw Failure.test("Lost or unexpected workspace fixture") }
        return current
      }
      func settled(_ inv: Inventory) -> Bool {
        zip(refs, frames).allSatisfy { ref, frame in
          inv.rows.contains { $0.ref == ref && $0.visible && $0.frame.near(frame) }
        }
      }
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.16))
      let initial = try current()
      guard let scene = initial.snapshot(access), let context = WorkspaceContext(scene),
        context.apps.count == children.count, context.addresses.count == scene.areas.count
      else { throw Failure.test("Could not match the disposable bundle and Space identifiers") }
      if seed {
        access.place(zip(refs, frames).map { PlacementRequest($0, $1) })
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        try requireTest(settled(try current()), "Expected frames were not available at startup")
      }
      for _ in 0..<(expectReturn ? 23 : 9) {
        try verifyDesktops()
        if let error = tiler.scan(screens) { throw Failure.test(error) }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
        let inv = try current()
        if expectReturn {
          if nativeMembership(refs[0].id) == [other.id] {
            try requireTest(inv.rows.first?.board.space == other.id, "Wrong destination desktop")
            return
          }
        } else if settled(inv) {
          if let error = tiler.scan(screens, force: true) { throw Failure.test(error) }
          try requireTest(settled(try current()), "The next scan replaced a restored arrangement")
          return
        }
      }
      throw Failure.test(
        expectReturn
          ? "The saved desktop was not restored"
          : "WindowServer frames differ from the saved workspace")
    }

    do {
      let editor = try fixture(names[0])
      defer { editor.stop() }
      let browser = try fixture(names[1])
      defer { browser.stop() }
      let chat = try fixture(names[2])
      defer { chat.stop() }
      // The first launched window is on the left despite Mirrored being on.
      try verify([editor, browser, chat], [left, right, float], seed: true)
    }
    var saved = try store.load()
    try requireTest(
      saved.profiles.count == 1 && saved.profiles[0].homes.count == 3
        && saved.profiles[0].layouts.count == 1, "Missing arrangement after quit")
    do {
      let editor = try fixture(names[0])
      defer { editor.stop() }
      try verify([editor], [area])
      let browser = try fixture(names[1])
      defer { browser.stop() }
      let chat = try fixture(names[2])
      defer { chat.stop() }
      try verify([editor, browser, chat], [left, right, float])
    }
    do {
      let browser = try fixture(names[1])
      defer { browser.stop() }
      let editor = try fixture(names[0])
      defer { editor.stop() }
      try verify([editor, browser], [left, right])
    }
    print(
      "Live app relaunch in both orders restored a mirrored 60/40 swap, lone tile and floating frame"
    )
    // Seed a different ordinary Space by its UUID, without visiting it.
    saved.profiles[0].remember(
      .init(
        app: "test.wahoo.Editor",
        desktop: WorkspaceDesktop(display: primary.display, space: otherUUID), floating: nil))
    try store.save(saved)
    if !follow {
      for mode in [WorkspaceMode.restore, .follow] {
        let editor = try fixture(names[0])
        defer { editor.stop() }
        try verify([editor], [], expectReturn: true, mode: mode)
        try verifyDesktops()
      }
      print("Live background returns kept the active desktops in both return modes")
      if screens.count > 1 {
        let moving = try fixture("Drop")
        defer { moving.stop() }
        try testDisplayDrop(
          moving, screens: screens,
          store: WorkspaceStore(url: root.appendingPathComponent("drag/arrangements.json")))
        try verifyDesktops()
      }
      return
    }

    guard let source = active.number, let target = other.number,
      desktopKey(source) != nil, desktopKey(target) != nil, CGPreflightPostEventAccess()
    else { throw Failure.test("Enable Mission Control keys for the source and destination") }
    let editor = try fixture(names[0], foreground: true)
    defer { editor.stop() }
    func showingTarget() -> Bool {
      nativeDesktops().contains { $0.id == other.id && $0.uuid == other.uuid && $0.active }
    }
    func back() {
      guard showingTarget(), desktopSessionAvailable(), NSEvent.pressedMouseButtons == 0,
        nativeDesktops().contains(where: {
          $0.id == active.id && $0.uuid == active.uuid && $0.number == source
        })
      else { return }
      _ = focusDesktop(source)
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
    }
    defer { back() }
    let pids: Set<Int32> = [editor.ref.pid]
    let access = WindowAccess()
    let memory = WorkspaceMemory(store: store)
    memory.configure(.follow)
    let tiler = Tiler(access: access, rules: rules, onlyPIDs: pids, memory: memory)
    defer { tiler.stop() }
    func focused() -> Bool {
      Inventory(screens: screens, onlyPIDs: pids)?.snapshot(access)?.focused == editor.ref.id
    }
    for attempt in 0..<20 where !focused() {
      if attempt == 4, editor.process.isRunning,
        desktopWindows(editor.ref.pid)?.map(\.id) == [editor.ref.id]
      {
        access.focus(editor.ref)
        let application = AXUIElementCreateApplication(editor.ref.pid)
        AXUIElementSetAttributeValue(application, "AXFrontmost" as CFString, kCFBooleanTrue)
      }
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
    }
    if !focused() {
      let front = NSWorkspace.shared.frontmostApplication?.processIdentifier == editor.ref.pid
      let inspected = access.inspect([editor.ref])
      throw Failure.test(
        "Fixture focus failed. Frontmost \(front), accessible \(inspected?.windows?.count ?? 0), focused \(inspected?.focus == editor.ref.id)"
      )
    }
    try verifyDesktops()
    if let error = tiler.scan(screens) { throw Failure.test(error) }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.85))
    try requireTest(focused() && memory.due(), "Fixture lost focus or no pending follow")
    try verifyDesktops()
    // Run the move on a serial queue, like Controls. The main run loop
    // must process the activation changes that arrive during the switch.
    let layout = DispatchQueue(label: "test.wahoo.follow")
    let task = DispatchWorkItem {
      if let error = tiler.scan(screens) { print("Workspace follow warning: \(error)") }
    }
    layout.async(execute: task)
    while task.wait(timeout: .now()) != .success {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
    }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.55))
    try requireTest(nativeMembership(editor.ref.id) == [other.id], "Wrong window destination")
    try requireTest(showingTarget(), "Foreground return left the original desktop active")
    try requireTest(focused(), "Returned window did not have keyboard focus")
    if let error = tiler.scan(screens, force: true) { throw Failure.test(error) }
    try requireTest(focused() && !memory.due(now: .infinity), "The return was rearmed")
    back()
    try verifyDesktops()
    print(
      "Live foreground return reached Desktop \(target), confirmed focus and came back to Desktop \(source)"
    )
  }

  // Reproduce a release just past the seam without taking the pointer
  // away from the user. Only this child receives Accessibility writes.
  private static func testDisplayDrop(_ child: Fixture, screens: [Region], store: WorkspaceStore)
    throws
  {
    let main = screens[0]
    guard
      let other = screens.dropFirst().first(where: {
        ($0.bounds.minX == main.bounds.maxX || $0.bounds.maxX == main.bounds.minX)
          && min(main.bounds.maxY, $0.area.maxY) - max(main.area.minY, $0.area.minY) > 120
      })
    else { return }
    let ref = child.ref
    let access = WindowAccess()
    let memory = WorkspaceMemory(store: store)
    memory.configure(.follow)
    let tiler = Tiler(access: access, rules: Rules(), onlyPIDs: [ref.pid], memory: memory)
    defer { tiler.stop() }
    func scan(_ drag: WindowDrag? = nil) throws {
      if let error = tiler.scan(screens, force: true, drag: drag) { throw Failure.test(error) }
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    }
    try scan()
    try scan()
    guard let from = visibleFrame(of: ref), from.near(main.area),
      let inventory = Inventory(screens: screens, onlyPIDs: [ref.pid]),
      inventory.active.contains(where: { $0.display == other.display })
    else { throw Failure.test("Needs ordinary desktops on both displays") }
    let right = other.bounds.minX == main.bounds.maxX
    let start = CGPoint(x: right ? from.maxX - 70 : from.minX + 70, y: from.minY + 16)
    let end = CGPoint(
      x: right ? other.bounds.minX + 60 : other.bounds.maxX - 60,
      y: max(main.area.minY, other.area.minY) + 48)
    let across = from.offsetBy(dx: end.x - start.x, dy: end.y - start.y)
    access.place([PlacementRequest(ref, across)])
    try requireTest(
      waitUntil { visibleFrame(of: ref)?.near(across) == true }, "Cannot stage a partial drop")
    try scan(WindowDrag(start: start, end: end, behavior: .swap, resize: true))
    try scan()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.9))
    try scan()
    try requireTest(
      visibleFrame(of: ref)?.near(other.area) == true, "Drop snapped back to the old display")
    memory.flush(force: true)
    let home = try store.load().profiles.first?.homes.first
    try requireTest(home?.desktop.display == other.display, "Did not learn the new display")
    print("Live partial display drop, retiling and new saved home passed")
  }
}
