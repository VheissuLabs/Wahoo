import AppKit

// A resolution-independent version of the four-tile mark in Settings.
// iconutil assembles the regular and Retina sizes into a Finder icon.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  for density in [1, 2] {
    let pixels = points * density
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let scale = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    let plate = NSBezierPath(
      roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 188, yRadius: 188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.shadowBlurRadius = 32 * scale
    shadow.shadowOffset = NSSize(width: 0, height: -14 * scale)
    shadow.set()
    NSColor.systemBlue.setFill()
    plate.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(
      starting: NSColor(srgbRed: 0.14, green: 0.77, blue: 0.88, alpha: 1),
      ending: NSColor(srgbRed: 0.09, green: 0.32, blue: 0.9, alpha: 1))!.draw(in: plate, angle: -55)
    NSColor.white.withAlphaComponent(0.24).setStroke()
    plate.lineWidth = 4
    plate.stroke()
    let small = pixels <= 32
    let gap: CGFloat = small ? 64 : 40
    let side: CGFloat = small ? 224 : 226
    let starts = [512 - gap / 2 - side, 512 + gap / 2]
    for x in starts {
      for y in starts {
        let outline = NSBezierPath(
          roundedRect: NSRect(x: x, y: y, width: side, height: side), xRadius: 49, yRadius: 49)
        NSColor.white.setFill()
        outline.fill()
      }
    }
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(points)x\(points)" + (density == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent(name))
  }
}
