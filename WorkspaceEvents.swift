import Cocoa

// A locked or background login can temporarily lose its visible desktops.
// Keep the last known layout until WindowServer is available to this user.
func desktopSessionAvailable(
  _ session: [String: Any]? = CGSessionCopyCurrentDictionary() as? [String: Any]
) -> Bool {
  guard let session else { return false }
  return session["CGSSessionScreenIsLocked"] as? Bool != true
    && session[kCGSessionOnConsoleKey as String] as? Bool != false
}

// AX registration can wait on another process. Only the resulting short
// change notifications are delivered on AppKit's main run loop.
final class WindowEvents {
  static let changed = Notification.Name("com.vheissulabs.wahoo.windowChanged")
  static let geometryChanged = Notification.Name("com.vheissulabs.wahoo.geometryChanged")
  private let registration = DispatchQueue(label: "com.vheissulabs.wahoo.observers", qos: .utility)
  private var observers = [Int32: AXObserver]()

  func update(_ pids: Set<Int32>) {
    registration.async {
      for pid in Set(self.observers.keys).subtracting(pids) {
        if let observer = self.observers.removeValue(forKey: pid) {
          CFRunLoopRemoveSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
      }
      for pid in pids where self.observers[pid] == nil {
        var new: AXObserver?
        let error = AXObserverCreate(
          pid,
          { _, _, event, _ in
            // Moving or resizing can be a consequence of a layout pass.
            // Refresh the outline without feeding the change back into tiling.
            let geometry =
              event as String == kAXMovedNotification || event as String == kAXResizedNotification
            NotificationCenter.default.post(
              name: geometry ? WindowEvents.geometryChanged : WindowEvents.changed, object: nil)
          }, &new)
        guard error == .success, let observer = new else { continue }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        var attached = false
        for event in [
          kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
          kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
          kAXUIElementDestroyedNotification, kAXMovedNotification, kAXResizedNotification,
        ] {
          let code = AXObserverAddNotification(observer, app, event as CFString, nil)
          if code == .success { attached = true }
          if code == .cannotComplete || code == .apiDisabled { break }
        }
        guard attached else { continue }
        self.observers[pid] = observer
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
      }
    }
  }

  func watchRegularApps() {
    let pids = NSWorkspace.shared.runningApplications.filter {
      $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier > 0
    }.map(\.processIdentifier)
    update(Set(pids))
  }
}

// Match the previous monitor-connection hook, scoped to this login session's
// system Dock. Disconnects, resolution changes and ordinary wakes skip it.
func restartDockForAddedDisplay() -> Bool {
  guard
    let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
      .first(where: {
        $0.bundleURL?.path == "/System/Library/CoreServices/Dock.app" && !$0.isTerminated
      }),
    dock.processIdentifier > 1
  else { return false }
  return kill(dock.processIdentifier, SIGTERM) == 0
}
