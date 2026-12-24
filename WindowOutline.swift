import Cocoa

// Transparent center and two hairlines keep even a black or white choice
// legible against wallpaper, neighboring tiles and the moving window itself.
final class OutlineView: NSView {
  static let radius: CGFloat = 18
  static let halfStroke: CGFloat = 3
  var color = NSColor.controlAccentColor { didSet { needsDisplay = true } }
  // Every piece draws the same path in its own coordinates. AppKit clips it
  // to the view, so adjoining edges never double up at partial opacity.
  var pathBounds: CGRect = .zero {
    didSet { if pathBounds != oldValue { needsDisplay = true } }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.clear.setFill()
    dirtyRect.fill(using: .copy)
    Self.drawRing(in: pathBounds, color: color)
  }

  // The Settings sample uses the same three strokes on its own background.
  static func drawRing(in bounds: CGRect, color: NSColor) {
    let path = NSBezierPath(
      roundedRect: bounds.insetBy(dx: halfStroke, dy: halfStroke), xRadius: radius, yRadius: radius)
    func stroke(_ ink: NSColor, width: CGFloat) {
      ink.setStroke()
      path.lineWidth = width
      path.stroke()
    }
    stroke(.black.withAlphaComponent(0.52), width: 2 * halfStroke)
    stroke(.white.withAlphaComponent(0.68), width: 4.5)
    stroke(color, width: 3.5)
  }
}

class OutlinePanel: NSPanel {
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

  fileprivate func draw(_ piece: CGRect, of box: CGRect, color: NSColor) {
    if ring.color != color { ring.color = color }
    ring.pathBounds = box.offsetBy(dx: -piece.minX, dy: -piece.minY)
    if frame != piece { setFrame(piece, display: true, animate: false) }
  }
}

final class WindowOutline: OutlinePanel {
  private(set) var edgePanels: [OutlinePanel] = []
  private static let outset: CGFloat = 5

  // Dim the entire ring, including its two contrast strokes.
  func setOpacity(_ percent: Int) {
    alphaValue = CGFloat(max(0, min(100, percent))) / 100
    for panel in edgePanels { panel.alphaValue = alphaValue }
  }

  override func orderOut(_ sender: Any?) {
    for panel in edgePanels { panel.orderOut(sender) }
    super.orderOut(sender)
  }

  override func close() {
    for panel in edgePanels { panel.close() }
    super.close()
  }

  // Wahoo and CGEvent use a top-left origin. AppKit uses a bottom-left
  // origin relative to the primary display, including on secondary screens.
  static func outerFrame(for tile: CGRect, primaryTop: CGFloat) -> CGRect {
    CGRect(x: tile.minX, y: primaryTop - tile.maxY, width: tile.width, height: tile.height)
      .insetBy(dx: -outset, dy: -outset)
  }

  static func bounds(for tile: CGRect, primaryTop: CGFloat, visible: [CGRect]) -> CGRect? {
    let outer = outerFrame(for: tile, primaryTop: primaryTop)
    let center = CGPoint(x: outer.midX, y: outer.midY)
    guard !tile.isEmpty, let screen = visible.first(where: { $0.contains(center) }) else {
      return nil
    }
    return outer.intersection(screen)
  }

  // AppKit orders a parent and its child panels as a group. Putting a
  // normal-level outline just above the parent can cover its suggestions.
  // Keep the exterior behind the group. Only where the display forces
  // the stroke inside the window do we need a strip in front.
  static func layers(outer: CGRect, visible box: CGRect) -> (back: CGRect?, front: [CGRect]) {
    guard box != outer else { return (box, []) }
    let corner = OutlineView.radius + OutlineView.halfStroke
    var edges = [CGRectEdge]()
    if box.minX > outer.minX { edges.append(.minXEdge) }
    if box.maxX < outer.maxX { edges.append(.maxXEdge) }
    if box.minY > outer.minY { edges.append(.minYEdge) }
    if box.maxY < outer.maxY { edges.append(.maxYEdge) }
    guard edges.count < 4, min(box.width, box.height) > corner * 2 else {
      return (nil, [box])
    }
    var back = box
    var front = [CGRect]()
    for edge in edges {
      let (strip, remainder) = back.divided(atDistance: corner, from: edge)
      front.append(strip)
      back = remainder
    }
    return (back, front)
  }

  func show(around tile: CGRect, color: NSColor, focused owner: ID? = nil) {
    let screens = NSScreen.screens
    guard let top = screens.first?.frame.maxY,
      let box = Self.bounds(for: tile, primaryTop: top, visible: screens.map(\.visibleFrame))
    else {
      orderOut(nil)
      return
    }
    guard let owner else {
      for panel in edgePanels where panel.isVisible { panel.orderOut(nil) }
      draw(box, of: box, color: color)
      level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)))
      if !isVisible { orderFrontRegardless() }
      return
    }

    let parts = Self.layers(outer: Self.outerFrame(for: tile, primaryTop: top), visible: box)
    level = .normal
    draw(parts.back ?? box, of: box, color: color)
    order(parts.back == nil ? .above : .below, relativeTo: Int(owner))
    let strips = parts.back == nil ? [] : parts.front
    while edgePanels.count < strips.count { edgePanels.append(OutlinePanel()) }
    for (index, panel) in edgePanels.enumerated() {
      guard index < strips.count else {
        if panel.isVisible { panel.orderOut(nil) }
        continue
      }
      panel.alphaValue = alphaValue
      panel.draw(strips[index], of: box, color: color)
      panel.order(.above, relativeTo: Int(owner))
    }
  }
}
