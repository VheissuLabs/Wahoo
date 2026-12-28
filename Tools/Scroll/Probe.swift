import Cocoa

// Exercise the same cross-process placement used by Wahoo, only on a new
// LiveTiler fixture. Keep the window behind the user's own windows.
@main enum Probe {
  static func main() throws {
    guard AXIsProcessTrusted(), let screen = NSScreen.screens.first else {
      print("The probe requires Accessibility access and an active display.")
      exit(1)
    }
    let child = Process()
    child.executableURL = URL(fileURLWithPath: ".cache/LiveTiler.app/Contents/MacOS/LiveTiler")
    let pipe = Pipe()
    child.standardOutput = pipe
    child.arguments = ["--fixture"]
    try child.run()
    defer {
      if child.isRunning { child.terminate() }
      child.waitUntilExit()
    }
    let output = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
    guard let id = UInt32(output.trimmingCharacters(in: .whitespacesAndNewlines)) else { exit(1) }
    let pid = child.processIdentifier
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.5)
    guard let element = (read(app, "AXWindows") as? [AXUIElement])?.first else {
      print("Fixture did not expose an Accessibility window.")
      return
    }
    let window = Window(element: element, pid: pid)
    let screens = NSScreen.screens.map(\.frame)
    let left = screens.map(\.minX).min()!
    let right = screens.map(\.maxX).max()!
    let width = floor(screen.visibleFrame.width * 0.45)
    let home = screen.visibleFrame.midX - width / 2
    print("Displays", screens)
    var failed = false
    for x in [home, left - width / 2, left - width - 16, right - width / 2, right + 16, home] {
      let target = CGRect(x: x, y: 100, width: width, height: 420)
      window.place(target)
      Thread.sleep(forTimeInterval: 0.22)
      guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [NSDictionary],
        let row = rows.first, row[kCGWindowOwnerPID] as? pid_t == pid,
        let bounds = row[kCGWindowBounds] as? NSDictionary,
        let actual = CGRect(dictionaryRepresentation: bounds)
      else {
        print("Missing WindowServer row")
        failed = true
        continue
      }
      print(
        "Requested", target, "observed", actual, "onscreen",
        row[kCGWindowIsOnscreen] as? Bool == true)
      if actual != target { failed = true }
    }
    if failed { print("Some frame requests were constrained.") }
  }
}
