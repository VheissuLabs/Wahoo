import AppKit

// Coordinates match the icon centers in the Finder layout in dmg.py.
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let canvas = NSRect(x: 0, y: 0, width: 640, height: 370)
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
  NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
}

func label(_ text: String, top: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
  let font = NSFont.systemFont(ofSize: size, weight: weight)
  let face =
    font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? font
  let line = NSAttributedString(string: text, attributes: [.font: face, .foregroundColor: color])
  line.draw(
    at: CGPoint(
      x: floor((canvas.width - line.size().width) / 2), y: canvas.height - top - line.size().height)
  )
}

for scale in [1, 2] {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 640 * scale, pixelsHigh: 370 * scale,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let context = NSGraphicsContext(bitmapImageRep: bitmap)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = context
  context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  NSGradient(colors: [rgb(222, 246, 255), rgb(249, 251, 255), rgb(224, 234, 255)])!
    .draw(in: canvas, angle: -29)

  // Two quiet repetitions of the four-tile mark at the edges.
  for (x, y) in [(-53, 259), (529, -53)] {
    for (dx, dy) in [(0, 0), (0, 86), (86, 0), (86, 86)] {
      let box = NSRect(x: x + dx, y: y + dy, width: 78, height: 78)
      let tile = NSBezierPath(roundedRect: box, xRadius: 16, yRadius: 16)
      rgb(41, 134, 235).withAlphaComponent(0.08).setFill()
      tile.fill()
    }
  }
  label("Install Wahoo", top: 34, size: 29, weight: .bold, color: rgb(20, 40, 68))
  label(
    "Drag Wahoo to Applications, then open it from there.", top: 78, size: 15,
    weight: .medium, color: rgb(65, 86, 116))
  let arrow = NSBezierPath()
  arrow.lineCapStyle = .round
  arrow.lineJoinStyle = .round
  arrow.lineWidth = 5
  arrow.move(to: NSPoint(x: 292, y: 179))
  arrow.line(to: NSPoint(x: 348, y: 179))
  arrow.move(to: NSPoint(x: 333, y: 194))
  arrow.line(to: NSPoint(x: 348, y: 179))
  arrow.line(to: NSPoint(x: 333, y: 164))
  rgb(37, 115, 224).setStroke()
  arrow.stroke()
  label(
    "Look for the four tiles in your menu bar.", top: 313, size: 14,
    weight: .medium, color: rgb(65, 86, 116))
  NSGraphicsContext.restoreGraphicsState()
  let path = directory.appendingPathComponent(scale == 2 ? "background@2x.png" : "background.png")
  try bitmap.representation(using: .png, properties: [:])!.write(to: path)
}
