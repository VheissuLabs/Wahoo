import AppKit
import SwiftUI

func trace(_ message: String) { print(message) }

@main enum SettingsChecks {
  @MainActor static func main() throws {
    let interactive = CommandLine.arguments.contains("--interact")
    if interactive && !AXIsProcessTrusted() {
      print("Interactive Settings tests need the test host’s Accessibility permission.")
      exit(2)
    }
    checkPreferences()
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let output =
      interactive ? nil : CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) }
    try checkOutline(output)
    checkFocus()
    let model = SettingsModel(Preferences())
    if interactive { model.preferences.outlineColor = .systemTeal }
    model.setRule = { [weak model] rule, remove in
      let name = WindowName(app: rule.app, bundle: rule.key, title: rule.title ?? "")
      model?.rules.set(remove ? nil : rule.placement, for: name, byTitle: rule.title != nil)
    }
    model.activeKeys = Hotkey.all.count
    model.checkDesktopKeys()
    let appearances: [NSAppearance.Name] = output == nil ? [.aqua] : [.aqua, .darkAqua]
    for appearance in appearances {
      for page in SettingsPage.allCases {
        let owner = SettingsWindow(model: model, page: page, rememberFrame: false)
        let window = owner.window
        window.appearance = NSAppearance(named: appearance)
        let view = window.contentView!
        window.alphaValue = 0
        window.title = "Wahoo Settings Fixture"
        window.orderBack(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.18))
        view.layoutSubtreeIfNeeded()
        precondition(view.bounds.width >= 760 && view.bounds.height >= 540)
        precondition(!window.isKeyWindow)
        if let output {
          let name =
            page.rawValue.replacingOccurrences(of: " ", with: "")
            + (appearance == .aqua ? "-light" : "-dark")
          let path = output.appendingPathComponent("\(name).png")
          let pixels = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
          view.cacheDisplay(in: view.bounds, to: pixels)
          try pixels.representation(using: .png, properties: [:])!.write(to: path)
        }
        if interactive {
          let probe = Process()
          probe.executableURL = Bundle.main.executableURL!.deletingLastPathComponent()
            .appendingPathComponent("settings-probe")
          probe.arguments = [String(getpid()), page.rawValue]
          try probe.run()
          while probe.isRunning { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
          if probe.terminationStatus != 0 {
            print("Probe failed on \(page.rawValue) with \(probe.terminationStatus)")
            exit(1)
          }
          precondition(!window.isKeyWindow)
          switch page {
          case .layout:
            precondition(model.preferences.layout == .dwindle && !model.preferences.dragToResize)
            precondition(!model.preferences.showFocusOutline && !model.preferences.showDropOutline)
            precondition(
              model.preferences.outlineRGB == nil && model.preferences.hideFocusWhenAlone)
            precondition(
              model.preferences.outlineOpacity < 100 && model.preferences.outlineOpacity > 0)
          case .rules:
            precondition(
              model.rules.entries.contains { $0.key == "com.apple.finder" && $0.placement == .tile }
            )
          case .keys:
            precondition(
              model.preferences.disabledKeys == Set(ShortcutGroup.desktop.keys.map(\.name)))
          case .general:
            precondition(model.preferences.showNumber && model.preferences.layout == .fib)
          }
        }
        window.close()
        print("\(page.rawValue) · \(appearance.rawValue) · \(view.bounds.size)")
      }
    }
    print("Settings window checks passed without taking focus")
  }

  @MainActor static func checkPreferences() {
    let suite = "local.wahoo.tests." + UUID().uuidString
    let store = UserDefaults(suiteName: suite)!
    defer { store.removePersistentDomain(forName: suite) }
    let initial = Preferences.load(from: store, arguments: [])
    precondition(initial == Preferences() && initial.layout == .fib && initial.drag == .swap)
    let prefs = SettingsModel(initial)
    prefs.preferencesChanged = { old, next in next.save(changesFrom: old, to: store) }
    precondition(initial.showFocusOutline && initial.showDropOutline && initial.outlineRGB == nil)
    precondition(!initial.hideFocusWhenAlone && initial.outlineOpacity == 100)
    prefs.preferences.hideFocusWhenAlone = true
    for value in [0, 35, 100, 67] {
      prefs.preferences.outlineOpacity = value
      precondition(Preferences.load(from: store, arguments: []) == prefs.preferences)
    }
    prefs.preferences.outlineColor = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 0.7)
    precondition(
      prefs.preferences.outlineRGB == 0x3366CC && prefs.preferences.outlineColor.alphaComponent == 1
    )
    prefs.preferences.showFocusOutline = false
    let dropOnly = Preferences.load(from: store, arguments: [])
    precondition(
      !dropOnly.showFocusOutline && dropOnly.showDropOutline && dropOnly.outlineRGB == 0x3366CC)
    prefs.preferences.showFocusOutline = true
    prefs.preferences.showDropOutline = false
    precondition(Preferences.load(from: store, arguments: []) == prefs.preferences)
    prefs.preferences.resetOutlineColor()
    precondition(store.object(forKey: "outlineRGB") == nil)
    prefs.preferences.outlineColor = .black
    precondition(Preferences.load(from: store, arguments: []).outlineRGB == 0)
    prefs.preferences.layout = .dwindle
    prefs.preferences.gap = 0
    prefs.preferences.padding = 23
    prefs.preferences.dragToResize = false
    prefs.preferences.drag = .float
    prefs.preferences.refreshDock = false
    prefs.preferences.showNumber = true
    prefs.preferences.disabledKeys = ["⌘⇧5", "⌥J"]
    precondition(Preferences.load(from: store, arguments: []) == prefs.preferences)
    var overridden = Preferences.load(from: store, arguments: ["--fib"])
    precondition(overridden.layout == .fib)
    let old = overridden
    overridden.padding = 6
    overridden.save(changesFrom: old, to: store)
    precondition(Preferences.load(from: store, arguments: []).layout == .dwindle)
    store.set(-1, forKey: "outlineRGB")
    precondition(Preferences.load(from: store, arguments: []).outlineRGB == nil)
    store.set(-20, forKey: "padding")
    store.set(101, forKey: "outlineOpacity")
    precondition(Preferences.load(from: store, arguments: []).outlineOpacity == 100)
    store.set(120, forKey: "gap")
    store.set(["not-a-key", "⌘⇧5"], forKey: "disabledKeys")
    let safe = Preferences.load(from: store, arguments: [])
    precondition(safe.padding == 8 && safe.gap == 8 && safe.disabledKeys == ["⌘⇧5"])
    let names = ShortcutGroup.allCases.flatMap(\.keys).map(\.name)
    precondition(names.count == 31 && Set(names) == Set(Hotkey.all.map(\.name)))
    print("Preferences persistence, CLI overrides, shortcut groups and invalid values passed")
  }

  @MainActor static func checkOutline(_ output: URL?) throws {
    let primary = CGRect(x: 0, y: 0, width: 1600, height: 970)
    let second = CGRect(x: -1920, y: 500, width: 1920, height: 1080)
    let offMain = CGRect(x: -1860, y: -460, width: 920, height: 810)
    precondition(
      WindowOutline.bounds(for: offMain, primaryTop: 1000, visible: [primary, second])
        == CGRect(x: -1865, y: 645, width: 930, height: 820))
    precondition(WindowOutline.bounds(for: offMain, primaryTop: 1000, visible: [primary]) == nil)
    precondition(
      WindowOutline.bounds(
        for: CGRect(x: 0, y: 30, width: 1600, height: 970),
        primaryTop: 1000, visible: [primary]) == primary)
    let overlay = WindowOutline()
    for opacity in [0, 27, 80, 100] {
      overlay.setOpacity(opacity)
      precondition(abs(overlay.alphaValue - CGFloat(opacity) / 100) < 0.005)
    }
    overlay.alphaValue = 0
    defer { overlay.close() }
    precondition(!overlay.canBecomeKey && !overlay.canBecomeMain && overlay.ignoresMouseEvents)
    precondition(!overlay.isOpaque && overlay.styleMask.contains(.nonactivatingPanel))
    let preview = DropPreview(panel: overlay)
    let queue = DispatchQueue(label: "Wahoo.tests.hover")
    let tile = CGRect(x: 150, y: 150, width: 230, height: 148)
    let start = CGPoint(x: 50, y: 120)
    let end = CGPoint(x: tile.midX, y: tile.midY)
    var pointer = DragPointer(point: end, option: false, down: true)
    var released = 0
    let color = NSColor(srgbRed: 0.81, green: 0.21, blue: 0.63, alpha: 1)
    func begin(_ behavior: DragBehavior) {
      preview.begin(
        at: start, behavior: behavior, color: color, queue: queue,
        pointer: { pointer },
        resolve: { drag in
          if drag.option && drag.end.x < 28 {
            return DropTarget(frame: tile, zone: CGRect(x: 0, y: 0, width: 28, height: 800))
          }
          return drag.behavior == .swap && tile.contains(drag.end)
            ? DropTarget(frame: tile, zone: tile) : nil
        },
        released: { _ in released += 1 })
    }
    func wait(_ condition: () -> Bool) {
      let deadline = Date(timeIntervalSinceNow: 1)
      while !condition() && Date() < deadline {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.012))
      }
      precondition(condition())
    }
    begin(.swap)
    wait { preview.highlighted?.frame == tile && overlay.isVisible }
    precondition(!overlay.isKeyWindow && !overlay.isMainWindow)
    let ring = overlay.contentView as! OutlineView
    precondition(ring.color == color && ring.bounds.size == CGSize(width: 240, height: 158))
    let pixels = ring.bitmapImageRepForCachingDisplay(in: ring.bounds)!
    ring.cacheDisplay(in: ring.bounds, to: pixels)
    let center = pixels.pixelsWide / 2
    let middle = pixels.colorAt(x: center, y: pixels.pixelsHigh / 2)!
    // colorAt returns the raw channels, which are in the bitmap's display
    // profile. Compare with the chosen color converted to that same profile.
    let border = pixels.colorAt(x: center, y: Int(3 * ring.window!.backingScaleFactor))!
    let expected = color.usingColorSpace(pixels.colorSpace)!
    precondition(middle.alphaComponent == 0)
    if let output {
      try pixels.representation(using: .png, properties: [:])!.write(
        to: output.appendingPathComponent("outline.png"))
    }
    precondition(
      border.alphaComponent > 0.98 && abs(border.redComponent - expected.redComponent) < 0.015
        && abs(border.greenComponent - expected.greenComponent) < 0.015
        && abs(border.blueComponent - expected.blueComponent) < 0.015)
    pointer = DragPointer(point: end, option: true, down: true)
    wait { !overlay.isVisible }
    pointer = DragPointer(point: end, option: false, down: true)
    wait { overlay.isVisible }
    pointer = DragPointer(point: CGPoint(x: 145, y: 230), option: false, down: true)
    wait { !overlay.isVisible }
    pointer = DragPointer(point: end, option: false, down: true)
    wait { overlay.isVisible }
    pointer = DragPointer(point: end, option: false, down: false)
    wait { !overlay.isVisible && released == 1 }
    pointer = DragPointer(point: end, option: true, down: true)
    begin(.float)
    wait { overlay.isVisible }
    preview.cancel()
    precondition(!overlay.isVisible)
    // The outline tracks the tile even while the pointer is in the margin.
    pointer = DragPointer(point: CGPoint(x: 1, y: 220), option: true, down: true)
    begin(.swap)
    wait { preview.highlighted?.frame == tile && overlay.isVisible }
    pointer = DragPointer(point: CGPoint(x: 18, y: 215), option: true, down: true)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
    precondition(overlay.isVisible)
    pointer = DragPointer(point: end, option: true, down: true)
    wait { !overlay.isVisible }
    preview.cancel()
    // Replies arriving after cancellation must never leave a stale overlay.
    queue.suspend()
    begin(.float)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
    preview.cancel()
    queue.resume()
    queue.sync {}
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    precondition(preview.highlighted == nil && !overlay.isVisible && released == 1)
    print(
      "Drop outline color, transparent center, focus, screen conversion, Option, gaps, release and cancellation passed"
    )
  }
  @MainActor static func checkFocus() {
    let overlay = WindowOutline()
    overlay.alphaValue = 0
    defer { overlay.close() }
    let a = NSWindow(
      contentRect: NSRect(x: 130, y: 120, width: 370, height: 240),
      styleMask: [.titled], backing: .buffered, defer: false)
    let b = NSWindow(
      contentRect: NSRect(x: 530, y: 150, width: 300, height: 220),
      styleMask: [.titled], backing: .buffered, defer: false)
    for window in [a, b] {
      window.isReleasedWhenClosed = false
      window.alphaValue = 0
      window.orderBack(nil)
    }
    defer {
      a.close()
      b.close()
    }
    let pid = getpid()
    let first = FocusTarget(
      ref: WindowRef(id: ID(a.windowNumber), pid: pid),
      frame: CGRect(x: 130, y: 120, width: 370, height: 240))
    let second = FocusTarget(
      ref: WindowRef(id: ID(b.windowNumber), pid: pid),
      frame: CGRect(x: 530, y: 150, width: 300, height: 220))
    let queue = DispatchQueue(label: "Wahoo.tests.focus")
    let focus = FocusIndicator(panel: overlay, queue: queue)
    let preview = DropPreview(panel: overlay)
    let color = NSColor.systemTeal
    func wait(_ ready: () -> Bool) {
      let deadline = Date(timeIntervalSinceNow: 1)
      while !ready() && Date() < deadline {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
      }
      precondition(ready())
    }
    func show(_ target: FocusTarget) {
      focus.update(color: color, front: { pid }, resolve: { _ in target })
      wait { focus.current == target && overlay.isVisible }
      precondition(overlay.level == .normal && !overlay.isKeyWindow && !overlay.isMainWindow)
      precondition(overlay.frame.size == target.frame.insetBy(dx: -5, dy: -5).size)
      precondition((overlay.contentView as! OutlineView).color == color)
    }
    show(first)
    focus.update(color: color, eligible: [second.ref], front: { pid }, resolve: { _ in first })
    wait { focus.current == nil && !overlay.isVisible }
    focus.update(
      color: color, eligible: [first.ref, second.ref], front: { pid }, resolve: { _ in first })
    wait { focus.current == first && overlay.isVisible }
    focus.update(
      color: color, eligible: [], front: { pid }, resolve: { _ in preconditionFailure() })
    precondition(focus.current == nil && !overlay.isVisible)
    show(second)
    let resized = FocusTarget(ref: second.ref, frame: second.frame.insetBy(dx: 10, dy: 16))
    show(resized)
    focus.update(color: color, front: { pid }, resolve: { _ in nil })
    wait { focus.current == nil && !overlay.isVisible }
    show(first)
    focus.update(color: color, front: { nil })
    precondition(!overlay.isVisible)
    show(first)
    // The AX call is already in progress when the drag takes the panel.
    let started = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
    focus.update(
      color: color, front: { pid },
      resolve: { _ in
        started.signal()
        _ = resume.wait(timeout: .now() + 2)
        return second
      })
    precondition(started.wait(timeout: .now() + 1) == .success)
    let from = CGPoint(x: first.frame.midX, y: first.frame.minY + 12)
    let to = CGPoint(x: second.frame.midX, y: second.frame.midY)
    var pointer = DragPointer(point: from, option: false, down: true)
    var released = false
    let drops = DispatchQueue(label: "Wahoo.tests.focus.drops")
    func begin(_ color: NSColor?) {
      preview.begin(
        at: from, behavior: .swap, color: color, queue: drops,
        pointer: { pointer }, focus: focus,
        resolve: { _ in DropTarget(frame: second.frame, zone: second.frame) },
        released: { _ in released = true })
    }
    begin(color)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04))
    precondition(focus.current == first && overlay.isVisible && preview.highlighted == nil)
    pointer = DragPointer(point: to, option: false, down: true)
    wait { preview.highlighted?.frame == second.frame && overlay.isVisible && focus.current == nil }
    resume.signal()
    queue.sync {}
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04))
    precondition(overlay.level.rawValue == Int(CGWindowLevelForKey(.draggingWindow)))
    precondition(focus.current == nil && overlay.isVisible)
    pointer = DragPointer(point: to, option: false, down: false)
    wait { released && !overlay.isVisible }
    show(second)
    pointer = DragPointer(point: to, option: false, down: true)
    begin(nil)
    wait { !overlay.isVisible && focus.current == nil }
    precondition(preview.highlighted == nil)
    preview.cancel()
    show(first)
    focus.cancel()
    precondition(!overlay.isVisible && !a.isKeyWindow && !b.isKeyWindow)
    print(
      "Focus outline switch, resize, disappearing focus, click, drop priority, stale reply and release passed"
    )
  }
}
