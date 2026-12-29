import Cocoa

// Black-box check for a fresh Wahoo install. The helper owns all the windows
// it observes and needs no Accessibility grant or developer tools in the guest.
@main enum GuestSmoke {
  static func tiled(_ frames: [CGRect], in area: CGRect) -> Bool {
    var covered: CGFloat = 0
    for (i, frame) in frames.enumerated() {
      guard area.insetBy(dx: -2, dy: -2).contains(frame),
        !frames.prefix(i).contains(where: { $0.intersects(frame) })
      else { return false }
      covered += frame.width * frame.height
    }
    return covered > area.width * area.height * 0.80
  }

  @MainActor static func main() {
    if CommandLine.arguments.contains("--self-test") {
      let area = CGRect(x: 0, y: 0, width: 1440, height: 900)
      let left = CGRect(x: 8, y: 8, width: 708, height: 884)
      let right = left.offsetBy(dx: 716, dy: 0)
      let lower = CGRect(x: 724, y: 8, width: 708, height: 438)
      precondition(tiled([left, right], in: area))
      precondition(tiled([left, lower, lower.offsetBy(dx: 0, dy: 446)], in: area))
      precondition(!tiled([left, left], in: area))
      precondition(!tiled([left, lower], in: area))
      precondition(!tiled([left, right.offsetBy(dx: 50, dy: 0)], in: area))
      print("Guest geometry checks passed")
      return
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.finishLaunching()
    let result = run()
    let message =
      "macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(result ?? "PASS 2 → 3 → 2")"
    print(message)
    if !CommandLine.arguments.contains("--quiet") {
      let alert = NSAlert()
      alert.messageText = result == nil ? "Wahoo guest test passed" : "Wahoo guest test failed"
      alert.informativeText = message
      alert.runModal()
    }
    exit(result == nil ? 0 : 1)
  }

  @MainActor static func run() -> String? {
    guard NSScreen.screens.count == 1, let area = NSScreen.screens.first?.visibleFrame
    else { return "Use a single virtual display." }
    var windows = [NSWindow]()
    defer { for window in windows { window.close() } }
    for count in [2, 3, 2] {
      while windows.count < count {
        let window = NSWindow(
          contentRect: CGRect(
            x: area.midX - 140, y: area.midY - 80,
            width: 280, height: 160), styleMask: [.titled, .closable, .resizable, .miniaturizable],
          backing: .buffered, defer: false)
        window.title = "Wahoo guest test \(windows.count + 1)"
        window.isReleasedWhenClosed = false
        windows.append(window)
        window.makeKeyAndOrderFront(nil)
      }
      if windows.count > count { windows.removeLast().close() }
      let end = Date(timeIntervalSinceNow: 12)
      var stable = 0
      var prior = [CGRect]()
      repeat {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        let frames = windows.map(\.frame)
        stable = frames == prior && tiled(frames, in: area) ? stable + 1 : 0
        prior = frames
      } while stable < 5 && Date() < end
      guard stable >= 5 else {
        return
          "No stable split with \(count) windows. Check Wahoo’s support summary on an otherwise empty desktop."
      }
    }
    return nil
  }
}
