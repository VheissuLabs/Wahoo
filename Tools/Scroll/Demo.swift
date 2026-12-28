import Cocoa
import SwiftUI

// Borderless windows let us compare an ideal strip with the landing positions
// measured by the AX probe. Only this demo's own windows are ever touched.
private final class SampleWindow: NSWindow {
  // Animation must resume at the logical position, even when only a sliver was visible.
  var stripFrame: CGRect?
  override var canBecomeKey: Bool { true }
  override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}

private struct Landscape: View {
  let column: Strip.Column
  let active: Bool
  private let names = ["Lagoon", "Canyon", "Glacier", "Orchard", "Dusk", "Harbor"]
  private let hues = [0.49, 0.055, 0.61, 0.25, 0.76, 0.55]

  var body: some View {
    let n = (column.id - 1) % names.count
    let hue = hues[n]
    let accent = Color(hue: hue, saturation: 0.46, brightness: 1)
    ZStack {
      LinearGradient(
        colors: [Color(hue: hue, saturation: 0.7, brightness: 0.28), accent],
        startPoint: .top, endPoint: .bottom)
      Canvas { context, size in
        let w = size.width
        let h = size.height
        let d = min(w, h) * 0.27
        context.fill(
          Path(ellipseIn: CGRect(x: w * 0.61 - d / 2, y: h * 0.43 - d / 2, width: d, height: d)),
          with: .color(Color(red: 1, green: 0.93, blue: 0.76)))
        for i in 0..<6 {
          var path = Path()
          path.move(to: CGPoint(x: 0, y: h))
          for x in stride(from: 0.0, through: 1.01, by: 0.005) {
            let phase = Double(i + n * 2)
            let wave = sin(x * 6 + phase) * 0.065 + cos(x * 11 - phase) * 0.026
            let y = 0.49 + Double(i) * 0.072 + wave
            path.addLine(to: CGPoint(x: x * w, y: y * h))
          }
          path.addLine(to: CGPoint(x: w, y: h))
          path.closeSubpath()
          context.fill(
            path,
            with: .color(Color(hue: hue, saturation: 0.60, brightness: 0.63 - Double(i) * 0.094)))
        }
      }
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text(String(format: "COLUMN   %02d", column.id)).tracking(2)
          Spacer()
          Text(column.width.label + "  WIDTH")
        }.font(.system(size: 13, weight: .semibold, design: .monospaced))
        Text(names[n]).font(.system(size: 58, weight: .medium, design: .serif)).minimumScaleFactor(
          0.4
        ).lineLimit(1)
        Spacer()
        Label(
          active ? "Focused" : "Click to focus",
          systemImage: active ? "circle.inset.filled" : "circle"
        )
        .font(.system(size: 15, weight: .medium))
      }.foregroundStyle(.white).padding(32)
      if !active { Color.black.opacity(0.24) }
    }
    .clipShape(RoundedRectangle(cornerRadius: 18))
    .overlay(
      RoundedRectangle(cornerRadius: 18).strokeBorder(
        .white.opacity(active ? 0.9 : 0.2), lineWidth: active ? 3 : 1))
  }
}

private struct Bar: View {
  let strip: Strip
  let edges: Bool
  let send: (String) -> Void
  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        Label("Scroll", systemImage: "rectangle.split.3x1").font(.headline)
        Divider()
        Button("←") { send("left") }
        HStack(spacing: 4) {
          ForEach(strip.columns) { col in
            Button {
              send("id" + String(col.id))
            } label: {
              Text(String(col.id)).monospacedDigit().frame(width: 24, height: 24)
                .background(
                  col.id == strip.focused ? Color.accentColor : .white.opacity(0.1),
                  in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain)
          }
        }
        Button("→") { send("right") }
        Button("+") { send("n") }.disabled(strip.columns.count >= 10)
        Button("−") { send("w") }.disabled(strip.columns.count <= 1)
        Divider()
        Button(edges ? "40 pt edges" : "Free edges") { send("e") }
        Button("Exit  ⎋") { send("q") }
      }.frame(height: 30)
      Text("← →  Focus      ⇧ ← →  Reorder      1–4  Width      N  Add      W  Close      E  Edges")
        .font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
    }.padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18)).preferredColorScheme(
        .dark)
  }
}

