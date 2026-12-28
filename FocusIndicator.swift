import Cocoa

// The Dock surface can linger after the window has finished animating.
// Require actual displacement first, and revoke the preview on reversal.
struct OverviewReturn {
  let target: FocusTarget
  private var displaced = false
  private(set) var restored = false

  init(_ target: FocusTarget) { self.target = target }

  mutating func observe(_ frame: CGRect?) {
    if let frame, target.needsOverviewCheck(frame) { displaced = true }
    restored = displaced && frame == target.frame
  }
}

struct FocusTarget: Equatable {
  let ref: WindowRef
  let frame: CGRect

  // Horizontal translation alone is the ordinary Space swipe.
  func needsOverviewCheck(_ visible: CGRect) -> Bool {
    visible.size != frame.size || visible.minY != frame.minY
  }

  static func frontPID() -> pid_t? {
    guard let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
      !app.isHidden, !app.isTerminated
    else { return nil }
    return app.processIdentifier
  }

  // During an interactive Space transition WindowServer includes the slide
  // in the reported x coordinate. The outline is on the same Space and
  // already receives that transform. AXPosition stays in desktop coordinates.
  static func desktopFrame(_ visible: CGRect, position: CGPoint?) -> CGRect {
    guard let position, position.x.isFinite, abs(position.y - visible.minY) <= 1,
      abs(position.x - visible.minX) > 1
    else { return visible }
    var result = visible
    result.origin.x = position.x
    return result
  }

  private static func position(of window: AXUIElement) -> CGPoint? {
    guard let value = read(window, "AXPosition"), CFGetTypeID(value) == AXValueGetTypeID()
    else { return nil }
    var point = CGPoint.zero
    guard AXValueGetValue(value as! AXValue, .cgPoint, &point) else { return nil }
    return point
  }

  // Read just the key window, including floating windows. Never infer focus
  // from stacking order, a layout prediction or the cursor's position.
  static func resolve(_ pid: pid_t) -> Self? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.12)
    guard let value = read(app, "AXFocusedWindow"), CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return nil }
    let window = value as! AXUIElement
    AXUIElementSetMessagingTimeout(window, 0.12)
    let ref = WindowRef(id: windowID(window), pid: pid)
    guard ref.id > 0, standardWindow(window) == true, let frame = visibleFrame(of: ref),
      let spaces = nativeMembership(ref.id), spaces.count == 1,
      nativeDesktops().contains(where: { $0.id == spaces.first && $0.active && $0.ordinary })
    else { return nil }
    return Self(ref: ref, frame: desktopFrame(frame, position: position(of: window)))
  }
}

// Keep focus updates independent of slow apps in the full layout scan. AppKit
// owns the shared outline. Only the latest lookup may update it.
final class FocusIndicator {
  private let panel: WindowOutline
  private let queue: DispatchQueue
  private var lookup: DispatchWorkItem?
  private var generation = 0
  private(set) var current: FocusTarget?

  init(
    panel: WindowOutline,
    queue: DispatchQueue = DispatchQueue(
      label: "com.vheissulabs.wahoo.focus", qos: .userInitiated)
  ) {
    self.panel = panel
    self.queue = queue
  }

  func suspend() {
    generation += 1
    lookup?.cancel()
    lookup = nil
  }

  func cancel() {
    suspend()
    if current != nil { panel.orderOut(nil) }
    current = nil
  }

  func update(
    color: NSColor, eligible: Set<WindowRef>? = nil,
    front: @escaping () -> pid_t? = FocusTarget.frontPID,
    resolve: @escaping (pid_t) -> FocusTarget? = FocusTarget.resolve
  ) {
    guard eligible?.isEmpty != true, let pid = front() else {
      cancel()
      return
    }
    if let current, current.ref.pid != pid { cancel() }
    suspend()
    let token = generation
    let job = DispatchWorkItem { [weak self] in
      let target = resolve(pid)
      DispatchQueue.main.async {
        guard let self, self.generation == token else { return }
        self.lookup = nil
        guard let target, target.ref.pid == pid, front() == pid,
          eligible?.contains(target.ref) != false
        else {
          self.cancel()
          return
        }
        self.current = target
        self.panel.show(around: target.frame, color: color, focused: target.ref.id)
      }
    }
    lookup = job
    queue.async(execute: job)
  }
}
