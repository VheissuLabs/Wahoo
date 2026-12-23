import Cocoa

// A missing subrole means we cannot safely classify the window yet.
func standardWindow(_ element: AXUIElement) -> Bool? {
  guard let role = read(element, "AXSubrole") as? String else { return nil }
  return role == "AXStandardWindow" && read(element, "AXFullScreen") as? Bool != true
    && read(element, "AXMinimized") as? Bool != true
}

struct WindowDetail {
  let id: ID
  let eligible: Bool
  let title: String?
  let resizable: Bool?
}
struct Inspection {
  let focus: ID?
  let windows: [WindowDetail]?
}

// Read the app's declared schemes, never the window's document or address.
func handlesWebLinks(_ types: [[String: Any]]) -> Bool {
  let schemes = Set(
    types.flatMap { ($0["CFBundleURLSchemes"] as? [String] ?? []).map { $0.lowercased() } })
  return schemes.contains("http") && schemes.contains("https")
}

struct PlacementRequest {
  let id: ID
  let pid: Int32
  let x, y, w, h: CGFloat
  var frame: CGRect { CGRect(x: x, y: y, width: w, height: h) }
  init(_ ref: WindowRef, _ area: CGRect) {
    id = ref.id
    pid = ref.pid
    x = area.minX
    y = area.minY
    w = area.width
    h = area.height
  }
}

// Accessed from the serial layout queue. Hold references across a switch,
// because AXWindows normally only returns the currently active Space.
final class WindowAccess {
  private var handles = [WindowRef: AXUIElement]()
  private var browsers = [NSRunningApplication: Bool]()
  var coverage = WindowCoverage()

  func name(for ref: WindowRef, app: String, bundle: String, title: String?) -> WindowName {
    var name = WindowName(app: app, bundle: bundle, title: title ?? "")
    guard settingsTitle(name.title, app: app),
      let owner = NSRunningApplication(processIdentifier: ref.pid)
    else { return name }
    if let known = browsers[owner] {
      name.isBrowser = known
    } else if let url = owner.bundleURL, let info = Bundle(url: url) {
      let types = info.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
      name.isBrowser = handlesWebLinks(types)
      browsers[owner] = name.isBrowser
    }
    return name
  }

  func inspect(_ refs: [WindowRef], complete: Bool = false) -> Inspection? {
    guard AXIsProcessTrusted() else { return nil }
    let wanted = Set(refs)
    if complete {
      handles = handles.filter { wanted.contains($0.key) }
      browsers = browsers.filter { !$0.key.isTerminated }
    }
    let active = NSWorkspace.shared.frontmostApplication?.processIdentifier
    var focus: ID?
    var result = [WindowDetail]()
    for pid in Set(refs.map(\.pid)) {
      let ax = AXUIElementCreateApplication(pid)
      AXUIElementSetMessagingTimeout(ax, 0.15)
      var list = read(ax, "AXWindows") as? [AXUIElement] ?? []
      for attr in ["AXMainWindow", "AXFocusedWindow"] {
        guard let value = read(ax, attr), CFGetTypeID(value) == AXUIElementGetTypeID() else {
          continue
        }
        let window = value as! AXUIElement
        list.append(window)
        if attr == "AXFocusedWindow" && pid == active { focus = windowID(window) }
      }
      for element in list {
        AXUIElementSetMessagingTimeout(element, 0.15)
        let key = WindowRef(id: windowID(element), pid: pid)
        if wanted.contains(key) { handles[key] = element }
      }
    }
    for ref in refs {
      guard let element = handles[ref], windowID(element) == ref.id,
        let eligible = standardWindow(element)
      else { continue }
      var size = DarwinBoolean(false)
      var position = DarwinBoolean(false)
      // A timeout during launch says nothing about whether the window is
      // fixed-size. Keep its place pending until the app can answer.
      let sizing = AXUIElementIsAttributeSettable(element, "AXSize" as CFString, &size)
      guard sizing != .cannotComplete, sizing != .invalidUIElement else { continue }
      let moving = AXUIElementIsAttributeSettable(element, "AXPosition" as CFString, &position)
      guard moving != .cannotComplete, moving != .invalidUIElement else { continue }
      result.append(
        WindowDetail(
          id: ref.id, eligible: eligible, title: read(element, "AXTitle") as? String,
          resizable: size.boolValue && position.boolValue))
    }
    return Inspection(focus: focus, windows: result)
  }

  func place(_ requests: [PlacementRequest]) {
    guard !requests.isEmpty, desktopSessionAvailable() else { return }
    for req in requests {
      let ref = WindowRef(id: req.id, pid: req.pid)
      guard let element = handles[ref], windowID(element) == req.id,
        read(element, "AXFullScreen") as? Bool != true,
        read(element, "AXMinimized") as? Bool != true
      else { continue }
      Window(element: element, pid: req.pid).place(req.frame)
    }
  }
  func focus(_ ref: WindowRef) {
    guard let element = handles[ref], windowID(element) == ref.id, desktopSessionAvailable() else {
      return
    }
    Window(element: element, pid: ref.pid).focus()
  }
  func release() {
    handles.removeAll()
    browsers.removeAll()
    coverage = WindowCoverage()
  }
}
