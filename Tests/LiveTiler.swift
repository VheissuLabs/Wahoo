import Cocoa

func trace(_ message: String) { print(message) }
enum Failure: Error, CustomStringConvertible {
  case test(String)
  var description: String {
    switch self {
    case .test(let msg): return msg
    }
  }
}
func requireTest(_ ok: Bool, _ reason: String) throws {
  if !ok { throw Failure.test(reason) }
}

// Simulate a newly launched app whose WindowServer row is ready before
// Accessibility can describe it. Revealing the role does not move the window.
private final class FixtureWindow: NSWindow {
  var ready = true
  override func accessibilitySubrole() -> NSAccessibility.Subrole? {
    ready ? super.accessibilitySubrole() : nil
  }
}

@main enum LiveTiler {
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    if CommandLine.arguments.contains("--fixture") {
      var origin = CGPoint(x: 120, y: 122)
      if CommandLine.arguments.count >= 4, let x = Double(CommandLine.arguments[2]),
        let y = Double(CommandLine.arguments[3])
      {
        origin = CGPoint(x: x, y: y)
      }
      let window = FixtureWindow(
        contentRect: NSRect(origin: origin, size: CGSize(width: 320, height: 140)),
        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
      window.ready = !CommandLine.arguments.contains("--late-ax")
      var limited = CommandLine.arguments.contains("--wide-minimum")
      if limited {
        window.minSize = NSSize(width: 877, height: 96)
        window.setFrame(NSRect(origin: origin, size: window.minSize), display: true)
      }
      window.title = "Wahoo disposable test \(getpid())"
      window.isReleasedWhenClosed = false
      let foreground = CommandLine.arguments.contains("--foreground")
      if foreground {
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async {
          app.activate()
          window.makeKeyAndOrderFront(nil)
        }
      } else {
        window.orderBack(nil)
      }
      signal(SIGUSR1, SIG_IGN)
      let close = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
      close.setEventHandler { window.close() }
      close.resume()
      // Once ready the first request simulates a tab change. Later requests show and
      // dismiss an accessory panel without changing real keyboard focus.
      var suggestion: NSPanel?
      signal(SIGUSR2, SIG_IGN)
      let change = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main)
      change.setEventHandler {
        if !window.ready {
          window.ready = true
        } else if limited {
          limited = false
          window.minSize = NSSize(width: 160, height: 96)
          window.title = "Flexible width"
        } else if window.title != "Settings — Example"
          && !CommandLine.arguments.contains("--outline")
        {
          window.title = "Settings — Example"
        } else if let popup = suggestion {
          window.removeChildWindow(popup)
          popup.close()
          suggestion = nil
        } else {
          let popup = NSPanel(
            contentRect: NSRect(
              x: window.frame.midX - 82, y: window.frame.minY - 14, width: 164, height: 26),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
          popup.isReleasedWhenClosed = false
          popup.hidesOnDeactivate = false
          popup.ignoresMouseEvents = true
          popup.alphaValue = 0.15
          popup.animationBehavior = .none
          suggestion = popup
          window.addChildWindow(popup, ordered: .above)
        }
      }
      change.resume()
      print(window.windowNumber)
      fflush(stdout)
      if foreground {
        _ = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { _ in app.stop(nil) }
        app.run()
      } else {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 45))
      }
      close.cancel()
      change.cancel()
      window.close()
      return
    }
    do {
      if CommandLine.arguments.contains("--outline") {
        let fixture = try Fixture()
        defer { fixture.stop() }
        guard waitUntil({ visibleFrame(of: fixture.ref) != nil }),
          let frame = visibleFrame(of: fixture.ref)
        else {
          throw Failure.test("No visible fixture")
        }
        let panel = WindowOutline()
        panel.alphaValue = 0
        let focus = FocusIndicator(panel: panel)
        defer {
          focus.cancel()
          panel.close()
        }
        let target = FocusTarget(ref: fixture.ref, frame: frame)
        focus.update(color: .systemBlue, front: { fixture.ref.pid }, resolve: { _ in target })
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
        try checkOutlineOrder(fixture, panel: panel, focus: focus, focused: target)
        print("Live clipped and ordinary focus rings passed with and without an attached popup")
      } else if CommandLine.arguments.contains("--workspace-memory")
        || CommandLine.arguments.contains("--workspace-follow")
      {
        try testWorkspaceMemory(follow: CommandLine.arguments.contains("--workspace-follow"))
      } else if CommandLine.arguments.contains("--scroll") {
        try testScroll()
      } else if CommandLine.arguments.contains("--primary-layouts") {
        try testPrimaryLayouts()
      } else {
        try test()
      }
    } catch {
      print("Isolated live tiling failed. \(error)")
      exit(1)
    }
  }

  struct Fixture {
    let process: Process
    let ref: WindowRef
    init(
      origin: CGPoint? = nil, lateAX: Bool = false, wideMinimum: Bool = false,
      executable: URL? = nil, foreground: Bool = false
    ) throws {
      let child = Process()
      let pipe = Pipe()
      child.executableURL = executable ?? Bundle.main.executableURL!
      child.arguments = ["--fixture"]
      if let origin { child.arguments = ["--fixture", "\(origin.x)", "\(origin.y)"] }
      if lateAX { child.arguments?.append("--late-ax") }
      if foreground { child.arguments?.append("--foreground") }
      if wideMinimum { child.arguments?.append("--wide-minimum") }
      if CommandLine.arguments.contains("--outline") { child.arguments?.append("--outline") }
      child.standardOutput = pipe
      try child.run()
      let output = pipe.fileHandleForReading.availableData
      guard
        let id = ID(
          String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
        id > 0
      else {
        child.terminate()
        throw Failure.test("No fixture ID")
      }
      process = child
      ref = WindowRef(id: id, pid: child.processIdentifier)
    }
    func stop() {
      if process.isRunning { process.terminate() }
      process.waitUntilExit()
    }
    func move(to space: UInt64) throws {
      guard process.isRunning, desktopWindows(ref.pid)?.map(\.id) == [ref.id] else {
        throw Failure.test("Unexpected test window")
      }
      if let error = relocateSingleWindow(
        space, assign: { assignProcessSpace(ref.pid, $0) },
        arrived: { nativeMembership(ref.id) == [space] })
      {
        throw Failure.test(error)
      }
    }
  }

  // This smaller run can use any ordinary desktop, even when the main
  // display is in fullscreen. Only the four child processes are eligible.
  static func testScroll() throws {
    let screens = Region.screens()
    guard screens.count == 1, let screen = screens.first, AXIsProcessTrusted()
    else { throw Failure.test("Scroll test requires a single display and Accessibility") }
    var fixtures = [Fixture]()
    defer { for fixture in fixtures { fixture.stop() } }
    for _ in 0..<4 { fixtures.append(try Fixture(foreground: true)) }
    let refs = fixtures.map(\.ref).sorted { $0.id < $1.id }
    let access = WindowAccess()
    let manager = Tiler(access: access, rules: Rules(), onlyPIDs: Set(refs.map(\.pid)))
    defer { manager.stop() }
    func check(_ error: String?) throws {
      if let error { throw Failure.test(error) }
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
    }
    try check(nil)
    try check(manager.scan(screens, force: true))
    let normal = manager.engine.targets
    try requireTest(normal.count == 4, "Missing initial tiles")
    access.focus(refs[3])
    try check(nil)
    manager.select(.scroll)
    try check(manager.scan(screens, force: true))
    func visible(_ i: Int) -> Bool {
      guard let frame = visibleFrame(of: refs[i]) else { return false }
      return screen.bounds.contains(frame) && frame.height > screen.area.height - 2
    }
    try requireTest(visible(3) && !visible(0), "End column did not scroll into view")
    for index in [2, 1, 0] {
      try check(
        manager.scan(screens, force: true, action: .focus(.left), expected: refs[index + 1]))
      try requireTest(visible(index), "Failed to reveal column \(index)")
    }
    try check(manager.scan(screens, force: true, action: .resize(.wider), expected: refs[0]))
    try requireTest(
      (visibleFrame(of: refs[0])?.width ?? 0) > screen.area.width * 0.55, "Width failed")
    try check(manager.scan(screens, force: true, action: .swap(.right), expected: refs[0]))
    try requireTest(
      manager.engine.boards.values.contains { $0.strip.index == 1 } && visible(0), "Reorder failed")
    let wide = visibleFrame(of: refs[0])
    try check(manager.scan(screens, force: true, action: .maximize, expected: refs[0]))
    try requireTest(
      (visibleFrame(of: refs[0])?.width ?? 0) > screen.area.width * 0.8, "Maximize failed")
    try check(manager.scan(screens, force: true, action: .maximize, expected: refs[0]))
    try requireTest(
      visibleFrame(of: refs[0])?.width == wide?.width, "Column width lost after maximize")
    manager.select(.scroll, scrollStyle: .fullWidth)
    try check(manager.scan(screens, force: true))
    try requireTest(
      refs.allSatisfy { visibleFrame(of: $0)?.near(screen.area) == true },
      "Full Width left a partial column")
    try check(manager.scan(screens, force: true, action: .focus(.right), expected: refs[0]))
    try check(manager.scan(screens, force: true, action: .focus(.left), expected: refs[2]))
    manager.select(.scroll, scrollStyle: .columns)
    try check(manager.scan(screens, force: true))
    try requireTest(visibleFrame(of: refs[0])?.width == wide?.width, "Full Width lost custom width")
    print("Full Width real window frames, focus and column restoration passed")
    manager.select(.pinwheel)
    try check(manager.scan(screens, force: true))
    try requireTest(
      refs.allSatisfy { ref in
        guard let frame = visibleFrame(of: ref), let previous = normal[ref.id] else { return false }
        return frame.near(previous)
      }, "Restoration failed")
    print("Live Scroll focus, width, swap and return to four tiles passed")
  }

  static func testPrimaryLayouts() throws {
    let desktops = nativeDesktops()
    let regions = Region.screens()
    guard desktopSessionAvailable(), AXIsProcessTrusted(), let primary = NSScreen.screens.first,
      let current = Inventory(screens: regions, onlyPIDs: []),
      let key = current.active.first(where: {
        guard let area = current.areas[$0] else { return false }
        return area.width >= 910 && area.height >= 580
      }), let room = current.areas[key]
    else { throw Failure.test("Needs Accessibility and an ordinary desktop at least 910 × 580") }
    func verifyDesktops(_ phase: String) throws {
      let now = nativeDesktops()
      guard now == desktops, !now.isEmpty else {
        throw Failure.test(
          "Spaces changed during \(phase). Active before \(desktops.filter(\.active).map(\.id)), after \(now.filter(\.active).map(\.id))."
        )
      }
    }
    try verifyDesktops("setup")
    let x = room.minX + 22
    let y = room.minY + 22
    let area = CGRect(x: x, y: y, width: 864, height: 526)
    let screens = regions.map {
      Region(
        display: $0.display, bounds: $0.bounds, area: $0.display == key.display ? area : $0.area)
    }
    var fixtures = [Fixture]()
    defer { for fixture in fixtures { fixture.stop() } }
    let origin = CGPoint(x: x + 30, y: primary.frame.maxY - y - 230)
    for _ in 0..<4 { fixtures.append(try Fixture(origin: origin)) }
    let refs = fixtures.map(\.ref).sorted { $0.id < $1.id }
    let ids = Set(refs.map(\.pid))
    let access = WindowAccess()
    defer { access.release() }
    let manager = Tiler(access: access, rules: Rules(), onlyPIDs: ids)
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
    // A new accessory process can inherit the fullscreen Space even when
    // its initial rectangle is on the other display. Assign only our child.
    for fixture in fixtures where nativeMembership(fixture.ref.id) != [key.space] {
      try verifyDesktops("fixture placement")
      try fixture.move(to: key.space)
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
    guard let initial = Inventory(screens: screens, onlyPIDs: ids) else {
      throw Failure.test("Could not inspect primary layout fixtures")
    }
    guard Set(initial.rows.map(\.ref)) == Set(refs),
      initial.rows.allSatisfy({ $0.board == key && $0.visible })
    else {
      let details = refs.map { ref in
        let row = initial.rows.first { $0.ref == ref }
        return
          "Spaces \(nativeMembership(ref.id) ?? []) · \(row?.visible == true ? "visible" : "offscreen") · \(row?.frame ?? .zero)"
      }
      throw Failure.test("Expected fixture Space \(key.space) in \(room) · \(details)")
    }
    func check(_ mode: TileLayout, _ expected: [CGRect], _ custom: PrimaryPane? = nil) throws {
      manager.select(mode, primaryPanes: custom.map { [mode: $0] } ?? [:])
      for _ in 0..<8 {
        try verifyDesktops(mode.rawValue)
        if let error = manager.scan(screens, force: true) { throw Failure.test(error) }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.09))
        guard let rows = Inventory(screens: screens, onlyPIDs: ids)?.rows else { continue }
        if zip(refs, expected).allSatisfy({ ref, frame in
          rows.contains { $0.ref == ref && $0.board == key && $0.frame.near(frame) }
        }) {
          for (index, ref) in refs.enumerated() {
            try requireTest(
              manager.commands(for: ref)?.canMakePrimary == (index != 0),
              "Unexpected Make primary availability in \(mode.rawValue)")
          }
          return
        }
      }
      throw Failure.test("WindowServer did not confirm \(mode.rawValue) frames")
    }
    let tall =
      [CGRect(x: x, y: y, width: 514, height: 526)]
      + (0..<3).map {
        CGRect(x: x + 522, y: y + CGFloat($0 * 178), width: 342, height: 170)
      }
    let wide =
      [CGRect(x: x, y: y, width: 864, height: 311)]
      + (0..<3).map {
        CGRect(x: x + CGFloat($0 * 291), y: y + 319, width: $0 == 2 ? 282 : 283, height: 207)
      }
    try check(.tall, tall)
    try check(
      .tall, tall.map { $0.offsetBy(dx: $0.minX == x ? 350 : -522, dy: 0) },
      PrimaryPane(position: .right, percent: 60))
    try check(.wide, wide)
    try check(
      .wide, wide.map { $0.offsetBy(dx: 0, dy: $0.minY == y ? 215 : -319) },
      PrimaryPane(position: .bottom, percent: 60))
    try check(
      .centered,
      [
        CGRect(x: x + 220, y: y, width: 424, height: 526),
        CGRect(x: x, y: y, width: 212, height: 259),
        CGRect(x: x + 652, y: y, width: 212, height: 526),
        CGRect(x: x, y: y + 267, width: 212, height: 259),
      ])
    try verifyDesktops("final check")
    print("Live Tall left/right, Wide top/bottom and Centered passed with four isolated windows")
  }

  // Launch timing varies just after wake. Confirm the control window is
  // accessible before measuring a deliberate delay in its neighbor.
  static func waitForFixtures(
    _ first: Fixture, _ second: Fixture, screens: [Region], delayed: Bool = false
  ) throws {
    let ids: Set<Int32> = [first.ref.pid, second.ref.pid]
    let access = WindowAccess()
    defer { access.release() }
    let ready = delayed ? [first.ref] : [first.ref, second.ref]
    let deadline = Date(timeIntervalSinceNow: 2)
    repeat {
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.04))
      guard let rows = Inventory(screens: screens, onlyPIDs: ids)?.rows,
        rows.count == 2, Set(rows.map(\.ref)) == [first.ref, second.ref],
        rows.allSatisfy({ $0.visible && $0.board == rows[0].board }),
        let details = access.inspect(ready)?.windows, details.count == ready.count,
        details.allSatisfy({ $0.eligible && $0.resizable == true })
      else { continue }
      return
    } while Date() < deadline
    throw Failure.test("Disposable windows were not ready on the same visible desktop")
  }

  static func testOversizedWindow(screens: [Region], area: CGRect, destination: UInt64) throws {
    let wide = try Fixture(wideMinimum: true)
    defer { wide.stop() }
    let peer = try Fixture()
    defer { peer.stop() }
    try waitForFixtures(wide, peer, screens: screens)
    let ids: Set<Int32> = [wide.ref.pid, peer.ref.pid]
    let access = WindowAccess()
    defer { access.release() }
    let manager = Tiler(access: access, rules: Rules(), onlyPIDs: ids)
    if let message = manager.prepare(screens) { throw Failure.test(message) }
    try peer.move(to: destination)
    func check() throws {
      if let message = manager.scan(screens, force: true) { throw Failure.test(message) }
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.09))
    }
    for _ in 0..<5 { try check() }
    guard let original = nativeMembership(wide.ref.id)?.first,
      let actual = visibleFrame(of: wide.ref), actual.width == area.width + 13,
      actual.origin == area.origin, manager.engine.targets[wide.ref.id] == area,
      manager.engine.limits[wide.ref.id] == nil
    else {
      throw Failure.test(
        "A window wider than the work area lost its tile or failed to enforce its minimum")
    }
    try requireTest(
      wide.process.isRunning && kill(wide.ref.pid, SIGUSR2) == 0
        && waitUntil {
          access.inspect([wide.ref])?.windows?.first?.title == "Flexible width"
        }, "Could not release the test width")
    // A repeated scan must not keep writing the same failed request.
    try check()
    try requireTest(visibleFrame(of: wide.ref) == actual, "Width retries did not stop")
    // This is the same rectangle on another Space, so prior misses must expire.
    try wide.move(to: destination)
    try peer.move(to: original)
    try check()
    try requireTest(
      waitUntil {
        Inventory(screens: screens, onlyPIDs: ids)?.rows.contains {
          $0.ref == wide.ref && $0.board.space == destination && $0.frame.near(area)
        } == true
      }, "A new Space inherited old resize failures")
    try peer.move(to: destination)
    for _ in 0..<5 {
      try check()
      guard let rows = Inventory(screens: screens, onlyPIDs: ids)?.rows, rows.count == 2,
        rows.allSatisfy({ $0.board.space == destination && !$0.visible }),
        rows[0].frame.union(rows[1].frame).near(area), !rows[0].frame.intersects(rows[1].frame)
      else { continue }
      print("Live oversized window kept its tile, stopped retrying and split after moving Spaces")
      return
    }
    throw Failure.test("A prior oversized window overlapped the other tile")
  }

  static func checkOutlineOrder(
    _ a: Fixture, panel: WindowOutline, focus: FocusIndicator, focused: FocusTarget
  ) throws {
    let originalA = focused.frame
    // Ask WindowServer for the real front-to-back order across two
    // processes. Ordering above a parent also jumps above its children.
    panel.alphaValue = 0.01
    func stacking() -> [String] {
      let rows =
        CGWindowListCopyWindowInfo(
          [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
      return (rows ?? []).compactMap { row in
        guard let id = row[kCGWindowNumber as String] as? ID else { return nil }
        if id == ID(panel.windowNumber) { return "ring" }
        if id == a.ref.id { return "owner" }
        if row[kCGWindowOwnerPID as String] as? pid_t == a.ref.pid,
          let bounds = row[kCGWindowBounds as String] as? NSDictionary,
          CGRect(dictionaryRepresentation: bounds)?.size == CGSize(width: 164, height: 26)
        {
          return "popup"
        }
        return nil
      }
    }
    for showing in [true, false] {
      try requireTest(
        a.process.isRunning && kill(a.ref.pid, SIGUSR2) == 0, "Popup fixture stopped")
      let expected = showing ? ["popup", "owner", "ring"] : ["owner", "ring"]
      try requireTest(
        waitUntil { stacking() == expected },
        "Unexpected outline order as the child changed: \(stacking())")
      panel.show(around: originalA, color: .systemBlue, focused: a.ref)
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.06))
      try requireTest(
        stacking() == expected && focus.current == focused && panel.isVisible
          && !panel.isKeyWindow && panel.ignoresMouseEvents,
        "Reordering the outline covered the accessory panel: \(stacking())")
      // Extend only the outline to the top of the display, keeping
      // the fixture's bottom edge aligned with its suggestion panel.
      let top = NSScreen.screens[0].frame.maxY - NSScreen.screens[0].visibleFrame.maxY
      let flush = CGRect(
        x: originalA.minX, y: top, width: originalA.width,
        height: originalA.maxY - top)
      panel.show(around: flush, color: .systemBlue, focused: a.ref)
      let expectedEdge = showing ? expected : ["ring", "owner"]
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.06))
      try requireTest(
        waitUntil { stacking() == expectedEdge },
        "Clipped focus ring order: \(stacking())")
      try requireTest(
        panel.edgePanels.filter(\.isVisible).count == (showing ? 1 : 0),
        "Unexpected split in clipped outline")
      panel.show(around: originalA, color: .systemBlue, focused: a.ref)
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.06))
      try requireTest(
        waitUntil { stacking() == expected } && panel.edgePanels.allSatisfy { !$0.isVisible },
        "Front strip remained after returning to an ordinary outline")
    }
  }

  static func test() throws {
    guard desktopSessionAvailable() else {
      throw Failure.test("Unlock the Mac to run the live window checks")
    }
    let desktops = nativeDesktops()
    guard let source = desktops.first(where: { $0.display == 0 && $0.active && $0.ordinary }),
      let first = desktops.last(where: { $0.display == 0 && !$0.active && $0.ordinary }),
      let screen = Region.screens().first
    else { throw Failure.test("Requires two ordinary desktops") }
    let second =
      desktops.first(where: { $0.display == 0 && $0.ordinary && !$0.active && $0.id != first.id })
      ?? source
    let area = CGRect(x: screen.area.minX + 64, y: screen.area.minY + 64, width: 864, height: 526)
    // Inventory must know about every display, even when all the fixtures
    // start on the main display. Keep each test area small.
    let screens = Region.screens().map { region in
      let fixtureArea = CGRect(
        x: region.area.minX + 64, y: region.area.minY + 64,
        width: min(864, region.area.width - 96), height: min(526, region.area.height - 96))
      return Region(display: region.display, bounds: region.bounds, area: fixtureArea)
    }
    try testOversizedWindow(screens: screens, area: area, destination: first.id)
    let a = try Fixture()
    defer { a.stop() }
    let b = try Fixture(lateAX: true)
    defer { b.stop() }
    let ids: Set<Int32> = [a.ref.pid, b.ref.pid]
    try waitForFixtures(a, b, screens: screens, delayed: true)
    func inventory() throws -> Inventory {
      guard let inventory = Inventory(screens: screens, onlyPIDs: ids), inventory.rows.count == 2,
        Set(inventory.rows.map(\.ref)) == [a.ref, b.ref]
      else { throw Failure.test("Cannot inventory both fixture windows") }
      return inventory
    }
    let original = try inventory()
    try requireTest(
      desktops.allSatisfy { original.numbers[$0.id] == $0.number },
      "The tiler and desktop shortcuts disagree about Mission Control numbering")
    do {
      let access = WindowAccess()
      defer { access.release() }
      try requireTest(AXIsProcessTrusted(), "Test host needs Accessibility")
      let pointer = Tiler(access: access, rules: Rules(), layout: .pinwheel, onlyPIDs: ids)
      if let message = pointer.scan(screens, force: true) { throw Failure.test(message) }
      try requireTest(
        pointer.missingVisible == [b.ref] && pointer.engine.targets.isEmpty,
        "A partially accessible desktop must wait before moving either window. "
          + "Visible \(pointer.knownWindowPIDs.count), missing first \(pointer.missingVisible.contains(a.ref)), "
          + "missing second \(pointer.missingVisible.contains(b.ref)), targets \(pointer.engine.targets.count)"
      )
      try requireTest(
        pointer.scanReport
          == .inspected(
            candidates: 2, standard: 1, resizable: 1, targets: 0, aligned: 0, deferred: 1),
        "Unexpected partial scan report: \(pointer.scanReport.summary)")
      var discovery = WindowDiscovery()
      func nextCheck() -> WindowDiscovery.Retry? {
        discovery.retry(found: pointer.knownWindowPIDs, missing: pointer.missingVisible)
      }
      try requireTest(
        b.process.isRunning && kill(b.ref.pid, SIGUSR2) == 0, "Cannot reveal the second window")
      var attempts = 0
      while let retry = nextCheck() {
        try requireTest(retry.inspect && attempts < 6, "Unexpected launch retry")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: retry.delay))
        if let message = pointer.scan(screens, force: retry.inspect) { throw Failure.test(message) }
        attempts += 1
      }
      try requireTest(
        attempts > 0 && pointer.missingVisible.isEmpty && pointer.engine.targets.count == 2,
        "No layout after Accessibility became ready")
      guard let baseline = original.snapshot(access), baseline.windows.count == 2,
        baseline.windows.allSatisfy({ $0.resizable })
      else { throw Failure.test("AX did not identify both fixtures") }
      // Move just the two fixture windows behind the user's windows. Feed the
      // release locations into the same code used by the menu app, then read
      // the resulting geometry from WindowServer.
      do {
        func scan(_ drag: WindowDrag? = nil, regions: [Region] = screens) throws {
          if let message = pointer.scan(regions, force: true, drag: drag) {
            throw Failure.test(message)
          }
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.09))
        }
        func actual(_ ref: WindowRef) throws -> CGRect {
          guard let row = try inventory().rows.first(where: { $0.ref == ref && $0.visible }) else {
            throw Failure.test("Mouse fixture missing")
          }
          return row.frame
        }
        func settled(_ ref: WindowRef, at frame: CGRect, tolerance: CGFloat = 1) throws -> CGRect {
          let timeout = Date(timeIntervalSinceNow: 1.35)
          var result = try actual(ref)
          while !result.near(frame, tolerance: tolerance) && Date() < timeout {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.04))
            result = try actual(ref)
          }
          try requireTest(
            result.near(frame, tolerance: tolerance),
            "Fixture expected \(frame) but WindowServer returned \(result)")
          return result
        }
        guard let left = pointer.engine.targets[a.ref.id],
          let right = pointer.engine.targets[b.ref.id],
          !left.intersects(right)
        else { throw Failure.test("Missing launch split") }
        _ = try settled(a.ref, at: left)
        _ = try settled(b.ref, at: right)
        print("Live delayed Accessibility recovered two tiles after \(attempts) launch checks")
        try scan()
        try requireTest(
          pointer.scanReport
            == .inspected(candidates: 2, standard: 2, resizable: 2, targets: 2, aligned: 2),
          "Unexpected scan report: \(pointer.scanReport.summary)")
        guard let number = original.numbers[source.id] else {
          throw Failure.test("Missing desktop number for Float")
        }
        pointer.select(.pinwheel, desktopLayouts: [number: .float])
        try scan()
        try scan()
        try requireTest(
          pointer.engine.targets.isEmpty && pointer.commands(for: a.ref)?.canToggle == false,
          "Float desktop still manages tiles")
        let freeFrame = left.insetBy(dx: 36, dy: 42)
        access.place([PlacementRequest(a.ref, freeFrame)])
        _ = try settled(a.ref, at: freeFrame)
        try scan()
        _ = try settled(a.ref, at: freeFrame)
        pointer.select(.pinwheel, desktopLayouts: [:])
        try scan()
        _ = try settled(a.ref, at: left)
        _ = try settled(b.ref, at: right)
        print("Live Float desktop preserved a manual frame and returned to Pinwheel")
        let originalA = try actual(a.ref)
        let originalB = try actual(b.ref)
        try requireTest(
          a.process.isRunning && kill(a.ref.pid, SIGUSR2) == 0
            && waitUntil {
              access.inspect([a.ref])?.windows?.first?.title == "Settings — Example"
            }, "Fixture title did not change")
        try scan()
        try requireTest(
          pointer.commands(for: a.ref)?.placement == .tile,
          "A change of title floated the first window")
        _ = try settled(a.ref, at: originalA)
        _ = try settled(b.ref, at: originalB)
        print("Live title change left both tiles in place")
        do {
          // Model Terminal rounding down to a character boundary before a drag.
          var grid = pointer.engine
          let (first, second) = originalA.minX < originalB.minX ? (a.ref, b.ref) : (b.ref, a.ref)
          var rounded = grid.targets[first.id]!
          rounded.size.width -= 2
          access.place([PlacementRequest(first, rounded)])
          _ = try settled(first, at: rounded, tolerance: 0.1)
          guard let before = try inventory().snapshot(access) else {
            throw Failure.test("Missing rounded window")
          }
          var larger = rounded
          larger.size.width += 64
          access.place([PlacementRequest(first, larger)])
          _ = try settled(first, at: larger)
          guard let after = try inventory().snapshot(access) else {
            throw Failure.test("Missing resized window")
          }
          let resize = WindowDrag(
            start: CGPoint(x: rounded.maxX, y: rounded.midY),
            end: CGPoint(x: larger.maxX, y: larger.midY), behavior: .swap, resize: true)
          guard grid.finishDrag(resize, from: before, to: after),
            let next = grid.arrange(after)[second.id], next.minX == larger.maxX + defaultGap
          else { throw Failure.test("Rounded resize missed the shared divider") }
          access.place([PlacementRequest(second, next)])
          _ = try settled(second, at: next)
          access.place([PlacementRequest(a.ref, originalA), PlacementRequest(b.ref, originalB)])
          _ = try settled(a.ref, at: originalA)
          _ = try settled(b.ref, at: originalB)
          print("Live grid-rounded resize and neighbor reflow passed")
        }
        try requireTest(
          pointer.commands(for: a.ref)?.sizes == [.wider, .narrower], "Incorrect divider choices")
        // Compare the real display's working area with a reduced copy for our
        // two windows. Changing only the top by one point must move both.
        let scale = NSScreen.screens[0].backingScaleFactor
        let visible = Region.screens(padding: .uniform(0))[0].area
        for top in [18, 18 + Int(scale)] {
          let edges = EdgePadding(top: top, right: 12, bottom: 26, left: 6, unit: .pixels)
          let live = Region.screens(padding: edges)[0]
          let dx = live.area.minX - visible.minX
          let dy = live.area.minY - visible.minY
          let dw = visible.width - live.area.width
          let dh = visible.height - live.area.height
          try requireTest(
            dx == 6 / scale && dy == CGFloat(top) / scale && dw == 18 / scale
              && dh == CGFloat(top + 26) / scale, "Wrong per-edge display conversion")
          let adjusted = CGRect(
            x: area.minX + dx, y: area.minY + dy, width: area.width - dw, height: area.height - dh)
          var regions = screens
          regions[0] = Region(display: live.display, bounds: live.bounds, area: adjusted)
          try scan(regions: regions)
          let one = try settled(a.ref, at: pointer.engine.targets[a.ref.id]!, tolerance: 0.1)
          let two = try settled(b.ref, at: pointer.engine.targets[b.ref.id]!, tolerance: 0.1)
          try requireTest(
            one.union(two) == adjusted
              && abs(one.midX - two.midX) - (one.width + two.width) / 2 == defaultGap,
            "Independent edges changed the gap between windows")
        }
        try scan()
        _ = try settled(a.ref, at: originalA, tolerance: 0.1)
        _ = try settled(b.ref, at: originalB, tolerance: 0.1)
        print("Live pixel padding, one-point move, unchanged gap and exact restoration passed")
        // Apply zero and uniform spacing to the fixtures without editing
        // the user's Window Manager preferences or their Wahoo config.
        for points: CGFloat in [0, 13, 0] {
          var regions = screens
          let adjusted = area.insetBy(dx: points, dy: points)
          regions[0] = Region(
            display: screens[0].display, bounds: screens[0].bounds, area: adjusted)
          pointer.select(.pinwheel, gap: points)
          try scan(regions: regions)
          let one = try settled(a.ref, at: pointer.engine.targets[a.ref.id]!, tolerance: 0.1)
          let two = try settled(b.ref, at: pointer.engine.targets[b.ref.id]!, tolerance: 0.1)
          try requireTest(
            one.union(two) == adjusted && (one.minX < two.minX) == (originalA.minX < originalB.minX)
              && abs(one.midX - two.midX) - (one.width + two.width) / 2 == points,
            "Changing spacing moved a tile to the other side or left an unexpected gap")
        }
        pointer.select(.pinwheel, gap: defaultGap)
        try scan()
        _ = try settled(a.ref, at: originalA, tolerance: 0.1)
        _ = try settled(b.ref, at: originalB, tolerance: 0.1)
        print("Live zero and uniform spacing kept tile order and restored both frames exactly")
        // Use a copy of the live engine and supply focus for this fixture
        // only. Never activate the helper over the user's frontmost app.
        var actions = pointer.engine
        func edit(_ action: LayoutAction) throws -> CGRect {
          guard var scene = try inventory().snapshot(access), let target = scene.byID[a.ref.id],
            scene.windows.count == 2, target.ref == a.ref
          else { throw Failure.test("Missing test target") }
          scene.focused = target.id
          _ = actions.arrange(scene)
          if let error = actions.edit(action, on: target, in: scene) { throw Failure.test(error) }
          let plan = actions.arrange(scene)
          let placements = [a.ref, b.ref].compactMap { ref in
            plan[ref.id].map { PlacementRequest(ref, $0) }
          }
          try requireTest(placements.count == plan.count, "Unexpected window in fixture")
          access.place(placements)
          _ = try settled(b.ref, at: actions.targets[b.ref.id]!)
          return try settled(a.ref, at: actions.targets[a.ref.id]!)
        }
        let wider = try edit(.resize(.wider))
        try requireTest(wider.width > originalA.width, "Tile did not grow")
        let zoom = try edit(.maximize)
        try requireTest(zoom.near(area), "Maximize missed the work area")
        let unzoom = try edit(.maximize)
        try requireTest(unzoom.near(wider), "Restore lost divider")
        _ = try edit(.resize(.narrower))
        let undone = try edit(.undo)
        try requireTest(undone.near(wider), "Undo lost divider")
        let originalAgain = try edit(.resize(.narrower))
        try requireTest(originalAgain.near(originalA), "Reverse resize failed")
        print("Live resize, maximize, exact restore and undo on disposable windows passed")
        if screens.count > 1 {
          func transfer(_ step: DisplayStep) throws {
            guard var current = try inventory().snapshot(access),
              let source = current.byID[a.ref.id],
              source.ref == a.ref
            else { throw Failure.test("Missing display fixture") }
            current.focused = a.ref.id
            let plan = try DisplayMove.plan(
              step, window: source, in: current, engine: pointer.engine, pinned: false)
            if let message = pointer.sendToDisplay(plan, screens: screens, from: current) {
              throw Failure.test(message)
            }
            try scan()
            let actual = try inventory()
            try requireTest(
              actual.rows.contains {
                $0.ref == a.ref && $0.board == plan.destination && $0.visible
                  && $0.frame.near(plan.frame)
              }, "Display move did not match the plan")
            try requireTest(actual.active == current.active, "Display move switched a Space")
          }
          try transfer(.next)
          _ = try settled(b.ref, at: area)
          try transfer(.previous)
          _ = try settled(a.ref, at: originalA)
          _ = try settled(b.ref, at: originalB)
          print("Live cross-display move, both reflows and restoration passed")
        }
        let moved = originalA.offsetBy(dx: originalB.midX - originalA.midX, dy: 30)
        func release(_ from: CGRect, _ to: CGRect, _ behavior: DragBehavior) throws {
          access.place([PlacementRequest(a.ref, to)])
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.06))
          _ = try settled(a.ref, at: to)
          let drag = WindowDrag(
            start: CGPoint(x: from.midX, y: from.minY + 12),
            end: CGPoint(x: to.midX, y: to.minY + 12), behavior: behavior, resize: true)
          let previous = pointer.engine.targets
          let highlight = pointer.dropTarget(drag)?.frame
          try requireTest(
            highlight == (behavior == .swap ? originalB : nil), "Incorrect live drop outline")
          let untouched = try actual(a.ref)
          try requireTest(
            pointer.engine.targets == previous && untouched.near(to), "Hover changed placement")
          try scan(drag)
        }
        let textDrag = WindowDrag(
          start: CGPoint(x: originalA.midX, y: originalA.midY),
          end: CGPoint(x: originalB.midX, y: originalB.midY), behavior: .swap, resize: false)
        try requireTest(
          pointer.dropTarget(textDrag) == nil, "A stationary window triggered a drop outline")
        // Model a selection and then move the disposable window. Leave real
        // keyboard focus, pointer and foreground app untouched throughout.
        do {
          let panel = WindowOutline()
          panel.alphaValue = 0
          let focus = FocusIndicator(panel: panel)
          let preview = DropPreview(panel: panel)
          defer {
            preview.cancel()
            focus.cancel()
            panel.close()
          }
          let focused = FocusTarget(ref: a.ref, frame: originalA)
          focus.update(color: .systemBlue, front: { a.ref.pid }, resolve: { _ in focused })
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
          try requireTest(focus.current == focused && panel.isVisible, "Fixture focus ring missing")
          try checkOutlineOrder(a, panel: panel, focus: focus, focused: focused)
          panel.alphaValue = 0
          _ = try settled(a.ref, at: originalA)
          _ = try settled(b.ref, at: originalB)
          print("Live focus outline stayed below the owner and its attached popup across refreshes")
          let cursor = DragPointer(point: textDrag.end, option: false, down: true)
          preview.begin(
            at: textDrag.start, behavior: .swap, color: .systemBlue,
            queue: DispatchQueue(label: "Wahoo.tests.selection"), pointer: { cursor },
            focus: focus, resolve: { _ in nil }, released: { _ in })
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
          try requireTest(
            panel.isVisible && focus.current == focused && preview.highlighted == nil,
            "Selecting text hid the focus outline")
          access.place([PlacementRequest(a.ref, moved)])
          _ = try settled(a.ref, at: moved)
          let timeout = Date(timeIntervalSinceNow: 1)
          while panel.isVisible && Date() < timeout {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
          }
          try requireTest(
            !panel.isVisible && focus.current == nil, "Moving window left a stale ring")
          print("Live selection drag kept the focus outline and window movement cleared it")
        }
        try release(originalA, moved, .swap)
        try requireTest(pointer.commands(for: a.ref)?.canUndo == true, "Missing undo after swap")
        let swappedA = try settled(a.ref, at: originalB)
        let swappedB = try settled(b.ref, at: originalA)
        try requireTest(
          swappedA.near(originalB) && swappedB.near(originalA),
          "WindowServer didn't receive the swap")
        let drop = swappedA.offsetBy(dx: -100, dy: 45)
        try release(swappedA, drop, .float)
        try scan()
        let finalA = try settled(a.ref, at: drop)
        let finalB = try settled(b.ref, at: area)
        try requireTest(
          finalA.near(drop) && finalB.near(area),
          "Floating drop or neighboring tile failed. Expected \(drop), \(area) and got \(finalA), \(finalB)"
        )
        let edgePosition = CGRect(
          x: area.minX + 2, y: area.minY + 35, width: drop.width, height: drop.height)
        access.place([PlacementRequest(a.ref, edgePosition)])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.09))
        var edge = WindowDrag(
          start: CGPoint(x: drop.minX + 18, y: drop.minY + 14),
          end: CGPoint(x: edgePosition.minX + 18, y: edgePosition.minY + 14), behavior: .float,
          resize: true)
        let firstTile = originalA.minX < originalB.minX ? originalA : originalB
        let secondTile = originalA.minX < originalB.minX ? originalB : originalA
        try requireTest(pointer.dropTarget(edge) == nil, "Plain floating drag showed an outline")
        edge.option = true
        try requireTest(pointer.dropTarget(edge)?.frame == firstTile, "Edge snap preview missing")
        let hoverFrame = try actual(b.ref)
        try requireTest(
          hoverFrame.near(area), "Neighbor moved during hover. Expected \(area), got \(hoverFrame)")
        try scan(edge)
        try scan()
        let snapped = try settled(a.ref, at: firstTile)
        let neighbor = try settled(b.ref, at: secondTile)
        try requireTest(
          snapped.near(firstTile) && neighbor.near(secondTile),
          "Option edge snap differed from preview")
        print("Live read-only hover, swap, float and Option edge snap back passed")
        // Move only the disposable fixture. Supply pointer positions separately
        // so the menu bar and the user's active Space are left alone.
        func dragZoom(_ from: CGRect, via moved: CGRect, end: CGPoint, to expected: CGRect) throws {
          access.place([PlacementRequest(a.ref, moved)])
          _ = try settled(a.ref, at: moved)
          let gesture = WindowDrag(
            start: CGPoint(x: from.midX, y: from.minY + 14), end: end, behavior: .swap,
            resize: true, dragToMaximize: true)
          try requireTest(pointer.dropTarget(gesture)?.frame == expected, "Wrong maximize preview")
          try scan(gesture)
          _ = try settled(a.ref, at: expected)
        }
        try dragZoom(
          firstTile, via: firstTile.offsetBy(dx: 40, dy: 0),
          end: CGPoint(x: firstTile.midX + 40, y: screens[0].bounds.minY + 1), to: area)
        try dragZoom(
          area, via: area.offsetBy(dx: 0, dy: 48),
          end: CGPoint(x: area.midX, y: area.minY + 62), to: firstTile)
        _ = try settled(b.ref, at: secondTile)
        print("Live top-edge maximize and drag-down restore matched both previews")
        // Move a real bottom-right fixture into the lower third of the tall
        // left tile. The hover must show its future half without disturbing
        // either neighbor. A second drag restores the default three tiles.
        let third = try Fixture()
        defer { third.stop() }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        let refs = [a.ref, b.ref, third.ref]
        let trio = Tiler(
          access: access, rules: Rules(), layout: .pinwheel, onlyPIDs: Set(refs.map(\.pid)))
        func settleTrio(_ drag: WindowDrag? = nil) throws {
          for attempt in 0..<8 {
            if let error = trio.scan(screens, force: true, drag: attempt == 0 ? drag : nil) {
              throw Failure.test(error)
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
            if refs.allSatisfy({ ref in
              guard let frame = visibleFrame(of: ref), let expected = trio.engine.targets[ref.id]
              else { return false }
              return frame.near(expected)
            }) {
              return
            }
          }
          throw Failure.test("Three-window layout did not settle")
        }
        try settleTrio()
        let initial = trio.engine.targets
        guard
          let moving = refs.first(where: {
            initial[$0.id]?.maxX == area.maxX && initial[$0.id]?.minY != area.minY
          }),
          let tall = refs.first(where: { initial[$0.id]?.height == area.height }),
          let sibling = refs.first(where: { $0 != tall && $0 != moving }),
          let bottomRight = initial[moving.id], let left = initial[tall.id]
        else { throw Failure.test("Expected initial three-window Pinwheel layout") }
        let bottomLeft = CGRect(
          x: left.minX, y: bottomRight.minY, width: left.width, height: bottomRight.height)
        func stack(from: CGRect, to: CGRect) throws {
          let fromPoint = CGPoint(x: from.midX, y: from.minY + 14)
          let toPoint = CGPoint(x: to.midX, y: to.midY)
          let drag = WindowDrag(start: fromPoint, end: toPoint, behavior: .swap, resize: true)
          let moved = from.offsetBy(dx: toPoint.x - fromPoint.x, dy: toPoint.y - fromPoint.y)
          let previous = trio.engine.targets
          access.place([PlacementRequest(moving, moved)])
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
          try requireTest(trio.dropTarget(drag)?.frame == to, "Incorrect live corner preview")
          try requireTest(trio.engine.targets == previous, "Corner preview changed the layout")
          try settleTrio(drag)
          try requireTest(visibleFrame(of: moving) == to, "Corner drop differed from preview")
        }
        try stack(from: bottomRight, to: bottomLeft)
        try requireTest(
          visibleFrame(of: sibling)?.height == area.height
            && visibleFrame(of: tall)?.maxY == bottomLeft.minY - defaultGap,
          "Opposite tile did not expand or left tiles overlapped")
        try stack(from: bottomLeft, to: bottomRight)
        try requireTest(trio.engine.targets == initial, "Reverse drop did not restore Pinwheel")
        print(
          "Live three-window Pinwheel corner preview, left stack, full-height right and reverse drag passed"
        )
      }
      let worker = Tiler(access: access, rules: Rules(), onlyPIDs: ids)
      if let issue = worker.prepare(screens) { throw Failure.test(issue) }
      try a.move(to: first.id)
      try b.move(to: first.id)
      func checkLayout(_ count: Int) throws {
        for _ in 0..<14 {
          if let msg = worker.scan(screens, force: true) { throw Failure.test(msg) }
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
          let rows = try inventory().rows
          let match = rows.allSatisfy { row in
            guard let requested = worker.engine.targets[row.ref.id] else { return false }
            return row.frame.near(requested)
          }
          if match && worker.engine.targets.count == count { return }
        }
        let rows = try inventory().rows
        throw Failure.test(
          "Requested \(worker.engine.targets), got \(rows.map { ($0.ref.id,$0.frame) })")
      }
      try checkLayout(2)
      let halves = try inventory().rows.map(\.frame)
      try requireTest(
        !halves[0].intersects(halves[1]) && halves[0].union(halves[1]).near(area),
        "Expected two clean tiles")
      _ = access.inspect([b.ref])
      try b.move(to: second.id)
      try checkLayout(2)
      let after = try inventory().rows
      try requireTest(after.allSatisfy { $0.frame.near(area) }, "Inactive source did not expand")
      try requireTest(
        after.contains { $0.ref == a.ref && !$0.visible && $0.board.space == first.id },
        "Source was not inactive")
      try b.move(to: first.id)
      try checkLayout(2)
      try b.move(to: second.id)
      try checkLayout(2)
      let survivor = try inventory().rows.first { $0.ref == a.ref }
      try requireTest(
        survivor?.frame.near(area) == true && survivor?.visible == false,
        "Repeated move left the source half tiled")
      print("Live reflow of the inactive desktop passed")

      // Send four real windows to the same inactive desktop in order. Read
      // the resulting rectangles back from WindowServer, not from the plan.
      let c = try Fixture()
      defer { c.stop() }
      let d = try Fixture()
      defer { d.stop() }
      let sequence = [a, b, c, d]
      let only = Set(sequence.map { $0.ref.pid })
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.22))
      let pinwheel = Tiler(access: access, rules: Rules(), layout: .pinwheel, onlyPIDs: only)
      if let message = pinwheel.prepare(screens) { throw Failure.test(message) }
      try c.move(to: second.id)
      try d.move(to: second.id)
      let x = area.minX
      let y = area.minY
      let left = CGRect(x: x, y: y, width: 428, height: 526)
      let right = CGRect(x: x + 436, y: y, width: 428, height: 526)
      let tl = CGRect(x: x, y: y, width: 428, height: 259)
      let tr = CGRect(x: x + 436, y: y, width: 428, height: 259)
      let br = CGRect(x: x + 436, y: y + 267, width: 428, height: 259)
      let bl = CGRect(x: x, y: y + 267, width: 428, height: 259)
      func checkPinwheelFrames(_ expected: [CGRect]) throws {
        var actual = [ID: CGRect]()
        for _ in 0..<6 {
          if let msg = pinwheel.scan(screens, force: true) { throw Failure.test(msg) }
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
          guard let state = Inventory(screens: screens, onlyPIDs: only) else { continue }
          let rows = state.rows.filter { $0.board.space == first.id && !$0.visible }
          actual = Dictionary(uniqueKeysWithValues: rows.map { ($0.ref.id, $0.frame) })
          if actual.count == expected.count
            && expected.indices.allSatisfy({
              actual[sequence[$0].ref.id]?.near(expected[$0]) == true
            })
          {
            return
          }
        }
        throw Failure.test("Expected Pinwheel \(expected), got \(actual)")
      }
      try checkPinwheelFrames([area])
      try b.move(to: first.id)
      try checkPinwheelFrames([left, right])
      try c.move(to: first.id)
      try checkPinwheelFrames([left, tr, br])
      try d.move(to: first.id)
      try checkPinwheelFrames([tl, tr, br, bl])
      try d.move(to: second.id)
      try checkPinwheelFrames([left, tr, br])
      try d.move(to: first.id)
      try checkPinwheelFrames([tl, tr, br, bl])
      pinwheel.select(.dwindle)
      if let msg = pinwheel.scan(screens, force: true) { throw Failure.test(msg) }
      pinwheel.select(.pinwheel)
      try checkPinwheelFrames([tl, tr, br, bl])
      print(
        "Live clockwise Pinwheel passed at 1 → 2 → 3 → 4 → 3 → 4 windows and after switching layouts"
      )
      pinwheel.select(.pinwheel, pinwheelDirection: .mirrored)
      try checkPinwheelFrames([tr, tl, bl, br])
      try d.move(to: second.id)
      try checkPinwheelFrames([right, tl, bl])
      try c.move(to: second.id)
      try checkPinwheelFrames([right, left])
      try c.move(to: first.id)
      try checkPinwheelFrames([right, tl, bl])
      try d.move(to: first.id)
      try checkPinwheelFrames([tr, tl, bl, br])
      pinwheel.select(.pinwheel, pinwheelDirection: .clockwise)
      try checkPinwheelFrames([tl, tr, br, bl])
      print(
        "Live mirrored Pinwheel, two columns, left stack and return to clockwise passed")
      // Subscribe through the same native observer used by the menu app.
      // Trigger only the fixture's own close handler on its inactive desktop.
      let events = WindowEvents()
      final class Receipt { var arrived = false }
      let receipt = Receipt()
      let token = NotificationCenter.default.addObserver(
        forName: WindowEvents.changed, object: nil, queue: .main
      ) { _ in
        receipt.arrived = true
      }
      defer {
        events.update([])
        NotificationCenter.default.removeObserver(token)
      }
      events.update([d.ref.pid])
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
      receipt.arrived = false
      guard d.process.isRunning, kill(d.ref.pid, SIGUSR1) == 0 else {
        throw Failure.test("Test fixture exited early")
      }
      let deadline = Date(timeIntervalSinceNow: 1.5)
      while !receipt.arrived && Date() < deadline {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.025))
      }
      try requireTest(receipt.arrived, "Native window close notification did not arrive")
      try checkPinwheelFrames([left, tr, br])
      print("Native Accessibility notification and reflow after an offscreen close passed")
      try requireTest(nativeDesktops() == desktops, "Active desktop changed")
      print(
        "Live Accessibility Dwindle split, inactive source reflow and return passed"
      )
    }
  }

}
