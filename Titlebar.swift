import Cocoa

// Use recognized title-bar anchors and verify an empty drag path. Never
// click an arbitrary point in an app with a custom toolbar or tab strip.
private func child(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
  guard let value = read(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else {
    return nil
  }
  return (value as! AXUIElement)
}

private func frameOfElement(_ element: AXUIElement) -> CGRect? {
  guard let position = read(element, "AXPosition"), CFGetTypeID(position) == AXValueGetTypeID(),
    let size = read(element, "AXSize"), CFGetTypeID(size) == AXValueGetTypeID()
  else { return nil }
  var point = CGPoint.zero
  var bounds = CGSize.zero
  guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
    AXValueGetValue(size as! AXValue, .cgSize, &bounds),
    point.x.isFinite, point.y.isFinite, bounds.width.isFinite, bounds.height.isFinite,
    bounds.width > 0, bounds.height > 0
  else { return nil }
  return CGRect(origin: point, size: bounds)
}

struct TitleBar {
  static let dragDistance: CGFloat = 5

  static func candidates(window: CGRect, buttons: [CGRect], title: CGRect?) -> [CGPoint] {
    let inset = window.insetBy(dx: 6, dy: 4)
    guard window.width >= 100, window.height >= 60 else { return [] }
    func atTop(_ frame: CGRect) -> Bool {
      !frame.isEmpty && window.contains(frame)
        && frame.midY < window.minY + min(56, window.height / 2)
    }
    let controls = buttons.filter { atTop($0) && $0.width <= 48 && $0.height <= 42 }
    let caption = title.flatMap { atTop($0) ? $0 : nil }
    let avoid = controls + (caption.map { [$0] } ?? [])
    var result = [CGPoint]()
    func add(_ x: CGFloat, _ y: CGFloat) {
      let path = CGRect(x: x - 1, y: y - 1, width: dragDistance + 2, height: 2)
      let point = CGPoint(x: x, y: y)
      guard inset.contains(path),
        !avoid.contains(where: { $0.insetBy(dx: -2, dy: -2).intersects(path) }),
        !result.contains(point)
      else { return }
      result.append(point)
    }
    // Prefer the inner edge of the traffic lights, including mirrored sets.
    let near = controls.sorted { abs($0.midX - window.midX) < abs($1.midX - window.midX) }
    if let button = near.first {
      let left = button.midX < window.midX
      for gap: CGFloat in [7, 18, 36, 58] {
        add(left ? button.maxX + gap : button.minX - gap - dragDistance, button.midY)
      }
    }
    if let caption {
      add(caption.minX - 10 - dragDistance, caption.midY)
      add(caption.maxX + 10, caption.midY)
    }
    return result
  }

  // Only accept bare window chrome at the height of a standard title bar.
  // A toolbar button, document, tab or text field must keep its own clicks.
  static func window(at point: CGPoint, pid: pid_t) -> WindowRef? {
    let app = AXUIElementCreateApplication(pid)
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(app, 0.15)
    AXUIElementSetMessagingTimeout(system, 0.15)
    var hit: AXUIElement?
    guard let window = child(app, "AXFocusedWindow"), standardWindow(window) == true,
      let bounds = frameOfElement(window), bounds.contains(point),
      point.y - bounds.minY < 56,
      let button = child(window, "AXCloseButton"), let frame = frameOfElement(button),
      abs(frame.midY - point.y) <= max(12, frame.height),
      AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
      let hit, CFEqual(hit, window)
    else { return nil }
    return WindowRef(id: windowID(window), pid: pid)
  }

  static func points(_ window: AXUIElement) -> [CGPoint] {
    guard standardWindow(window) == true, let frame = frameOfElement(window) else { return [] }
    let buttons = ["AXZoomButton", "AXMinimizeButton", "AXCloseButton", "AXFullScreenButton"]
      .compactMap { child(window, $0) }.compactMap(frameOfElement)
    let title = child(window, "AXTitleUIElement").flatMap { item in
      read(item, "AXRole") as? String == "AXStaticText" ? frameOfElement(item) : nil
    }
    return candidates(window: frame, buttons: buttons, title: title)
  }
}

func dragUsingAccessibility(pid: pid_t, id: ID, desktop: Int) -> String? {
  let application = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(application, 0.25)
  guard desktopSessionAvailable(), let window = child(application, "AXFocusedWindow"),
    windowID(window) == id,
    let original = CGEvent(source: nil)?.location,
    let source = CGEventSource(stateID: .hidSystemState)
  else { return "No standard title bar" }
  let system = AXUIElementCreateSystemWide()
  AXUIElementSetMessagingTimeout(system, 0.25)
  func emptyChrome(_ point: CGPoint) -> Bool {
    var hit: AXUIElement?
    return AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit)
      == .success
      && hit.map { CFEqual($0, window) } == true
  }
  func safe(_ point: CGPoint) -> Bool {
    NSEvent.pressedMouseButtons == 0
      && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
      && emptyChrome(point)
      && emptyChrome(CGPoint(x: point.x + TitleBar.dragDistance, y: point.y))
  }
  func mouse(_ type: CGEventType, _ location: CGPoint) -> CGEvent? {
    let event = CGEvent(
      mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: .left)
    event?.flags = []
    return event
  }
  let candidates = TitleBar.points(window)
  guard !candidates.isEmpty else { return "No usable title bar" }
  guard let point = candidates.first(where: safe) else { return "Title bar blocked" }
  let offset = CGPoint(x: point.x + TitleBar.dragDistance, y: point.y)
  guard let move = mouse(.mouseMoved, point), let down = mouse(.leftMouseDown, point),
    let drag = mouse(.leftMouseDragged, offset), let back = mouse(.leftMouseDragged, point),
    let up = mouse(.leftMouseUp, point)
  else { return "Title bar blocked" }
  guard desktopSessionAvailable(), CGWarpMouseCursorPosition(point) == .success else {
    return "Cannot reach title bar"
  }
  defer { if desktopSessionAvailable() { CGWarpMouseCursorPosition(original) } }
  move.post(tap: .cghidEventTap)
  Thread.sleep(forTimeInterval: 0.02)
  guard desktopSessionAvailable(), let current = child(application, "AXFocusedWindow"),
    windowID(current) == id, TitleBar.points(current).contains(point), safe(point)
  else { return "Window changed" }
  down.post(tap: .cghidEventTap)
  defer { up.post(tap: .cghidEventTap) }
  Thread.sleep(forTimeInterval: 0.03)
  guard desktopSessionAvailable() else { return "Desktop unavailable" }
  drag.post(tap: .cghidEventTap)
  Thread.sleep(forTimeInterval: 0.05)
  let sent = focusUsingDesktopKey(desktop)
  if sent { Thread.sleep(forTimeInterval: 0.48) }
  guard desktopSessionAvailable() else { return "Desktop unavailable" }
  back.post(tap: .cghidEventTap)
  Thread.sleep(forTimeInterval: 0.02)
  return sent ? nil : "Desktop shortcut unavailable"
}
