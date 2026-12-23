import Cocoa

// Only move this disposable helper's own window. Never switch the active Space.
@main
enum LiveSpaces {
  static func main() {
    guard desktopSessionAvailable() else {
      print("The live Space checks need an unlocked desktop.")
      exit(2)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    guard let groups = displays() as? [[String: Any]], let group = groups.first,
      let current = group["Current Space"] as? [String: Any],
      current["type"] as? Int == 0, let source = current["id64"] as? UInt64,
      let spaces = group["Spaces"] as? [[String: Any]],
      let indexed = Desktop.indexed(groups)
    else {
      print("Live test needs two ordinary desktops on the main display")
      exit(2)
    }
    let ordinary = spaces.filter { $0["type"] as? Int == 0 }.compactMap { $0["id64"] as? UInt64 }
    let candidates = indexed.filter { $0.display == 0 && $0.ordinary && !$0.active }
    guard let destination = candidates.first(where: { $0.number == 3 }) ?? candidates.first,
      let number = destination.number
    else {
      print("Live test needs a second desktop on the main display")
      exit(2)
    }
    let target = destination.id
    precondition(ordinary.indices.contains(number - 1) && ordinary[number - 1] == target)
    func fixture() -> NSWindow {
      let w = NSWindow(
        contentRect: NSRect(x: 100, y: 120, width: 250, height: 80),
        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
      w.title = "Wahoo test window"
      w.isReleasedWhenClosed = false
      w.orderFrontRegardless()
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
      return w
    }
    func location(_ w: NSWindow) -> [UInt64]? {
      spacesForWindow(UInt32(w.windowNumber))?.map(\.uint64Value)
    }
    let original = fixture()
    defer { original.close() }
    func require(_ ok: Bool, _ detail: String) {
      if !ok {
        print("Live move test failed. " + detail)
        exit(1)
      }
    }
    require(
      location(original) == [source],
      "Expected source \(source), got \(String(describing:location(original)))")
    let result = relocateSingleWindow(
      target, assign: { assignProcessSpace(getpid(), $0) },
      arrived: { location(original) == [target] })
    require(result == nil, result ?? "Move failed")
    let second = fixture()
    defer { second.close() }
    require(
      location(second) == [source],
      "Second window on \(String(describing:location(second))) instead of \(source)")
    require(location(original) == [target], "First window left destination")
    print(
      "Live window moved to Desktop \(number) (Space ID \(target)). New window opened on original Space ID \(source)."
    )
  }
}
