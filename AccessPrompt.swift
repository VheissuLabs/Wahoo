import Cocoa

enum AccessPrompt {
  // The OS owns the switch. This explanation stays visible even when macOS
  // has already shown its one-time consent dialog for the current build.
  static func show() -> Bool {
    if AXIsProcessTrusted() { return true }
    let alert = NSAlert()
    alert.messageText = "Allow Wahoo to manage your windows"
    alert.informativeText =
      "Turn on Wahoo under Privacy & Security → Accessibility so it can move, resize and focus your windows and switch desktops. Wahoo will pick up the change automatically.\n\nIf it’s missing, use the + button and choose \(Bundle.main.bundleURL.path)."
    alert.addButton(withTitle: "Open Accessibility Settings")
    alert.addButton(withTitle: "Not Now")
    NSApp.activate()
    alert.window.level = .floating
    guard alert.runModal() == .alertFirstButtonReturn else { return false }
    openSettings()
    return true
  }

  // Callers that already explain the permission can go straight to macOS.
  static func openSettings() {
    if !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary),
      let settings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(settings)
    }
  }

  static func waitForApproval(_ ready: @escaping () -> Void) -> Timer {
    Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { timer in
      if AXIsProcessTrusted() {
        timer.invalidate()
        ready()
      }
    }
  }
}
