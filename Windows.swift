import Cocoa

func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
  var result: CFTypeRef?
  AXUIElementCopyAttributeValue(element, key as CFString, &result)
  return result
}

struct Window {
  let element: AXUIElement
  let pid: pid_t

  func place(_ frame: CGRect) {
    var origin = frame.origin
    var size = frame.size
    guard let point = AXValueCreate(.cgPoint, &origin),
      let dimensions = AXValueCreate(.cgSize, &size)
    else { return }
    AXUIElementSetAttributeValue(element, "AXSize" as CFString, dimensions)
    AXUIElementSetAttributeValue(element, "AXPosition" as CFString, point)
    AXUIElementSetAttributeValue(element, "AXSize" as CFString, dimensions)
  }

  func focus() {
    NSRunningApplication(processIdentifier: pid)?.activate()
    AXUIElementPerformAction(element, "AXRaise" as CFString)
  }
}
