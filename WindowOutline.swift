import Cocoa

// Transparent center and two hairlines keep even a black or white choice
// legible against wallpaper, neighboring tiles and the moving window itself.
final class OutlineView: NSView {
  static let radius: CGFloat = 18
  static let halfStroke: CGFloat = 3
  var pathRadius = OutlineView.radius {
    didSet { if pathRadius != oldValue { needsDisplay = true } }
  }
  var color = NSColor.controlAccentColor { didSet { needsDisplay = true } }
  // Every piece draws the same path in its own coordinates. AppKit clips it
  // to the view, so adjoining edges never double up at partial opacity.
  var pathBounds: CGRect = .zero {
    didSet { if pathBounds != oldValue { needsDisplay = true } }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.clear.setFill()
    dirtyRect.fill(using: .copy)
    Self.drawRing(in: pathBounds, color: color, radius: pathRadius)
  }

  // The Settings sample uses the same three strokes on its own background.
  static func drawRing(in bounds: CGRect, color: NSColor, radius: CGFloat = OutlineView.radius) {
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

  fileprivate func draw(
    _ piece: CGRect, of box: CGRect, color: NSColor, radius: CGFloat = OutlineView.radius
  ) {
    ring.pathRadius = radius
    if ring.color != color { ring.color = color }
    ring.pathBounds = box.offsetBy(dx: -piece.minX, dy: -piece.minY)
    if frame != piece { setFrame(piece, display: true, animate: false) }
  }
}

final class WindowOutline: OutlinePanel {
  private(set) var edgePanels: [OutlinePanel] = []
  private static let outset: CGFloat = 5

  // The stroke center sits two points outside the window. Keep square
  // corners mitered and concentric rounded corners centered on the window.
  static func ringRadius(for radius: CGFloat?) -> CGFloat {
    guard let radius, radius.isFinite, radius >= 0 else { return OutlineView.radius }
    return radius == 0 ? 0 : radius + outset - OutlineView.halfStroke
  }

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

  // Only check on a clipped focus redraw. Ordering above the owner also
  // jumps above its attached panels. WindowServer reports these front to back
  // in the same top-left coordinates as the tile.
  private static func overlapsPanel(_ owner: WindowRef, tile: CGRect, radius: CGFloat) -> Bool {
    guard
      let rows = CGWindowListCopyWindowInfo(
        [.optionOnScreenAboveWindow, .excludeDesktopElements], owner.id) as? [NSDictionary]
    else { return true }
    let outer = tile.insetBy(dx: -outset, dy: -outset)
    let inner = tile.insetBy(dx: radius, dy: radius)
    return rows.contains { row in
      guard row[kCGWindowOwnerPID] as? Int32 == owner.pid,
        row[kCGWindowLayer] as? Int == 0,
        (row[kCGWindowAlpha] as? Double ?? 1) > 0,
        let data = row[kCGWindowBounds] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: data)
      else { return false }
      return frame.intersects(outer) && !inner.contains(frame)
    }
  }

  // A split at the end of a corner leaves only the straight side under
  // the owner's shadow. Keep the entire clipped ring in front unless an
  // attached panel needs the exterior stroke behind it.
  static func layers(
    outer: CGRect, visible box: CGRect, overlapsPanel: Bool, radius: CGFloat = OutlineView.radius
  ) -> (
    back: CGRect?, front: [CGRect]
  ) {
    guard box != outer else { return (box, []) }
    guard overlapsPanel else { return (nil, [box]) }
    let corner = max(radius, OutlineView.halfStroke) + OutlineView.halfStroke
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

  func show(around tile: CGRect, color: NSColor, focused owner: WindowRef? = nil) {
    let screens = NSScreen.screens
    let dock = AutoHiddenDock.current
    guard let top = screens.first?.frame.maxY,
      let box = Self.bounds(
        for: tile, primaryTop: top, visible: screens.map { $0.workArea(dock: dock) })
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

    let outer = Self.outerFrame(for: tile, primaryTop: top)
    let radius = Self.ringRadius(for: windowCornerRadius(owner.id).map { CGFloat($0.doubleValue) })
    let parts = Self.layers(
      outer: outer, visible: box,
      overlapsPanel: box != outer && Self.overlapsPanel(owner, tile: tile, radius: radius),
      radius: radius)
    level = .normal
    draw(parts.back ?? box, of: box, color: color, radius: radius)
    order(parts.back == nil ? .above : .below, relativeTo: Int(owner.id))
    let strips = parts.back == nil ? [] : parts.front
    while edgePanels.count < strips.count { edgePanels.append(OutlinePanel()) }
    for (index, panel) in edgePanels.enumerated() {
      guard index < strips.count else {
        if panel.isVisible { panel.orderOut(nil) }
        continue
      }
      panel.alphaValue = alphaValue
      panel.draw(strips[index], of: box, color: color, radius: radius)
      panel.order(.above, relativeTo: Int(owner.id))
    }
  }
}
