import Cocoa

struct DragPointer {
  let point: CGPoint
  let option: Bool
  let down: Bool

  static func current() -> Self? {
    guard let event = CGEvent(source: nil) else { return nil }
    return Self(
      point: event.location, option: event.flags.contains(.maskAlternate),
      down: NSEvent.pressedMouseButtons & 1 == 1)
  }
}

// Track only a held mouse button. A timer also observes Option changes when
// the pointer is still, or if an app consumes title-bar events in its drag loop.
final class DropPreview {
  private let panel: WindowOutline
  private var timer: Timer?
  private var generation = 0
  private var checking = false
  private(set) var highlighted: DropTarget?
  private var lastOption = false
  private var lastPoint: CGPoint?
  private var lastCheck: TimeInterval = 0

  init(panel: WindowOutline) { self.panel = panel }

  private func hide() {
    if highlighted != nil { panel.orderOut(nil) }
    highlighted = nil
  }

  func cancel() {
    timer?.invalidate()
    timer = nil
    generation += 1
    checking = false
    lastPoint = nil
    hide()
  }

  func begin(
    at start: CGPoint, behavior: DragBehavior, color: NSColor?, queue: DispatchQueue,
    dragToMaximize: Bool = false,
    pointer: @escaping () -> DragPointer? = DragPointer.current,
    focus: FocusIndicator? = nil,
    resolve: @escaping (WindowDrag) -> DropTarget?,
    released: @escaping (DragPointer) -> Void
  ) {
    cancel()
    let token = generation
    focus?.suspend()
    let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
      guard let self, token == self.generation else {
        timer.invalidate()
        return
      }
      guard let sample = pointer() else {
        self.cancel()
        return
      }
      if !sample.down {
        self.cancel()
        released(sample)
        return
      }
      let end = sample.point
      if sample.option != self.lastOption {
        self.lastOption = sample.option
        self.lastPoint = nil
        self.hide()
      }
      let action = behavior.withOption(sample.option)
      let away = abs(end.x - start.x) > 2 || abs(end.y - start.y) > 2
      let previewColor = action == .swap || sample.option || dragToMaximize ? color : nil
      let focused = focus?.current
      guard away, previewColor != nil || focused != nil else {
        self.lastPoint = nil
        self.hide()
        return
      }
      if self.highlighted?.zone.contains(end) == false { self.hide() }
      guard !self.checking else { return }
      let now = ProcessInfo.processInfo.systemUptime
      if end == self.lastPoint && now - self.lastCheck < 0.10 { return }
      self.lastPoint = end
      self.lastCheck = now
      self.checking = true
      let drag = WindowDrag(
        start: start, end: end, behavior: action, resize: false, option: sample.option,
        dragToMaximize: dragToMaximize)
      queue.async {
        let target = previewColor == nil ? nil : resolve(drag)
        // A selection drag moves the pointer but leaves the window in place.
        // Keep the focus ring until the frame moves or a drop takes over.
        let dismissFocus =
          target != nil
          || focused.map {
            visibleFrame(of: $0.ref)?.near($0.frame) != true
          } == true
        DispatchQueue.main.async {
          guard self.generation == token else { return }
          self.checking = false
          if dismissFocus { focus?.cancel() }
          // A delayed lookup cannot resurrect a dismissed outline or draw on
          // the old tile after the pointer has already crossed another divider.
          guard let color = previewColor, let target, let latest = pointer(), latest.down,
            latest.option == sample.option, target.zone.contains(latest.point)
          else {
            self.hide()
            return
          }
          guard self.highlighted != target else { return }
          self.highlighted = target
          self.panel.show(around: target.frame, color: color)
        }
      }
    }
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
}
