import Cocoa

// Only grab verified empty title-bar chrome beside a standard zoom button.
private func child(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
  guard let value = read(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else {
    return nil
  }
  return (value as! AXUIElement)
}

private func titleBarPoint(_ window: AXUIElement) -> CGPoint? {
  guard read(window, "AXSubrole") as? String == "AXStandardWindow",
    let zoom = child(window, "AXZoomButton"),
    let position = read(zoom, "AXPosition"), CFGetTypeID(position) == AXValueGetTypeID(),
    let size = read(zoom, "AXSize"), CFGetTypeID(size) == AXValueGetTypeID(),
    let origin = read(window, "AXPosition"), CFGetTypeID(origin) == AXValueGetTypeID()
  else { return nil }
  var point = CGPoint.zero
  var bounds = CGSize.zero
  var top = CGPoint.zero
  guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
    AXValueGetValue(size as! AXValue, .cgSize, &bounds),
    AXValueGetValue(origin as! AXValue, .cgPoint, &top),
    bounds.width > 0, bounds.height > 0
  else { return nil }
  let grab = CGPoint(x: point.x + bounds.width + 7, y: point.y + bounds.height / 2)
  guard grab.x > top.x, grab.y > top.y, grab.y < top.y + 48 else { return nil }
  return grab
}

func dragUsingAccessibility(pid: pid_t, id: ID, desktop: Int) -> String? {
  let application = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(application, 0.25)
  guard let window = child(application, "AXFocusedWindow"), windowID(window) == id,
    let point = titleBarPoint(window), let original = CGEvent(source: nil)?.location,
    let source = CGEventSource(stateID: .hidSystemState)
  else { return "No standard title bar" }
  let system = AXUIElementCreateSystemWide()
  AXUIElementSetMessagingTimeout(system, 0.25)
  func safe() -> Bool {
    var hit: AXUIElement?
    return NSEvent.pressedMouseButtons == 0
      && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
      && AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success
      && hit.map { CFEqual($0, window) } == true
  }
  func mouse(_ type: CGEventType, _ location: CGPoint) -> CGEvent? {
    let event = CGEvent(
      mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: .left)
    event?.flags = []
    return event
  }
  let offset = CGPoint(x: point.x + 5, y: point.y)
  guard safe(), let move = mouse(.mouseMoved, point), let down = mouse(.leftMouseDown, point),
    let drag = mouse(.leftMouseDragged, offset), let back = mouse(.leftMouseDragged, point),
    let up = mouse(.leftMouseUp, point)
  else { return "Title bar blocked" }
  guard CGWarpMouseCursorPosition(point) == .success else { return "Cannot reach title bar" }
  defer { CGWarpMouseCursorPosition(original) }
  move.post(tap: .cghidEventTap)
  Thread.sleep(forTimeInterval: 0.02)
  guard safe() else { return "Window changed" }
  down.post(tap: .cghidEventTap)
  defer { up.post(tap: .cghidEventTap) }
  Thread.sleep(forTimeInterval: 0.03)
  drag.post(tap: .cghidEventTap)
  Thread.sleep(forTimeInterval: 0.05)
  let sent = focusUsingDesktopKey(desktop)
  if sent { Thread.sleep(forTimeInterval: 0.48) }
  back.post(tap: .cghidEventTap)
  Thread.sleep(forTimeInterval: 0.02)
  return sent ? nil : "Desktop shortcut unavailable"
}
