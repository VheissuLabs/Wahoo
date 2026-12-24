import Cocoa

extension LiveTiler {
  // Give each disposable process a real bundle identifier. Only the
  // immediate children below are eligible for inspection or placement.
  static func testWorkspaceMemory() throws {
    let fm = FileManager.default
    let root = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(
      UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let store = WorkspaceStore(url: root.appendingPathComponent("memory/arrangements.json"))
    let desktops = nativeDesktops()
    let regions = Region.screens()
    guard AXIsProcessTrusted(), desktopSessionAvailable(), let main = NSScreen.screens.first,
      let primary = regions.first, primary.area.width >= 935, primary.area.height >= 610,
      let active = desktops.first(where: { $0.display == 0 && $0.active && $0.ordinary }),
      let other = desktops.first(where: { $0.display == 0 && !$0.active && $0.ordinary }),
      let otherUUID = other.uuid
    else { throw Failure.test("Needs Accessibility and two ordinary desktops on the main screen") }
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
    func fixture(_ name: String) throws -> Fixture {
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
        origin: CGPoint(x: area.minX + 18, y: main.frame.maxY - area.minY - 230), executable: exe)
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
      _ children: [Fixture], _ frames: [CGRect], seed: Bool = false, expectReturn: Bool = false
    ) throws {
      let pids = Set(children.map { $0.ref.pid })
      let refs = children.map(\.ref)
      let access = WindowAccess()
      let memory = WorkspaceMemory(store: store)
      memory.configure(.restore)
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
    let editor = try fixture(names[0])
    defer { editor.stop() }
    try verify([editor], [], expectReturn: true)
    try verifyDesktops()
    print("Live Workspace Memory returned a single disposable app without changing active desktops")
  }
}
