import Cocoa

// Transparent center and two hairlines keep even a black or white choice
// legible against wallpaper, neighboring tiles and the moving window itself.
final class OutlineView: NSView {
  var color = NSColor.controlAccentColor { didSet { needsDisplay = true } }
  var cutouts: [CGRect] = [] {
    didSet { if cutouts != oldValue { needsDisplay = true } }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.clear.setFill()
    dirtyRect.fill(using: .copy)
    Self.drawRing(in: bounds, color: color)
    // A translucent popup can show all three strokes through its background
    // even when macOS has ordered it above the focus ring.
    NSColor.clear.setFill()
    for rect in cutouts { rect.fill(using: .copy) }
  }

  // The Settings sample uses the same three strokes on its own background.
  static func drawRing(in bounds: CGRect, color: NSColor) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 3), xRadius: 18, yRadius: 18)
    func stroke(_ ink: NSColor, width: CGFloat) {
      ink.setStroke()
      path.lineWidth = width
      path.stroke()
    }
    stroke(.black.withAlphaComponent(0.52), width: 6)
    stroke(.white.withAlphaComponent(0.68), width: 4.5)
    stroke(color, width: 3.5)
  }
}

final class WindowOutline: NSPanel {
  private let ring = OutlineView()
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    ignoresMouseEvents = true
    hasShadow = false
    isMovable = false
    isExcludedFromWindowsMenu = true
    animationBehavior = .none
    collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
    contentView = ring
    setAccessibilityElement(false)
  }

  // Dim the entire ring, including its two contrast strokes.
  func setOpacity(_ percent: Int) {
    alphaValue = CGFloat(max(0, min(100, percent))) / 100
  }

  // Wahoo and CGEvent use a top-left origin. AppKit uses a bottom-left
  // origin relative to the primary display, including on secondary screens.
  static func bounds(for tile: CGRect, primaryTop: CGFloat, visible: [CGRect]) -> CGRect? {
    let rect = CGRect(
      x: tile.minX, y: primaryTop - tile.maxY, width: tile.width, height: tile.height)
    let center = CGPoint(x: rect.midX, y: rect.midY)
    guard !rect.isEmpty, let screen = visible.first(where: { $0.contains(center) }) else {
      return nil
    }
    // Keep all four edges visible even when the screen padding is zero.
    return rect.insetBy(dx: -5, dy: -5).intersection(screen)
  }

  // Convert relative to the actual panel after clipping at the screen edges.
  // One extra point clears the antialiased edge of a fractional popup frame.
  static func cutout(for popup: CGRect, panel: CGRect, primaryTop: CGFloat) -> CGRect? {
    let local = CGRect(
      x: popup.minX - panel.minX, y: primaryTop - popup.maxY - panel.minY,
      width: popup.width, height: popup.height)
    let clipped = local.insetBy(dx: -1, dy: -1).intersection(
      CGRect(origin: .zero, size: panel.size))
    return clipped.isEmpty ? nil : clipped
  }

  func setCoveringFrames(_ frames: [CGRect]) {
    guard !frames.isEmpty, let top = NSScreen.screens.first?.frame.maxY else {
      if !ring.cutouts.isEmpty { ring.cutouts = [] }
      return
    }
    ring.cutouts = frames.compactMap { Self.cutout(for: $0, panel: frame, primaryTop: top) }
  }

  func show(around tile: CGRect, color: NSColor, above owner: ID? = nil, coveredBy: [CGRect] = []) {
    let screens = NSScreen.screens
    guard let top = screens.first?.frame.maxY,
      let box = Self.bounds(for: tile, primaryTop: top, visible: screens.map(\.visibleFrame))
    else {
      orderOut(nil)
      return
    }
    if ring.color != color { ring.color = color }
    if frame != box { setFrame(box, display: true, animate: false) }
    setCoveringFrames(owner == nil ? [] : coveredBy)
    if let owner {
      // Stay immediately above the focused window, beneath palettes and menus.
      level = .normal
      order(.above, relativeTo: Int(owner))
    } else {
      level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)))
      if !isVisible { orderFrontRegardless() }
    }
  }
}
