import Cocoa

func nativeDesktops() -> [Desktop] {
  guard let groups = displays() as? [[String: Any]] else { return [] }
  return Desktop.indexed(groups) ?? []
}

func nativeMembership(_ id: ID) -> [UInt64]? {
  spacesForWindow(id)?.map(\.uint64Value)
}

func desktopWindows(_ pid: pid_t) -> [DesktopWindow]? {
  guard let windows = CGWindowListCopyWindowInfo(.optionAll, 0) as? [[String: Any]] else {
    return nil
  }
  var result = [DesktopWindow]()
  for window in windows
  where window[kCGWindowOwnerPID as String] as? pid_t == pid
    && window[kCGWindowLayer as String] as? Int == 0
  {
    guard let id = window[kCGWindowNumber as String] as? ID,
      let spaces = nativeMembership(id)
    else { return nil }
    // AppKit also creates off-screen helper surfaces that don't belong to a Space.
    if spaces.isEmpty { continue }
    let visible =
      window[kCGWindowIsOnscreen as String] as? Bool == true
      && (window[kCGWindowAlpha as String] as? Double ?? 1) > 0
    result.append(DesktopWindow(id: id, spaces: spaces, onscreen: visible))
  }
  return result
}

func dockPin(_ app: NSRunningApplication) -> Bool {
  guard let bundle = app.bundleIdentifier else { return true }
  let assignments =
    CFPreferencesCopyAppValue("app-bindings" as CFString, "com.apple.spaces" as CFString)
    as? [String: Any]
  return assignments?[bundle] != nil
}

func describeFrontWindow(_ app: NSRunningApplication?, window: DesktopWindow?, spaces: [Desktop])
  -> String
{
  guard let app, let name = app.localizedName, let window
  else { return "No visible window" }
  guard window.spaces.count == 1, let space = spaces.first(where: { $0.id == window.spaces.first })
  else {
    return "\(name) · multiple Spaces"
  }
  return "\(name) · " + (space.number.map { "Desktop \($0)" } ?? "Fullscreen")
}

func focusDesktop(
  _ target: Int, desktops: () -> [Desktop] = nativeDesktops,
  sendKey: (Int) -> Bool = focusUsingDesktopKey
) -> String {
  guard desktopSessionAvailable() else { return "Desktop unavailable" }
  guard let desktop = desktops().first(where: { $0.number == target }) else {
    return "No ordinary Desktop \(target)"
  }
  if desktop.active { return "Desktop \(target)" }
  guard sendKey(target) else { return "Check Control-\(target) in Mission Control" }
  return waitUntil { desktops().contains { $0.id == desktop.id && $0.active } }
    ? "Desktop \(target)" : "Desktop switch failed"
}

enum WorkspaceFollowResult { case followed, rolledBack, unconfirmed }

// Assignment can transfer keyboard focus to the previous app on the
// source desktop. Use the focus decision made just before assignment,
// but only switch if the exact same desktop is still under that number.
func finishWorkspaceSwitch(
  to target: Desktop, from original: [Desktop], desktops: () -> [Desktop],
  ready: () -> Bool, sendKey: (Int) -> Bool, rollback: () -> Bool
) -> WorkspaceFollowResult {
  func arrived(_ list: [Desktop]) -> Bool {
    list.contains {
      $0.active && $0.ordinary && $0.id == target.id && $0.uuid == target.uuid
        && $0.display == target.display
    }
  }
  guard let number = target.number, target.uuid != nil, !target.active,
    original.contains(target), ready()
  else { return .unconfirmed }
  let current = desktops()
  if arrived(current) { return .followed }
  guard current == original else { return .unconfirmed }
  if sendKey(number) && waitUntil({ arrived(desktops()) }) { return .followed }
  // Undo only on an unchanged source with a single confirmed window.
  guard ready(), desktops() == original, rollback() else { return .unconfirmed }
  return .rolledBack
}

func followWorkspaceWindow(
  _ move: WorkspaceReturn, to target: Desktop, from original: [Desktop],
  app: NSRunningApplication, access: WindowAccess
) -> WorkspaceFollowResult {
  let ref = move.window
  let clicks = CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
  func ready() -> Bool {
    guard desktopSessionAvailable(), NSEvent.pressedMouseButtons == 0,
      CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown) == clicks,
      !app.isTerminated, !app.isHidden, !dockPin(app),
      let windows = desktopWindows(ref.pid), windows.count == 1, let only = windows.first,
      only.id == ref.id, only.spaces == [target.id]
    else { return false }
    return true
  }
  let outcome = finishWorkspaceSwitch(
    to: target, from: original, desktops: nativeDesktops, ready: ready,
    sendKey: focusUsingDesktopKey,
    rollback: {
      relocateSingleWindow(
        move.source.space, assign: { assignProcessSpace(ref.pid, $0) },
        arrived: { nativeMembership(ref.id) == [move.source.space] }) == nil
    })
  guard outcome == .followed else { return outcome }
  guard waitUntil({ visibleFrame(of: ref) != nil }), ready(),
    nativeDesktops().contains(where: { $0.id == target.id && $0.uuid == target.uuid && $0.active })
  else { return .unconfirmed }
  if !app.isActive { access.focus(ref) }
  guard waitUntil({ app.isActive }), access.inspect([ref])?.focus == ref.id else {
    return .unconfirmed
  }
  return .followed
}

