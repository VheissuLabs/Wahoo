import Cocoa

func trace(_ message: String) { print(message) }

@main enum NativeControls {
  @MainActor static func main() throws {
    if CommandLine.arguments.dropFirst().first == "--replay" {
      do {
        let data = FileHandle.standardInput.readData(ofLength: 262145)
        let scenario = try DiagnosticReplay.decode(data)
        print("Replay · \(DiagnosticReplay.replay(scenario))")
      } catch {
        print("Cannot replay synthetic scenario (\(error))")
        exit(2)
      }
      return
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--test-scripts" {
      try checkScripts(CommandLine.arguments[2])
      return
    }
    if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--test-lock" {
      let folder = URL(fileURLWithPath: CommandLine.arguments[2])
      exit(try ManagerLock(in: folder) == nil ? 0 : 1)
    }
    try DiagnosticReplay.check()
    try testInstance()
    precondition(!desktopSessionAvailable(nil))
    precondition(!desktopSessionAvailable(["CGSSessionScreenIsLocked": true]))
    precondition(!desktopSessionAvailable([kCGSessionOnConsoleKey as String: false]))
    precondition(desktopSessionAvailable([kCGSessionOnConsoleKey as String: true]))
    // Impossible targets guarantee no user desktop could change even if
    // the console becomes active during this check.
    if !desktopSessionAvailable() {
      let move = moveAndFollow(0, app: nil)
      let focus = focusDesktop(0)
      if !desktopSessionAvailable() {
        precondition(move == "Desktop unavailable" && focus == move)
        print("Inactive-session move and switch refusal passed")
      }
    }
    testHotkeys()
    try testDesktopShortcuts()
    testDesktopNumbers()
    testWorkspaceSwitch()
    testRebinding()
    try testOptionalKeys()
    try testPairedKeys()
    testWindowCoverage()
    testWindowDiscovery()
    testWebHandlers()
    testDeferredLayouts()
    testTitleBar()
    testMenu()
  }

  static func testWorkspaceSwitch() {
    let screen = CGRect(x: -1440, y: 0, width: 1440, height: 900)
    let regions = [Region(display: "external", bounds: screen, area: screen.insetBy(dx: 8, dy: 40))]
    func surface(
      _ id: ID, _ owner: String, _ layer: Int, visible: Bool = true, frame: CGRect = screen
    ) -> NSDictionary {
      [
        kCGWindowNumber: id, kCGWindowOwnerName: owner, kCGWindowLayer: layer,
        kCGWindowIsOnscreen: visible, kCGWindowBounds: frame.dictionaryRepresentation,
      ]
    }
    let focused = FocusTarget(ref: WindowRef(id: 1, pid: 2), frame: screen)
    precondition(!focused.needsOverviewCheck(screen.offsetBy(dx: 120, dy: 0)))
    precondition(focused.needsOverviewCheck(screen.offsetBy(dx: 0, dy: 1)))
    precondition(focused.needsOverviewCheck(screen.insetBy(dx: 1, dy: 1)))
    precondition(!focused.needsOverviewCheck(screen))
    var motion = OverviewReturn(focused)
    motion.observe(screen)
    precondition(!motion.restored)
    for _ in 0..<100 { motion.observe(screen.insetBy(dx: 30, dy: 30)) }
    precondition(!motion.restored)
    motion.observe(screen)
    precondition(motion.restored)
    motion.observe(screen.offsetBy(dx: 0, dy: 1))
    precondition(!motion.restored)
    motion.observe(screen)
    precondition(motion.restored)
    motion.observe(nil)
    precondition(!motion.restored)
    // Replay the idle Dock and both observed Mission Control sequences.
    func detected(_ rows: [NSDictionary]) -> ID? {
      rows.lazy.compactMap { Inventory.overviewSurface($0, screens: regions) }.first
    }
    let dock = surface(76, "Dock", 20)
    precondition(detected([dock]) == nil)
    precondition(detected([dock, surface(192, "Dock", 20), surface(191, "Dock", 18)]) == 191)
    precondition(detected([dock, surface(37, "WindowManager", 19)]) == 37)
    precondition(detected([dock, surface(37, "WindowManager", 19, visible: false)]) == nil)
    precondition(detected([surface(1, "Dock", 18, visible: false)]) == nil)
    precondition(detected([surface(2, "Dock", 18, frame: regions[0].area)]) == nil)
    precondition(detected([surface(3, "Dock", 19), surface(4, "WindowManager", 18)]) == nil)
    precondition(detected([surface(5, "Other", 18), surface(6, "Other", 19)]) == nil)
    let first = Desktop(id: 11, number: 1, display: 0, active: true, uuid: UUID())
    let last = Desktop(id: 91, number: 3, display: 0, active: false, uuid: UUID())
    let original = [first, last]
    let arrived = [
      Desktop(id: 11, number: 1, display: 0, active: false, uuid: first.uuid),
      Desktop(id: 91, number: 3, display: 0, active: true, uuid: last.uuid),
    ]
    let replaced = [first, Desktop(id: 91, number: 3, display: 0, active: false, uuid: UUID())]
    for reason in ["ok", "already", "locked", "changed", "key", "sibling", "interrupted", "failed"]
    {
      var live = reason == "already" ? arrived : reason == "changed" ? replaced : original
      var sent: [Int] = []
      var rollback = false
      let outcome = finishWorkspaceSwitch(
        to: last, from: original, desktops: { live },
        ready: { reason != "locked" && (reason != "sibling" || sent.isEmpty) },
        sendKey: { number in
          sent.append(number)
          if reason == "ok" { live = arrived }
          if reason == "interrupted" { live = replaced }
          return reason == "ok"
        },
        rollback: {
          rollback = true
          return reason != "failed"
        })
      precondition(sent == (["already", "locked", "changed"].contains(reason) ? [] : [3]), reason)
      precondition(rollback == (reason == "key" || reason == "failed"), reason)
      switch reason {
      case "already", "ok": precondition(outcome == .followed)
      case "key": precondition(outcome == .rolledBack)
      default: precondition(outcome == .unconfirmed)
      }
    }
    print(
      "Workspace switch, safe rollback, sibling, changed Space and locked-session checks passed")
  }

  static func testDesktopNumbers() {
    func group(_ ids: [UInt64], active: UInt64) -> [String: Any] {
      let spaces: [[String: Any]] = ids.map { ["id64": $0, "type": $0 >= 100 ? 4 : 0] }
      return ["Current Space": ["id64": active], "Spaces": spaces]
    }
    // Mission Control keeps Desktop 3 on ID 8, even with fullscreen apps
    // before, after or in between the numbered desktops.
    let second = group([104, 96], active: 96)
    var groups = [group([1, 2], active: 2), second]
    groups[1]["Display Identifier"] = "External"
    let indexed = Desktop.indexed(groups)!
    let focused = DesktopWindow(id: 12, spaces: [2], onscreen: true)
    precondition(
      Controls.menuDesktop(focused, spaces: indexed, groups: groups, display: "external") == 2)
    precondition(
      Controls.menuDesktop(nil, spaces: indexed, groups: groups, display: "external") == 3)
    precondition(Controls.menuDesktop(nil, spaces: indexed, groups: groups, display: nil) == nil)
    let fullscreenGroups = [group([1, 104], active: 104)]
    precondition(
      Controls.menuDesktop(
        nil, spaces: Desktop.indexed(fullscreenGroups)!, groups: fullscreenGroups, display: nil)
        == nil)
    for ids: [UInt64] in [
      [3, 4, 8, 9, 10], [3, 4, 102, 8, 9, 10], [101, 3, 4, 102, 103, 8, 9, 10, 105],
    ] {
      let spaces = Desktop.indexed([group(ids, active: 4), second])!
      let ordinary = spaces.filter(\.ordinary)
      precondition(ordinary.compactMap(\.number) == [1, 2, 3, 4, 5, 6])
      precondition(ordinary.map(\.id) == [3, 4, 8, 9, 10, 96])
      precondition(ordinary.last?.display == 1 && ordinary.last?.active == true)
      let destination = ordinary.first { $0.number == 3 }!
      let source = DesktopWindow(id: 12, spaces: [4], onscreen: true)
      precondition(
        planMove([source], desktops: spaces, destination: destination, pinned: false) == .single(12)
      )
    }
    precondition(
      Desktop.indexed([["Current Space": ["id64": UInt64(3)], "Spaces": [["type": 0]]]]) == nil)
    var active: UInt64 = 102
    func read() -> [Desktop] {
      Desktop.indexed([group([3, 4, 102, 8, 9, 10], active: active)])!
    }
    let fullscreen = read().first { $0.active }!
    precondition(fullscreen.id == 102 && fullscreen.number == nil)
    let win = DesktopWindow(id: 14, spaces: [102], onscreen: true)
    let move = planMove([win], desktops: read(), destination: read()[3], pinned: false)
    precondition(move == .unavailable("Window is fullscreen or on multiple Spaces"))
    if desktopSessionAvailable() {
      // Supply both callbacks so this never sends a real keystroke.
      var sent = [Int]()
      func send(_ number: Int) -> Bool {
        sent.append(number)
        active = 8
        return true
      }
      precondition(focusDesktop(3, desktops: read, sendKey: send) == "Desktop 3")
      precondition(focusDesktop(3, desktops: read, sendKey: send) == "Desktop 3")
      precondition(focusDesktop(6, desktops: read, sendKey: send) == "No ordinary Desktop 6")
      precondition(sent == [3])
    }
    print("Fullscreen Spaces leave desktop numbers, move targets and switch keys intact")
  }

  static func testInstance() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let process = Process()
    process.executableURL = Bundle.main.executableURL
    process.arguments = ["--test-lock", directory.path]
    try withExtendedLifetime(ManagerLock(in: directory)!) { _ in
      try process.run()
      process.waitUntilExit()
      precondition(process.terminationStatus == 0)
    }
    precondition((try? ManagerLock(in: directory)) != nil)
    print("Competing manager refused and shared lock released on exit")
  }

  static func testHotkeys() {
    let keyboard = Keyboard(unbind: { _ in })
    let list = Preferences().assignedKeys
    precondition(list.count == 33)
    precondition(Set(list.map(\.id)).count == list.count)
    precondition(list.allSatisfy { KeyChord($0.chord!.text) == $0.chord })
    precondition(Set(list.compactMap(\.chord)).count == list.count)
    var calls = [Int32]()
    let missing = keyboard.register(disabled: []) { code, flags, index in
      let b = list[Int(index)]
      precondition(b.chord?.code == Int(code) && b.chord?.flags == Int(flags))
      calls.append(index)
      return index == 4 ? -9878 : 0
    }
    precondition(missing == ["⌃⇧5"] && keyboard.count == 32 && keyboard.moveCount == 8)
    calls = []
    let retry = keyboard.register(disabled: []) { _, _, index in
      calls.append(index)
      return 0
    }
    precondition(retry.isEmpty && calls == [4])
    precondition(keyboard.count == 33 && keyboard.moveCount == 9)
    var fired = [Hotkey.Command]()
    keyboard.desktop = { fired.append(.desktop($0, move: $1)) }
    keyboard.handle = { fired.append(.layout($0)) }
    for index in list.indices { keyboard.press(index) }
    keyboard.press(-1)
    keyboard.press(1000)
    precondition(fired == list.map(\.command))
    for (i, code) in [18, 19, 20, 21, 23, 22, 26, 28, 25].enumerated() {
      precondition(
        list.contains(
          Hotkey(code: code, flags: cmdKey, name: "⌘\(i+1)", command: .desktop(i + 1, move: false))
        ))
      precondition(
        list.contains(
          Hotkey(
            code: code, flags: controlKey | shiftKey, name: "⌃⇧\(i+1)",
            command: .desktop(i + 1, move: true))))
    }
    for d in Direction.allCases {
      let i = d.rawValue
      let code = [4, 38, 40, 37][i]
      let arrow = [123, 125, 126, 124][i]
      precondition(
        list.contains {
          $0.chord?.flags == optionKey && $0.chord?.code == code && $0.command == .layout(.focus(d))
        })
      precondition(
        list.contains {
          $0.chord?.flags == optionKey && $0.chord?.code == arrow
            && $0.command == .layout(.focus(d))
        })
      precondition(
        list.contains {
          $0.chord?.flags == optionKey | shiftKey && $0.chord?.code == code
            && $0.command == .layout(.swap(d))
        })
      precondition(
        !list.contains { $0.chord?.flags == optionKey | shiftKey && $0.chord?.code == arrow })
    }
    precondition(
      list.contains {
        $0.chord?.code == 49 && $0.chord?.flags == optionKey | shiftKey
          && $0.command == .layout(.toggle)
      })
    var disabled = Set(["move.5", "focus.down"])
    precondition(keyboard.register(disabled: disabled) { _, _, _ in preconditionFailure() }.isEmpty)
    precondition(keyboard.moveCount == 8 && keyboard.count == 31)
    fired = []
    keyboard.press(4)
    precondition(fired.isEmpty)
    disabled.remove("move.5")
    precondition(
      keyboard.register(disabled: disabled) { _, _, index in
        precondition(index == 4)
        return 0
      }.isEmpty)
    precondition(keyboard.count == 32 && keyboard.moveCount == 9)
    keyboard.close()
    precondition(keyboard.count == 0)
    print("33 native key mappings, dispatch, single-conflict retry and release passed")
  }

  static func testDesktopShortcuts() throws {
    var registered = [Int: KeyChord]()
    let keyboard = Keyboard { registered[Int($0)] = nil }
    var moves = [Int]()
    keyboard.desktop = { n, move in
      precondition(move)
      moves.append(n)
    }
    func bind(_ code: Int32, _ flags: Int32, _ index: Int32) -> Int32 {
      let chord = KeyChord(code: Int(code), flags: Int(flags))
      precondition(!chord.usedByMissionControl && !registered.values.contains(chord))
      registered[Int(index)] = chord
      return 0
    }
    let fresh = Preferences()
    precondition(keyboard.register(bind: bind).isEmpty && keyboard.count == 24)
    for n in 1...9 {
      precondition(!registered.values.contains(KeyChord("cmd+\(n)")!))
      precondition(!registered.values.contains(KeyChord("shift+cmd+\(n)")!))
      let slot = registered.first { $0.value == KeyChord("ctrl+shift+\(n)") }!.key
      keyboard.press(slot)
    }
    precondition(moves == Array(1...9))
    let original = registered
    let old = try Configuration.decode(Data("{}".utf8)).preferences
    precondition(
      keyboard.register(disabled: old.disabledKeys, shortcuts: old.shortcuts, bind: bind).isEmpty)
    precondition(keyboard.count == 33)
    for n in 1...9 {
      precondition(registered.values.contains(KeyChord("cmd+\(n)")!))
      precondition(registered.values.contains(KeyChord("shift+cmd+\(n)")!))
      precondition(!registered.values.contains(KeyChord("ctrl+shift+\(n)")!))
    }
    precondition(
      keyboard.register(disabled: fresh.disabledKeys, shortcuts: fresh.shortcuts, bind: bind)
        .isEmpty)
    precondition(registered == original)
    keyboard.close()
    precondition(registered.isEmpty)
    print(
      "Mission Control owns switching, all nine Control-Shift moves dispatch and Classic keys release cleanly"
    )
  }

  static func testRebinding() {
    let list = Preferences().assignedKeys
    let h = list.firstIndex { $0.id == "stack.left" }!
    let l = list.firstIndex { $0.id == "stack.right" }!
    precondition(list[h].chord!.text == "ctrl+option+shift+h")
    precondition(list[l].chord!.text == "ctrl+option+shift+l")
    let event = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [.control, .option, .shift],
      timestamp: 0, windowNumber: 0, context: nil, characters: "H",
      charactersIgnoringModifiers: "H",
      isARepeat: false, keyCode: 4)!
    precondition(KeyChord(event: event) == list[h].chord)
    for (_, name) in KeyChord.keys {
      let chord = KeyChord("cmd+" + name)!
      precondition(KeyChord(chord.text) == chord)
    }
    precondition(KeyChord("f17")?.code == 64 && KeyChord("ctrl+5")!.usedByMissionControl)
    for invalid in ["shift+s", "h", "ctrl+ctrl+h", "opt+f", "unknown", "cmd+", ""] {
      precondition(KeyChord(invalid) == nil)
    }
    var registered: [Int: KeyChord] = [:]
    var released = [Int]()
    let keyboard = Keyboard { index in
      precondition(registered.removeValue(forKey: Int(index)) != nil)
      released.append(Int(index))
    }
    func bind(_ code: Int32, _ flags: Int32, _ index: Int32) -> Int32 {
      let chord = KeyChord(code: Int(code), flags: Int(flags))
      precondition(!registered.values.contains(chord) && registered[Int(index)] == nil)
      registered[Int(index)] = chord
      return 0
    }
    precondition(keyboard.register(bind: bind).isEmpty)
    var prefs = Preferences()
    precondition(prefs.conflict(for: list[h], with: list[l].chord!) == list[l])
    let remap = KeyChord("cmd+ctrl+u")!
    prefs.bind(list[h], to: remap)
    precondition(keyboard.register(shortcuts: prefs.shortcuts, bind: bind).isEmpty)
    precondition(
      released == [h] && registered[h] == remap && registered.count == prefs.enabledKeys.count)
    released = []
    prefs.bind(list[l], to: remap)
    prefs.bind(list[h], to: list[l].chord)
    precondition(keyboard.register(shortcuts: prefs.shortcuts, bind: bind).isEmpty)
    precondition(
      released.sorted() == [h, l] && registered[l] == remap && registered[h] == list[l].chord)
    var fired = [LayoutAction]()
    keyboard.handle = { fired.append($0) }
    keyboard.press(h)
    keyboard.press(l)
    precondition(fired == [.stack(left: true), .stack(left: false)])
    prefs.bind(list[h], to: list[h].chord)
    prefs.bind(list[l], to: list[l].chord)
    precondition(prefs.shortcuts.isEmpty && keyboard.register(bind: bind).isEmpty)
    precondition(registered[h] == list[h].chord && registered[l] == list[l].chord)
    keyboard.close()
    precondition(registered.isEmpty)
    print("Shortcut recording, selective rebinding, exchanging keys, dispatch and defaults passed")
  }

  static func testOptionalKeys() throws {
    var prefs = Preferences()
    prefs.disabledKeys = []
    let slots = Hotkey.all.enumerated().filter { $0.element.chord == nil }
    precondition(!slots.isEmpty && Hotkey.all.count < Int(wahooKeyCapacity))
    precondition(Set(Hotkey.all.map(\.id)).count == Hotkey.all.count)
    var fired = [Hotkey.Command]()
    var released = [Int32]()
    let keyboard = Keyboard { released.append($0) }
    keyboard.handle = { fired.append(.layout($0)) }
    keyboard.select = { fired.append(.select($0)) }
    keyboard.desktop = { fired.append(.desktop($0, move: $1)) }
    keyboard.openSettings = { fired.append(.settings) }
    func refresh() {
      let conflicts = keyboard.register(disabled: prefs.disabledKeys, shortcuts: prefs.shortcuts) {
        _, _, _ in 0
      }
      precondition(conflicts.isEmpty)
    }
    refresh()
    precondition(keyboard.count == 33)
    for (index, key) in slots {
      keyboard.press(index)
      precondition(fired.isEmpty)
      prefs.bind(key, to: KeyChord("ctrl+option+cmd+f17")!)
      refresh()
      keyboard.press(index)
      precondition(fired == [key.command] && keyboard.count == 34)
      fired.removeAll()
      prefs.disabledKeys = [key.id]
      let roundtrip = try Configuration.decode(Configuration(preferences: prefs).encoded())
      precondition(roundtrip.preferences == prefs)
      refresh()
      keyboard.press(index)
      precondition(fired.isEmpty && keyboard.count == 33 && released.last == Int32(index))
      prefs.disabledKeys = []
      prefs.bind(key, to: nil)
      refresh()
      precondition(keyboard.count == 33)
    }
    print("\(slots.count) optional action bindings, dispatch, disable, clear and round trip passed")
  }

  static func testPairedKeys() throws {
    let keys = Hotkey.all
    precondition(keys.count == 90 && keys.count < Int(wahooKeyCapacity))
    var prefs = Preferences()
    precondition(prefs.assignedKeys.count == 33)
    var active = [Int: KeyChord]()
    var attempts = [Int]()
    var unavailable: Int?
    var fired = [Hotkey.Command]()
    let keyboard = Keyboard { index in
      precondition(active.removeValue(forKey: Int(index)) != nil)
    }
    keyboard.desktop = { fired.append(.desktop($0, move: $1)) }
    keyboard.handle = { fired.append(.layout($0)) }
    keyboard.select = { fired.append(.select($0)) }
    keyboard.openSettings = { fired.append(.settings) }
    func refresh() -> [String] {
      attempts.removeAll()
      return keyboard.register(disabled: prefs.disabledKeys, shortcuts: prefs.shortcuts) {
        code, flags, index in
        let slot = Int(index)
        attempts.append(slot)
        if slot == unavailable { return -9878 }
        let chord = KeyChord(code: Int(code), flags: Int(flags))
        precondition(!active.values.contains(chord) && active[slot] == nil)
        active[slot] = chord
        return 0
      }
    }
    func press(_ combination: String) {
      let index = active.first { $0.value == KeyChord(combination) }!.key
      keyboard.press(index)
    }
    precondition(refresh().isEmpty)
    for (direction, letter, arrow) in [
      (Direction.left, "h", "left"), (.down, "j", "down"), (.up, "k", "up"), (.right, "l", "right"),
    ] {
      fired.removeAll()
      press("option+" + letter)
      press("option+" + arrow)
      precondition(fired == [.layout(.focus(direction)), .layout(.focus(direction))])
      let key = Hotkey.actions.first { $0.command == .layout(.swap(direction)) }!
      precondition(prefs.binding(for: key.secondary) == nil)
      prefs.bind(key.secondary, to: KeyChord("option+shift+" + arrow))
      precondition(refresh().isEmpty && attempts.count == 1)
      fired.removeAll()
      press("option+shift+" + letter)
      press("option+shift+" + arrow)
      precondition(fired == [.layout(.swap(direction)), .layout(.swap(direction))])
    }
    let secondary = keys.firstIndex { $0.id == "second.swap.left" }!
    let primary = keys.firstIndex { $0.id == "swap.left" }!
    prefs.disabledKeys.insert(keys[secondary].id)
    precondition(refresh().isEmpty && attempts.isEmpty && active[secondary] == nil)
    fired.removeAll()
    keyboard.press(secondary)
    keyboard.press(primary)
    precondition(fired == [keys[primary].command])
    prefs.disabledKeys = []
    unavailable = secondary
    precondition(refresh() == ["⌥⇧←"] && active[primary] != nil)
    unavailable = nil
    precondition(refresh().isEmpty && attempts == [secondary])
    let a = active[primary]!
    let b = active[secondary]!
    prefs.bind(keys[primary], to: b)
    prefs.bind(keys[secondary], to: a)
    precondition(refresh().isEmpty && attempts.sorted() == [primary, secondary].sorted())
    precondition(active[primary] == b && active[secondary] == a)

    // The registry is injected. No real global combinations are reserved.
    var codes = KeyChord.keys.keys.sorted().makeIterator()
    for key in keys where prefs.binding(for: key) == nil {
      prefs.bind(
        key, to: KeyChord(code: codes.next()!, flags: cmdKey | controlKey | optionKey | shiftKey))
    }
    let copy = try Configuration.decode(Configuration(preferences: prefs).encoded())
    precondition(copy.preferences == prefs)
    precondition(refresh().isEmpty && keyboard.count == 90 && keyboard.moveCount == 18)
    precondition(refresh().isEmpty && attempts.isEmpty)
    fired.removeAll()
    for index in keys.indices { keyboard.press(index) }
    precondition(fired == keys.map(\.command))
    for action in Hotkey.actions {
      precondition(fired.filter { $0 == action.command }.count == 2)
    }
    keyboard.close()
    precondition(active.isEmpty)
    print(
      "45 paired shortcuts, all 90 slots, layer arrows, isolated conflicts and key exchange passed")
  }

  static func testWebHandlers() {
    precondition(!handlesWebLinks([]))
    precondition(!handlesWebLinks([["CFBundleURLSchemes": ["example", "https"]]]))
    precondition(!handlesWebLinks([["CFBundleURLSchemes": "http"]]))
    precondition(handlesWebLinks([["CFBundleURLSchemes": ["HTTP", "https"]]]))
    precondition(
      handlesWebLinks([["CFBundleURLSchemes": ["http"]], ["CFBundleURLSchemes": ["HTTPS"]]]))
    print("Browser detection from declared HTTP and HTTPS handlers passed")
  }

  static func testWindowCoverage() {
    let first = BoardKey(display: "main", space: 8)
    let second = BoardKey(display: "main", space: 12)
    func row(_ id: ID, _ visible: Bool, _ pid: Int32 = 17, _ board: BoardKey? = nil) -> WindowRow {
      WindowRow(
        ref: WindowRef(id: id, pid: pid), app: "Editor", bundle: "org.example.editor",
        board: board ?? first, frame: .zero, visible: visible)
    }
    var coverage = WindowCoverage()
    let visible = row(1, true)
    let hidden = row(2, false)
    func check(
      _ rows: [WindowRow], _ active: Set<BoardKey>, _ expected: Set<BoardKey>,
      _ inspected: Set<ID> = [1]
    ) {
      precondition(
        coverage.incomplete(rows: rows, active: active, inspected: inspected) == expected)
    }
    check([hidden], [second], [first])
    precondition(coverage.missingVisible.isEmpty)
    check([visible, hidden], [first], [first], [])
    precondition(coverage.missingVisible == [visible.ref])
    check([visible, hidden], [first], [])
    precondition(coverage.missingVisible.isEmpty)
    check([row(1, false), hidden], [second], [])
    check([hidden], [second], [])
    check([row(2, true)], [first], [first])
    check([hidden], [second], [first])
    check([visible, hidden], [first], [])
    check([row(2, false, 19)], [second], [first])
    check([visible, hidden], [first], [])
    check([row(2, false, 17, second)], [first], [second])
    check([visible, hidden], [first], [])
    check([], [first], [])
    check([hidden], [second], [first])
    // A different app has closed its last window, leaving only a surface.
    check([visible, row(2, false, 18)], [first], [])
    precondition(coverage.missingVisible.isEmpty && coverage.missingApps.isEmpty)
    check([row(2, false, 18)], [second], [first])
    check([row(2, true, 18)], [first], [first])
    check([row(2, true, 18)], [first], [], [2])
    check([hidden], [first], [], [])
    var rules = Rules()
    let editor = WindowName(app: hidden.app, bundle: hidden.bundle, title: "Project")
    rules.set(.float, for: editor, byTitle: false)
    func blocked(_ row: WindowRow, active: Set<BoardKey>) -> Bool {
      coverage.incomplete(rows: [row], active: active, inspected: [], rules: rules).contains(first)
    }
    precondition(!blocked(hidden, active: [second]) && blocked(visible, active: [first]))
    rules.set(.tile, for: editor, byTitle: true)
    precondition(blocked(hidden, active: [second]))
    print("Hidden panels, inactive tiles, missing owners, ID reuse and Space changes passed")
  }

  static func testWindowDiscovery() {
    var discovery = WindowDiscovery()
    let first = WindowRef(id: 10, pid: 100)
    let replacement = WindowRef(id: 10, pid: 101)
    precondition(discovery.retry(found: [], missing: [], now: 0) == nil)
    discovery.launched(first.pid, now: 0)
    let early = discovery.retry(found: [], missing: [], now: 0)!
    precondition(early.delay == 0.06 && !early.inspect)
    precondition(discovery.retry(found: [first.pid], missing: [], now: 0.03) == nil)

    // A visible replacement may be the only window on the desktop. It
    // needs a forced AX inspection even when no other tile is waiting.
    let wait = discovery.retry(found: [], missing: [first], now: 1)!
    precondition(wait.inspect && abs(wait.delay - 0.06) < 0.0001)
    let duplicate = discovery.retry(found: [], missing: [first], now: 1.04)!
    precondition(duplicate.inspect && abs(duplicate.delay - 0.02) < 0.0001)
    precondition(discovery.retry(found: [], missing: [first], now: 2.5) == nil)
    precondition(discovery.retry(found: [], missing: [first], now: 8) == nil)
    let newOwner = discovery.retry(found: [], missing: [replacement], now: 8)!
    precondition(newOwner.inspect && abs(newOwner.delay - 0.06) < 0.0001)
    precondition(discovery.retry(found: [replacement.pid], missing: [], now: 8.11) == nil)
    discovery.launched(first.pid, now: 9)
    precondition(discovery.retry(found: [], missing: [], now: 11) == nil)
    discovery.launched(first.pid, now: 12)
    discovery.launched(first.pid, now: 12.03)
    let unchanged = discovery.retry(found: [], missing: [], now: 12.04)!
    precondition(!unchanged.inspect && abs(unchanged.delay - 0.02) < 0.0001)
    // A visible window replaces the launch check with its own AX budget.
    let visible = discovery.retry(found: [], missing: [first], now: 12.05)!
    precondition(visible.inspect && abs(visible.delay - 0.06) < 0.0001)
    precondition(discovery.retry(found: [], missing: [], now: 12.07) == nil)
    // A permanently unresponsive owner must not keep a second launch polling AX.
    _ = discovery.retry(found: [], missing: [first], now: 13)
    discovery.launched(replacement.pid, now: 15)
    let independent = discovery.retry(found: [], missing: [first], now: 15)!
    precondition(!independent.inspect)
    precondition(discovery.retry(found: [replacement.pid], missing: [first], now: 15.1) == nil)
    print("Launch checks, visible replacement, retry budget, owner reuse and early stop passed")
  }

  static func testDeferredLayouts() {
    let key = BoardKey(display: "main", space: 8)
    let second = BoardKey(display: "external", space: 11)
    let area = CGRect(x: 8, y: 47, width: 2040, height: 1274)
    let right = CGRect(x: 1032, y: 47, width: 1016, height: 1274)
    let name = WindowName(app: "Rex", bundle: "org.example.terminal", title: "")
    let tile = TileWindow(
      id: 1, pid: 17, name: name, board: key, frame: right, resizable: true, visible: true)
    let sibling = WindowRow(
      ref: tile.ref, app: name.app, bundle: name.bundle, board: key, frame: right, visible: true)
    func panel(_ visible: Bool) -> WindowRow {
      WindowRow(
        ref: WindowRef(id: 2, pid: 17), app: name.app, bundle: name.bundle, board: key,
        frame: CGRect(x: 80, y: 80, width: 520, height: 500), visible: visible)
    }
    var scene = TileSnapshot(
      areas: [key: area], windows: [tile], owners: [1: 17, 2: 17],
      focused: 1, numbers: [key.space: 3, second.space: 6], active: [key])
    var delayed = DeferredLayouts()
    var coverage = WindowCoverage()
    for layout in TileLayout.tilingLayouts {
      var engine = TileEngine(layout: layout)
      scene.incomplete = coverage.incomplete(
        rows: [sibling, panel(false)], active: [key], inspected: [1])
      delayed.inspect(scene, engine: engine, coverage: coverage, now: 0)
      precondition(engine.arrange(scene) == [tile.id: area])
      precondition(delayed.desktops.isEmpty && !delayed.shouldVerify(now: 10))

      // An unreadable, visible window might be a real tile. Wait instead of
      // filling the screen over it. A brief interruption never shows a warning.
      scene.incomplete = coverage.incomplete(
        rows: [sibling, panel(true)], active: [key], inspected: [1])
      precondition(engine.arrange(scene).isEmpty)
      delayed.inspect(scene, engine: engine, coverage: coverage, now: 1)
      precondition(delayed.desktops.isEmpty && !delayed.shouldVerify(now: 2.9))
      scene.active = [second]
      delayed.inspect(scene, engine: engine, coverage: coverage, now: 2)
      precondition(!delayed.shouldVerify(now: 3) && delayed.desktops.isEmpty)
      scene.active = [key]
      delayed.inspect(scene, engine: engine, coverage: coverage, now: 3)
      precondition(delayed.desktops.isEmpty && delayed.shouldVerify(now: 5))
      delayed.inspect(scene, engine: engine, coverage: coverage, now: 5)
      precondition(delayed.desktops.map(\.number) == [3] && !delayed.shouldVerify(now: 6))
      precondition(delayed.desktops.first?.label == "Desktop 3 · Rex")
      scene.incomplete = coverage.incomplete(
        rows: [sibling, panel(false)], active: [key], inspected: [1])
      delayed.inspect(scene, engine: engine, coverage: coverage, now: 6)
      precondition(coverage.missingApps.isEmpty)
      precondition(delayed.desktops.isEmpty && engine.arrange(scene)[tile.id] == area)
    }
    var engine = TileEngine()
    let other = TileWindow(
      id: 3, pid: 18, name: name, board: second, frame: right, resizable: true, visible: true)
    scene.active = [key, second]
    scene.incomplete = scene.active
    scene.windows.append(other)
    delayed.inspect(scene, engine: engine, coverage: coverage, now: 10)
    delayed.inspect(scene, engine: engine, coverage: coverage, now: 12)
    precondition(delayed.desktops.map(\.number) == [3, 6])
    precondition(delayed.desktops.map(\.label) == ["Desktop 3", "Desktop 6"])
    let shared = BoardKey(display: second.display, space: key.space)
    let unknown = WindowRow(
      ref: WindowRef(id: 4, pid: 19), app: "Editor", bundle: "com.example.editor",
      board: shared, frame: right, visible: true)
    var mirrored = scene
    mirrored.active = [key, shared]
    mirrored.windows[1].board = shared
    mirrored.incomplete = coverage.incomplete(
      rows: [panel(true), sibling, unknown],
      active: mirrored.active, inspected: [1])
    var merged = DeferredLayouts()
    merged.inspect(mirrored, engine: engine, coverage: coverage, now: 0)
    let preview = DeferredLayouts.details(
      for: mirrored.incomplete.intersection(mirrored.active), in: mirrored, coverage: coverage)
    precondition(merged.desktops.isEmpty && preview.map(\.label) == ["Desktop 3 · Editor, Rex"])
    merged.inspect(mirrored, engine: engine, coverage: coverage, now: 2)
    precondition(merged.desktops.map(\.label) == ["Desktop 3 · Editor, Rex"])
    engine.toggle(tile)
    delayed.inspect(scene, engine: engine, coverage: coverage, now: 13)
    precondition(delayed.desktops.map(\.number) == [6])
    scene.windows[1].visible = false
    delayed.inspect(scene, engine: engine, coverage: coverage, now: 14)
    precondition(delayed.desktops.isEmpty)
    print(
      "Half-screen recovery, active desktop warnings, transient gaps and float exclusions passed")
  }

  static func testTitleBar() {
    let win = CGRect(x: -900, y: -340, width: 800, height: 520)
    let lights = [10, 30, 50].map {
      CGRect(x: win.minX + CGFloat($0), y: win.minY + 9, width: 14, height: 14)
    }
    let points = TitleBar.candidates(window: win, buttons: lights, title: nil)
    precondition(points.first == CGPoint(x: win.minX + 71, y: win.minY + 16))
    precondition(points.count > 1 && points.allSatisfy(win.contains))
    let missingZoom = TitleBar.candidates(window: win, buttons: Array(lights.prefix(2)), title: nil)
    precondition(missingZoom.first == CGPoint(x: win.minX + 51, y: win.minY + 16))
    let mirrored = lights.map { $0.offsetBy(dx: 722, dy: 12) }
    let rtl = TitleBar.candidates(window: win, buttons: mirrored, title: nil)
    precondition(!rtl.isEmpty && rtl.allSatisfy { $0.x + TitleBar.dragDistance < mirrored[0].minX })
    let title = CGRect(x: win.midX - 70, y: win.minY + 14, width: 140, height: 22)
    let around = TitleBar.candidates(window: win, buttons: [], title: title)
    precondition(around.count == 2 && around.allSatisfy { !title.contains($0) })
    let blocked = TitleBar.candidates(
      window: win, buttons: lights,
      title: CGRect(x: win.minX + 65, y: win.minY + 2, width: 500, height: 30))
    precondition(blocked.allSatisfy { $0.x > win.minX + 565 })
    precondition(TitleBar.candidates(window: win, buttons: [], title: nil).isEmpty)
    precondition(
      TitleBar.candidates(
        window: win, buttons: [.zero, win], title: title.offsetBy(dx: 0, dy: 130)
      ).isEmpty)
    print("Standard, missing zoom, mirrored, caption-only and blocked title-bar anchors passed")
  }

  static func testMenu() {
    let toggle = NSMenuItem()
    let name = WindowName(app: "Editor", bundle: "test.editor", title: "Notes * Draft")
    let other = WindowName(app: "Editor", bundle: name.bundle, title: "Notes 1 Draft")
    var rules = Rules()
    rules.set(.tile, for: name, byTitle: false)
    for current in [Placement.tile, .float] {
      Controls.configureToggle(toggle, name: name, options: .init(placement: current))
      let rule = toggle.representedObject as! PlacementRule
      let expected: Placement = current == .tile ? .float : .tile
      precondition(toggle.isEnabled && toggle.title == "Always \(expected.rawValue) this title")
      precondition(toggle.toolTip == nil)
      precondition(rule.title == name.title && rule.titlePattern == nil)
      rules.update(rule)
      precondition(rules.entries.count == 2 && rules.placement(for: name) == expected)
      precondition(rules.placement(for: other) == .tile)
      precondition(!rule.matches(WindowName(app: "Other", bundle: "other", title: name.title)))
    }
    Controls.configureToggle(
      toggle, name: WindowName(app: name.app, bundle: name.bundle, title: ""),
      options: .init(placement: .tile))
    precondition(toggle.representedObject == nil && toggle.title == "Float this window temporarily")
    Controls.configureToggle(
      toggle, name: name, options: .init(placement: .float, canToggle: false))
    precondition(!toggle.isEnabled && toggle.representedObject == nil)
    let controls = Controls()
    controls.state.rules = rules
    let menu = NSMenu()
    precondition(Installation.development.quitTitle == "Quit Wahoo Dev")
    precondition(Installation.direct.quitTitle == "Quit Wahoo")
    precondition(Installation.homebrew.quitTitle == "Quit Wahoo")
    var timings = [Double]()
    for _ in 0..<12 {
      let start = ProcessInfo.processInfo.systemUptime
      controls.menuNeedsUpdate(menu)
      timings.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
      let heading = menu.item(withTitle: "Layout")!
      let choices = heading.submenu!.items
      precondition(!heading.isEnabled && menu.item(withTitle: "Pinwheel") == nil)
      precondition(
        choices.compactMap { $0.representedObject as? TileLayout } == TileLayout.allCases)
      precondition(choices.first?.title == "Default (Pinwheel)")
      precondition(choices.allSatisfy { !$0.isEnabled && $0.state == .off })
      precondition(menu.item(withTitle: "Settings…")?.keyEquivalent == "")
      precondition(menu.item(withTitle: Installation.current.quitTitle)?.keyEquivalent == "")
      precondition(menu.items[1].title == "Move to")
      precondition(!menu.items[0].isSeparatorItem)
      precondition(menu.items[2].submenu == nil && menu.items[2].action != nil)
      precondition(menu.items[4].isSeparatorItem)
      precondition(menu.item(withTitle: "Pause Wahoo") == nil)
      precondition(menu.item(withTitle: "Resume Wahoo") == nil)
      controls.menuDidClose(menu)
    }
    controls.state.preferences.desktopLayouts = [2: .float, 4: .scroll]
    controls.menuNeedsUpdate(menu)
    let heading = menu.item(withTitle: "Layout")!
    let choices = heading.submenu!.items
    controls.configureLayouts(heading, desktop: 3)
    controls.menuDidClose(menu)
    precondition(choices.filter { $0.state == .on } == [choices[0]])
    for choice in Array(choices.dropFirst()) + [choices[0]] {
      precondition(choice.tag == 3 && choice.isEnabled)
      _ = controls.perform(choice.action!, with: choice)
      controls.configureLayouts(heading, desktop: 3)
      precondition(choices.filter { $0.state == .on } == [choice])
      precondition(controls.state.preferences.layout == .pinwheel)
      var expected: [Int: TileLayout] = [2: .float, 4: .scroll]
      expected[3] = choice.representedObject as? TileLayout
      precondition(controls.state.preferences.desktopLayouts == expected)
      precondition(
        heading.isEnabled
          && heading.title == "Layout · " + (expected[3] ?? .pinwheel).rawValue)
    }
    controls.state.preferences.desktopLayouts = [:]
    let first = timings.first!
    let median = timings.sorted()[timings.count / 2]
    controls.state.preferences.pinwheelDirection = .mirrored
    controls.menuNeedsUpdate(menu)
    let layouts = menu.item(withTitle: "Layout")!.submenu!
    precondition(layouts.item(withTitle: "Pinwheel")?.toolTip?.contains("mirrored") == true)
    controls.menuDidClose(menu)
    controls.state.preferences.pinwheelDirection = .clockwise
    print(String(format: "Local menu construction · first %.2f ms · median %.2f ms", first, median))
    precondition(median < 15)
    let frozen = menu.items.map(\.title)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
    precondition(frozen == menu.items.map(\.title))
    controls.menuNeedsUpdate(menu)
    let initialCount = menu.items.count
    let end = Date(timeIntervalSinceNow: 4)
    while controls.loadingMenu && Date() < end {
      _ = RunLoop.main.run(mode: .eventTracking, before: Date(timeIntervalSinceNow: 0.02))
    }
    precondition(!controls.loadingMenu && menu.items.count == initialCount)
    if let move = menu.items.first(where: { $0.title == "Move to" }), move.isEnabled {
      precondition(move.submenu?.items.filter { $0.state == .on && !$0.isEnabled }.count == 1)
    }
    precondition(menu.items[1].title == "Move to")
    controls.menuDidClose(menu)
    controls.state.paused = true
    controls.state.waitingDesktops = [.init(number: 3, apps: ["Editor"])]
    controls.menuNeedsUpdate(menu)
    precondition(menu.items[0].title == "Resume Wahoo" && menu.items[1].isSeparatorItem)
    precondition(menu.items[0].isEnabled && menu.items[0].action != nil)
    controls.menuDidClose(menu)
    controls.state.paused = false
    controls.menuNeedsUpdate(menu)
    precondition(
      menu.items[0].title == "Waiting for window details…" && menu.items[1].isSeparatorItem)
    precondition(
      menu.items[0].isEnabled && menu.items[0].action != nil && menu.items[0].target === controls)
    controls.menuDidClose(menu)
    controls.state.configError = "Bad config"
    controls.menuNeedsUpdate(menu)
    precondition(menu.items[0].title.contains("config.json") && menu.items[1].isSeparatorItem)
    precondition(menu.items[0].isEnabled && menu.items[0].action != nil)
    controls.menuDidClose(menu)
    controls.state.needsAccess = true
    controls.menuNeedsUpdate(menu)
    let access = menu.items.filter { $0.title.contains("Accessibility") }
    precondition(access.count == 1 && access[0].isEnabled && access[0].action != nil)
    precondition(menu.item(withTitle: "Pause Wahoo") == nil)
    controls.menuDidClose(menu)
    print("Actionable menu errors, permission priority and duplicate warning checks passed")
    print("In-place menu updates, closed-menu cancellation and menu-tracking run loop passed")
  }
}
