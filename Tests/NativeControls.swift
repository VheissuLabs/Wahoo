import Cocoa

func trace(_ message: String) { print(message) }

@main enum NativeControls {
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    testHotkeys()
    testMenu()
  }

  static func testHotkeys() {
    let keyboard = Keyboard()
    let list = Hotkey.all
    precondition(list.count == 31)
    precondition(Set(list.map { "\($0.code):\($0.flags)" }).count == list.count)
    var calls = [Int32]()
    let missing = keyboard.register { code, flags, index in
      let b = list[Int(index)]
      precondition(b.code == Int(code) && b.flags == Int(flags))
      calls.append(index)
      return index == 4 ? -9878 : 0
    }
    precondition(missing == ["⌘⇧5"] && keyboard.count == 30 && keyboard.moveCount == 8)
    calls = []
    let retry = keyboard.register { _, _, index in
      calls.append(index)
      return 0
    }
    precondition(retry.isEmpty && calls == [4])
    precondition(keyboard.count == 31 && keyboard.moveCount == 9)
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
            code: code, flags: cmdKey | shiftKey, name: "⌘⇧\(i+1)",
            command: .desktop(i + 1, move: true))))
    }
    for d in Direction.allCases {
      let i = d.rawValue
      let code = [4, 38, 40, 37][i]
      let arrow = [123, 125, 126, 124][i]
      precondition(
        list.contains {
          $0.flags == optionKey && $0.code == code && $0.command == .layout(.focus(d))
        })
      precondition(
        list.contains {
          $0.flags == optionKey && $0.code == arrow && $0.command == .layout(.focus(d))
        })
      precondition(
        list.contains {
          $0.flags == optionKey | shiftKey && $0.code == code && $0.command == .layout(.swap(d))
        })
      precondition(!list.contains { $0.flags == optionKey | shiftKey && $0.code == arrow })
    }
    precondition(
      list.contains {
        $0.code == 49 && $0.flags == optionKey | shiftKey && $0.command == .layout(.toggle)
      })
    var disabled = Set(["⌘⇧5", "⌥J"])
    precondition(keyboard.register(disabled: disabled) { _, _, _ in preconditionFailure() }.isEmpty)
    precondition(keyboard.moveCount == 8 && keyboard.count == 29)
    fired = []
    keyboard.press(4)
    precondition(fired.isEmpty)
    disabled.remove("⌘⇧5")
    precondition(
      keyboard.register(disabled: disabled) { _, _, index in
        precondition(index == 4)
        return 0
      }.isEmpty)
    precondition(keyboard.count == 30 && keyboard.moveCount == 9)
    keyboard.close()
    precondition(keyboard.count == 0)
    print("31 native key mappings, dispatch, single-conflict retry and release passed")
  }

  static func testMenu() {
    let controls = Controls()
    let menu = NSMenu()
    var timings = [Double]()
    for _ in 0..<12 {
      let start = ProcessInfo.processInfo.systemUptime
      controls.menuNeedsUpdate(menu)
      timings.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
      precondition(
        menu.items.compactMap { $0.representedObject as? TileLayout } == TileLayout.allCases)
      let selected = menu.items.filter { $0.representedObject is TileLayout && $0.state == .on }
      precondition(
        selected.count == 1 && selected[0].title == controls.state.preferences.layout.rawValue)
      precondition(menu.item(withTitle: "Settings…")?.keyEquivalent == ",")
      controls.menuDidClose(menu)
    }
    let first = timings.first!
    let median = timings.sorted()[timings.count / 2]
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
    if let move = menu.items.first(where: { $0.title == "Move focused window to" }), move.isEnabled
    {
      precondition(move.submenu?.items.filter { $0.state == .on && !$0.isEnabled }.count == 1)
    }
    print("In-place menu updates, closed-menu cancellation and menu-tracking run loop passed")
  }
}