// The foreground process is captured when the key is pressed. Never select an
// arbitrary window from the desktop if the application changes during a request.
func moveAndFollow(
  _ target: Int, app: NSRunningApplication?, expected: ID? = nil, reflow: (() -> Void)? = nil
) -> String {
  // Both the legacy CLI and a request queued before lock can reach here
  // without passing through the menu's current-session check.
  guard desktopSessionAvailable() else { return "Desktop unavailable" }
  guard let app, app.activationPolicy == .regular, !app.isTerminated,
    app.isActive, !app.isHidden
  else { return "No active app" }
  let pid = app.processIdentifier
  let all = nativeDesktops()
  guard let destination = all.first(where: { $0.number == target }) else {
    return "No ordinary Desktop \(target)"
  }
  guard let windows = desktopWindows(pid) else { return "Cannot read window locations" }
  let plan = planMove(windows, desktops: all, destination: destination, pinned: dockPin(app))
  if case .unavailable(let message) = plan { return message }
  guard let front = windows.first(where: { $0.onscreen }), let source = front.spaces.first,
    expected == nil || expected == front.id
  else { return "Focused window changed" }
  if destination.id == source { return "Desktop \(target)" }

  // Do not send a window away unless a desktop switch is available.
  let canUseKeys = AXIsProcessTrusted()
  guard desktopKey(target) != nil, canUseKeys else {
    return canUseKeys
      ? "Enable Control-\(target) in Mission Control" : "Allow Wahoo Accessibility"
  }
  guard app.isActive, !app.isTerminated, !app.isHidden, desktopWindows(pid) == windows,
    nativeDesktops() == all, desktopSessionAvailable()
  else { return "Window or desktop changed" }
  switch plan {
  case .unavailable(let message): return message
  case .individual(let id):
    // Never use a process assignment when it could affect another window.
    trace("Individual window \(id) → desktop \(target)")
    let error = dragUsingAccessibility(pid: pid, id: id, desktop: target)
    if let error { return error }
    guard waitUntil({ nativeMembership(id) == [destination.id] }) else {
      return "Window did not move"
    }
    reflow?()
  case .single(let id):
    trace("Window \(id) → desktop \(target)")
    if let error = relocateSingleWindow(
      destination.id, assign: { assignProcessSpace(pid, $0) },
      arrived: { nativeMembership(id) == [destination.id] })
    {
      return error
    }
    reflow?()
    let outcome = focusDesktop(target)
    if outcome != "Desktop \(target)" {
      // Restore only if still on the original desktop and no other window
      // appeared. Never drag an unrelated window back after an app switch.
      if desktopSessionAvailable(), !app.isTerminated, nativeDesktops() == all,
        let now = desktopWindows(pid), now.count == 1, now[0].id == id,
        now[0].spaces == [destination.id], !dockPin(app),
        relocateSingleWindow(
          source, assign: { assignProcessSpace(pid, $0) },
          arrived: { nativeMembership(id) == [source] }) == nil
      {
        reflow?()
        app.activate()
        return "Switch failed · window restored"
      }
      return "Moved to \(target) · follow failed"
    }
  }
  return confirmFocus(destination, window: front.id, app: app)
}

func confirmFocus(_ destination: Desktop, window: ID, app: NSRunningApplication) -> String {
  guard let number = destination.number else { return "Desktop unavailable" }
  guard
    waitUntil({
      nativeDesktops().contains(where: { $0.id == destination.id && $0.active })
        && nativeMembership(window) == [destination.id]
    })
  else { return "Moved to \(number) · follow failed" }
  guard !app.isTerminated else { return "App closed" }
  let visible = waitUntil {
    desktopWindows(app.processIdentifier)?.contains { $0.id == window && $0.onscreen } == true
  }
  guard visible else { return "Desktop \(number) · window not visible" }
  guard desktopSessionAvailable() else { return "Desktop unavailable" }
  app.activate()
  if AXIsProcessTrusted(),
    let element = read(AXUIElementCreateApplication(app.processIdentifier), "AXFocusedWindow"),
    CFGetTypeID(element) == AXUIElementGetTypeID()
  {
    let ax = element as! AXUIElement
    if windowID(ax) == window { AXUIElementPerformAction(ax, "AXRaise" as CFString) }
  }
  if !Thread.isMainThread && !waitUntil({ app.isActive }) {
    return "Desktop \(number) · click window to focus"
  }
  return "Desktop \(number)"
}