@main private final class Demo: NSObject, NSApplicationDelegate {
  private var strip = Strip()
  private var windows = [Int: SampleWindow]()
  private var edges = false
  private var monitor: Any?
  private lazy var bar = NSPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  private var timer: Timer?
  private var testing = false
  private var scrollDistance: CGFloat = 0
  private var lastScroll: TimeInterval = 0

  static func main() {
    let app = NSApplication.shared
    let delegate = Demo()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    testing = CommandLine.arguments.contains("--smoke")
    for width in [Strip.Width.half, .third, .half, .wide, .third] { strip.insert(width) }
    strip.select(1)
    bar.hidesOnDeactivate = true
    bar.isOpaque = false
    bar.backgroundColor = .clear
    bar.level = .floating
    bar.isReleasedWhenClosed = false
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .scrollWheel]) {
      [weak self] e in
      guard let self else { return e }
      if e.type == .scrollWheel {
        guard abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY), e.momentumPhase.isEmpty else {
          return e
        }
        if e.phase == .began || e.timestamp - self.lastScroll > 0.22 { self.scrollDistance = 0 }
        self.lastScroll = e.timestamp
        self.scrollDistance += e.scrollingDeltaX
        if abs(self.scrollDistance) >= (e.hasPreciseScrollingDeltas ? 75 : 2) {
          self.send(self.scrollDistance < 0 ? "right" : "left")
          self.scrollDistance = 0
        }
        return nil
      }
      if e.type == .leftMouseDown {
        if let id = self.windows.first(where: { $0.value === e.window })?.key {
          self.send("id" + String(id))
        }
        return e
      }
      switch e.keyCode {
      case 123, 124:
        self.send(
          (e.modifierFlags.contains(.shift) ? "swap" : "") + (e.keyCode == 123 ? "left" : "right"))
      case 53: self.send("q")
      default:
        guard let key = e.charactersIgnoringModifiers?.lowercased(),
          ["1", "2", "3", "4", "n", "w", "e", "q"].contains(key)
        else { return e }
        self.send(key)
      }
      return nil
    }
    if !testing { NSApp.activate(ignoringOtherApps: true) }
    render(animated: false)
    if testing {
      let actions = ["right", "right", "swapright", "3", "n", "4", "left", "e", "w", "e", "1"]
      var index = 0
      var deadline = ProcessInfo.processInfo.systemUptime + 3
      Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { tick in
        // Advance only after the animation has actually completed.
        guard self.timer == nil else {
          precondition(ProcessInfo.processInfo.systemUptime < deadline, "Scroll animation stalled")
          return
        }
        self.check()
        if index == actions.count {
          tick.invalidate()
          print("Native Scroll demo passed \(actions.count) actions")
          NSApp.terminate(nil)
          return
        }
        self.send(actions[index])
        index += 1
        deadline = ProcessInfo.processInfo.systemUptime + 3
      }
    }
  }

  func applicationDidChangeScreenParameters(_ notification: Notification) {
    render(animated: false)
  }

  private func check() {
    precondition(timer == nil && windows.count == strip.columns.count)
    guard let id = strip.focused, let win = windows[id], let screen = NSScreen.screens.first else {
      exit(1)
    }
    precondition(screen.visibleFrame.contains(win.frame))
  }

  private func send(_ key: String) {
    switch key {
    case "q":
      NSApp.terminate(nil)
      return
    case "w":
      guard strip.columns.count > 1, let id = strip.focused else { return }
      windows.removeValue(forKey: id)?.close()
      strip.remove()
    case "n":
      guard strip.columns.count < 10 else { return }
      strip.insert()
    case "e": edges.toggle()
    case "left", "right", "swapleft", "swapright":
      strip.move(key.hasSuffix("left") ? -1 : 1, swap: key.hasPrefix("swap"))
    default:
      if let number = Int(key), let size = Strip.Width(rawValue: number - 1) {
        strip.resize(size)
      } else if key.hasPrefix("id"), let id = Int(key.dropFirst(2)) {
        strip.select(id)
      }
    }
    render(animated: true)
  }

  private func render(animated: Bool) {
    guard let screen = NSScreen.screens.first, !strip.columns.isEmpty else { return }
    timer?.invalidate()
    timer = nil
    let area = screen.visibleFrame.insetBy(dx: 12, dy: 12)
    let viewport = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height - 94)
    let frames = strip.layout(in: viewport)
    let barWidth = min(840, area.width)
    bar.setFrame(
      CGRect(x: area.midX - barWidth / 2, y: area.maxY - 82, width: barWidth, height: 82),
      display: true)
    bar.contentView = NSHostingView(
      rootView: Bar(strip: strip, edges: edges) { [weak self] in self?.send($0) })
    if !testing { bar.orderFrontRegardless() }
    var moves = [(SampleWindow, CGRect, CGRect)]()
    for (column, frame) in zip(strip.columns, frames) {
      let window: SampleWindow
      if let existing = windows[column.id] {
        window = existing
      } else {
        window = SampleWindow(
          contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.animationBehavior = .none
        window.title = "Scroll · \(column.id)"
        if testing {
          window.alphaValue = 0
          window.ignoresMouseEvents = true
        }
        windows[column.id] = window
      }
      let view = Landscape(column: column, active: column.id == strip.focused)
      if let host = window.contentView?.subviews.first as? NSHostingView<Landscape> {
        host.rootView = view
      } else {
        let clip = NSView()
        clip.clipsToBounds = true
        window.contentView = clip
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        clip.addSubview(host)
      }
      var destination = frame
      if edges {
        destination.origin.x = max(
          screen.frame.minX + 40 - frame.width, min(screen.frame.maxX - 40, frame.minX))
      }
      moves.append((window, window.stripFrame ?? destination, destination))
    }
    // Clip the demo at the primary display so it never covers an adjacent one.
    func draw(_ progress: CGFloat) {
      for (window, from, to) in moves {
        let x = from.minX + (to.minX - from.minX) * progress
        let width = from.width + (to.width - from.width) * progress
        let raw = CGRect(x: x.rounded(), y: to.minY, width: width.rounded(), height: to.height)
        window.stripFrame = raw
        let clipped = raw.intersection(screen.frame)
        if clipped.isEmpty {
          if window.isVisible { window.orderOut(nil) }
          continue
        }
        // Keep partially visible content at its full width as it slides.
        let content = CGRect(x: raw.minX - clipped.minX, y: 0, width: raw.width, height: raw.height)
        if window.frame != clipped { window.setFrame(clipped, display: false) }
        if let host = window.contentView?.subviews.first, host.frame != content {
          host.frame = content
        }
        if !window.isVisible { window.orderFront(nil) }
      }
    }
    let animate = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    draw(animate ? 0 : 1)
    if !testing, let id = strip.focused, let win = windows[id], win.isVisible {
      win.makeKeyAndOrderFront(nil)
    }
    if animate {
      let start = ProcessInfo.processInfo.systemUptime
      timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] tick in
        let t = min(1, (ProcessInfo.processInfo.systemUptime - start) / 0.18)
        draw(1 - pow(1 - t, 3))
        if t >= 1 {
          tick.invalidate()
          self?.timer = nil
          if let self, !self.testing, let id = self.strip.focused {
            self.windows[id]?.makeKeyAndOrderFront(nil)
          }
        }
      }
    }
  }
}
