import AppKit
import SwiftUI

func trace(_ message: String) { print(message) }

@main enum SettingsChecks {
  // Accessibility can lose an ordinary hidden window during a Space switch.
  // Keep the probe's own fixtures available without activating them.
  @MainActor static func prepareFixture(_ window: NSWindow) {
    window.setAccessibilityTitle("Wahoo Settings Fixture")
    window.alphaValue = 0
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
  }

  // Include the system toolbar without taking focus or capturing the screen.
  @MainActor static func captureWindow(_ window: NSWindow, to path: URL) throws {
    let frame = window.contentView!.superview!
    guard let pixels = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else {
      preconditionFailure("Could not draw \(path.lastPathComponent) at \(frame.bounds.size)")
    }
    frame.cacheDisplay(in: frame.bounds, to: pixels)
    try pixels.representation(using: .png, properties: [:])!.write(to: path)
  }

  @MainActor static func main() throws {
    if CommandLine.arguments.contains("--write-reference") {
      try checkReference(write: true)
      return
    }
    try checkReference()
    let interactive = CommandLine.arguments.contains("--interact")
    if interactive && !desktopSessionAvailable() {
      print("Unlock the Mac to run the interactive Settings checks.")
      exit(2)
    }
    if interactive && !AXIsProcessTrusted() {
      print("Interactive Settings tests need the test host’s Accessibility permission.")
      exit(2)
    }
    try checkConfiguration()
    checkPreviews()
    checkDockGeometry()
    checkSpacingGeometry()
    checkShortcutGroups()
    try checkPresets()
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let output = CommandLine.arguments.dropFirst().first { $0 != "--interact" }
      .map { URL(fileURLWithPath: $0) }
    if let output {
      try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }
    try checkSidebar(output: output, interactive: interactive)
    try checkSettingsSearch(output: output, interactive: interactive)
    try checkOutline(output)
    checkFocus()
    try checkIssues(output: output, interactive: interactive)
    try checkSummary(output: output, interactive: interactive)
    try checkSetup(interactive: interactive)
    try checkWorkspaceChoice(interactive: interactive, output: output)
    try checkPanes(interactive: interactive, output: output)
    try checkTransferUI(interactive: interactive, output: output)
    if interactive { try checkRecorder() }
    let model = SettingsModel(Preferences(), readSystemMargin: { 13 })
    precondition(model.rules.entries.isEmpty)
    if interactive {
      model.preferences.outlineColor = .systemTeal
      model.rules.set(
        .float, for: WindowName(app: "Finder", bundle: "com.apple.finder", title: ""),
        byTitle: false)
    }
    model.setRule = { [weak model] rule, remove in
      model?.rules.update(rule, remove: remove)
    }
    model.activeKeys = model.preferences.enabledKeys.count
    model.desktopNumbers = [1, 2, 5]
    model.desktopKeys = [1, 3, 4, 6, 7, 8, 9]
    precondition(model.missingDesktopKeys == [2, 5])
    var retries = 0
    model.retry = { retries += 1 }
    model.checkDesktopKeys()
    let appearances: [NSAppearance.Name] =
      output == nil || interactive ? [.aqua] : [.aqua, .darkAqua]
    for appearance in appearances {
      model.layoutDesktops = [1, 2, 3, 4]
      if output != nil { app.appearance = NSAppearance(named: appearance) }
      for page in SettingsPage.allCases {
        let owner = SettingsWindow(model: model, page: page, defaults: nil)
        let window = owner.window
        if output != nil && !interactive {
          if page == .layout || page == .appearance {
            window.setContentSize(NSSize(width: 824, height: 790))
          }
          if page == .keys { window.setContentSize(NSSize(width: 824, height: 700)) }
        }
        window.appearance = NSAppearance(named: appearance)
        let view = window.contentView!
        prepareFixture(window)
        window.orderBack(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.18))
        view.layoutSubtreeIfNeeded()
        let minimum = NSSize(width: 760, height: 540)
        precondition(window.minSize == minimum, "Lost the minimum size on \(page.rawValue)")
        precondition(view.bounds.width >= 760 && view.bounds.height >= 540)
        precondition(!window.isKeyWindow)
        func capture(_ base: String) throws {
          guard let output else { return }
          let name = base + (appearance == .aqua ? "-light" : "-dark")
          let path = output.appendingPathComponent("\(name).png")
          view.layoutSubtreeIfNeeded()
          precondition(
            window.minSize == minimum && view.bounds.width >= minimum.width
              && view.bounds.height >= minimum.height,
            "Invalid bounds for \(name) after resize")
          try captureWindow(window, to: path)
        }
        try capture(page.rawValue.replacingOccurrences(of: " ", with: ""))
        if page == .appearance && output != nil {
          let original = model.preferences
          model.preferences.edgePadding = EdgePadding(
            top: 36, right: 16, bottom: 22, left: 12, unit: .pixels)
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Appearance-edges")
          model.preferences.spacingMode = .macOS
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Appearance-system")
          model.preferences.spacingEnabled = false
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Appearance-off")
          model.preferences.spacingMode = .custom
          model.preferences.spacingEnabled = true
          model.preferences = original
        }
        if page == .layout && output != nil {
          let beforePreviews = model.preferences
          // An offscreen window can draw halfway through the direction change
          // even after its normal animation duration. Capture the final layout.
          var snapshot = Transaction(animation: nil)
          snapshot.disablesAnimations = true
          withTransaction(snapshot) { model.preferences.pinwheelDirection = .mirrored }
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Layout-mirrored")
          withTransaction(snapshot) { model.preferences.layout = .dwindle }
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Layout-dwindle")
          withTransaction(snapshot) {
            model.preferences.layout = .pinwheel
            model.preferences.pinwheelDirection = .clockwise
          }
          let split = owner.split
          split.setPosition(360, ofDividerAt: 0)
          model.preferences.outlineColor = .systemTeal
          model.preferences.desktopLayouts = [1: .tall, 2: .wide]
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Layout-tight")
          model.preferences.edgePadding = nil
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Layout-tight-uniform")
          model.preferences.desktopLayouts = [:]
          model.preferences.resetOutlineColor()
          model.preferences.edgePadding = EdgePadding(
            top: 36, right: 16, bottom: 22, left: 12, unit: .pixels)
          split.setPosition(SettingsSplitView.defaultWidth, ofDividerAt: 0)
          window.setContentSize(minimum)
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          try capture("Layout-compact")
          model.preferences = beforePreviews
          window.setContentSize(NSSize(width: 824, height: 664))
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
        }
        if !interactive && (output == nil || page != .layout) {
          // Run the resize regression during make test too. A hosting view
          // can drop the minimum on a later layout pass after first display.
          window.setContentSize(minimum)
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          precondition(window.minSize == minimum && view.bounds.size == minimum)
          let split = owner.split
          split.setPosition(360, ofDividerAt: 0)
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
          precondition(split.arrangedSubviews[1].frame.width == 528)
          try capture(page.rawValue.replacingOccurrences(of: " ", with: "") + "-compact")
        }
        if interactive {
          if page == .layout {
            let original = model.preferences
            for layout in TileLayout.allCases {
              try runProbe("DesktopLayout." + layout.rawValue)
              precondition(
                model.preferences.desktopLayouts == [3: layout]
                  && model.preferences.layout == .pinwheel)
            }
            try runProbe("LayoutDefaults")
            precondition(model.preferences.desktopLayouts.isEmpty)
            try runProbe("Mirrored")
            precondition(model.preferences.pinwheelDirection == .mirrored)
            precondition(model.preferences.layout == original.layout)
            model.preferences.desktopLayouts = [3: .pinwheel]
            let withOverride = model.preferences
            try runProbe("DirectionOverride")
            precondition(model.preferences == withOverride)
            model.preferences.desktopLayouts = original.desktopLayouts
            try runProbe("Clockwise")
            precondition(model.preferences == original)
            print("Both Pinwheel direction controls changed only the corner order")
            try runProbe("Preview")
            precondition(model.preferences == original)
          }
          if page == .appearance {
            let original = model.preferences
            model.preferences.gap = 19
            try runProbe("Edges")
            let edges = EdgePadding(top: 9, right: 10, bottom: 11, left: 12, unit: .pixels)
            precondition(model.preferences.edgePadding == edges && model.preferences.gap == 19)
            try capture("Appearance-edges-live")
            let custom = model.preferences
            try runProbe("SpacingOff")
            precondition(model.spacing == .uniform(0))
            try runProbe("SpacingOn")
            precondition(model.preferences == custom)
            try runProbe("MatchMac")
            precondition(model.spacing == .uniform(13))
            try runProbe("SpacingOff")
            precondition(model.spacing == .uniform(0) && model.preferences.spacingMode == .macOS)
            try runProbe("SpacingOn")
            precondition(model.spacing == .uniform(13))
            try runProbe("CustomSpacing")
            precondition(model.preferences == custom)
            precondition(model.spacing == WindowSpacing(gap: 19, padding: edges))
            print("Spacing switch, macOS margins and restoration of per-edge pixels passed")
            try runProbe("Shared")
            precondition(model.preferences.edgePadding == nil && model.preferences.padding == 8)
            try runProbe("PerEdge")
            precondition(model.preferences.edgePadding == edges)
            try runProbe("ResetSpacing")
            precondition(model.preferences == original)
            print(
              "Preview slider from 1 to 10, all four pixel controls, shared spacing and reset passed"
            )
          }
          try runProbe(page.rawValue)
          precondition(!window.isKeyWindow)
          switch page {
          case .layout:
            precondition(model.preferences.layout == .dwindle)
            print("Pinwheel direction visibility and Mirrored selection restoration passed")
          case .general:
            precondition(model.preferences.showNumber && model.preferences.layout == .pinwheel)
            precondition(!model.preferences.dragToResize)
            precondition(
              model.preferences.dragToMaximize && model.preferences.doubleClickToMaximize)
          case .appearance:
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
              model.preferences.disabledKeys == Set((1...9).map { "desktop.\($0)" }))
          case .raycast:
            precondition(model.preferences.raycastCommands)
            precondition(
              model.preferences.disabledKeys == Set((1...9).map { "desktop.\($0)" }))
          case .setup:
            precondition(retries == 1)
          }
        }
        window.close()
        print("\(page.rawValue) · \(appearance.rawValue) · \(view.bounds.size)")
      }
    }
    print("Settings window checks passed without taking focus")
  }

  @MainActor static func checkSidebar(output: URL?, interactive: Bool) throws {
    let suite = "wahoo.tests.sidebar." + UUID().uuidString
    let store = UserDefaults(suiteName: suite)!
    defer { store.removePersistentDomain(forName: suite) }
    let model = SettingsModel()
    model.activeKeys = model.preferences.enabledKeys.count
    var changes = 0
    model.preferencesChanged = { _, _ in changes += 1 }
    let owner = SettingsWindow(model: model, page: .keys, defaults: store)
    let window = owner.window
    let navigation = owner.navigation
    let split = owner.split
    let sidebar = split.arrangedSubviews[0]
    let detail = split.arrangedSubviews[1]
    let key = SettingsSplitView.widthKey
    prepareFixture(window)
    window.orderBack(nil)
    defer { window.close() }
    func settle() {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
      split.layoutSubtreeIfNeeded()
      precondition(!window.isKeyWindow && window.minSize == NSSize(width: 760, height: 540))
      precondition((0...split.dividerThickness).contains(detail.frame.minX - sidebar.frame.maxX))
      precondition(detail.frame.width >= 528 && detail.frame.maxX == split.bounds.width)
    }
    func capture(_ name: String) throws {
      guard let output, !interactive else { return }
      for style in [NSAppearance.Name.aqua, .darkAqua] {
        window.appearance = NSAppearance(named: style)
        settle()
        let name = name + (style == .aqua ? "-light.png" : "-dark.png")
        try captureWindow(window, to: output.appendingPathComponent(name))
      }
    }
    let now = ProcessInfo.processInfo.systemUptime
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ delay: Double, count: Int = 1) -> NSEvent
    {
      NSEvent.mouseEvent(
        with: type, location: NSPoint(x: x, y: 208), modifierFlags: [],
        timestamp: now + delay, windowNumber: window.windowNumber, context: nil, eventNumber: 1,
        clickCount: count, pressure: 1)!
    }
    settle()
    if #available(macOS 26.0, *) {
      let close = window.standardWindowButton(.closeButton)!
      let frame = split.convert(close.bounds, from: close)
      precondition(frame.minX > 7 && frame.maxX < sidebar.frame.width)
      precondition(window.toolbarStyle == .unified && window.toolbar != nil)
    }
    precondition(sidebar.frame.width == 196 && store.object(forKey: key) == nil)
    for x: CGFloat in [192, 196, 200] {
      precondition(split.hitTest(NSPoint(x: x, y: 208)) === split)
    }
    precondition(split.hitTest(NSPoint(x: 182, y: 208)) !== split)
    if interactive {
      // Events stay in this fixture's app queue. Never move the actual pointer.
      NSApp.postEvent(mouse(.leftMouseDragged, 274, 0.04), atStart: false)
      NSApp.postEvent(mouse(.leftMouseUp, 274, 0.06), atStart: false)
      split.mouseDown(with: mouse(.leftMouseDown, 196, 0))
    } else {
      split.setPosition(274, ofDividerAt: 0)
    }
    settle()
    // AppKit centers its divider on the pointer, which can leave a half point at 2x.
    let chosen = sidebar.frame.width
    precondition(abs(chosen - 274) <= split.dividerThickness)
    precondition(store.double(forKey: key) == chosen)
    let reopened = SettingsWindow(model: model, defaults: store)
    precondition(
      reopened.split.arrangedSubviews[0].frame.width == chosen)
    reopened.window.close()
    if output != nil && !interactive {
      window.setContentSize(NSSize(width: 1360, height: 1010))
      settle()
      try capture("Shortcuts-wide")
    }
    navigation.show(.keys, target: .shortcut(.focus))
    settle()
    navigation.jump = nil
    window.setContentSize(NSSize(width: 940, height: 730))
    settle()
    try capture("Shortcuts-paired")
    navigation.field.stringValue = "option+left"
    navigation.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    window.setContentSize(NSSize(width: 760, height: 540))
    settle()
    precondition(detail.frame.width == 528 && store.double(forKey: key) == chosen)
    precondition(navigation.results.first?.id == .shortcut(.focus))
    navigation.cancel()
    try capture("Shortcuts-tight")
    window.setContentSize(NSSize(width: 980, height: 680))
    settle()
    precondition(sidebar.frame.width == chosen && navigation.page == .keys)
    navigation.show(.rules)
    settle()
    try capture("Sidebar-wide")
    split.setPosition(900, ofDividerAt: 0)
    settle()
    precondition(sidebar.frame.width == 360)
    split.setPosition(10, ofDividerAt: 0)
    settle()
    precondition(sidebar.frame.width == 176)
    try capture("Sidebar-narrow")
    split.mouseDown(with: mouse(.leftMouseDown, 176, 0.1, count: 2))
    settle()
    precondition(sidebar.frame.width == 196 && store.object(forKey: key) == nil)
    precondition(changes == 0)
    if output != nil && !interactive {
      // Exercise the narrowest detail pane with long key names and a conflict.
      // This fixture has no shortcut registration or settings file.
      model.preferencesChanged = nil
      var prefs = Preferences()
      for (index, key) in ShortcutGroup.move.actions.enumerated() {
        prefs.bind(key.secondary, to: KeyChord("ctrl+option+shift+cmd+f\(index + 1)"))
      }
      let secondary = ShortcutGroup.move.actions[0].secondary
      let longKey = KeyChord("ctrl+option+shift+cmd+forwardDelete")!
      prefs.bind(secondary, to: longKey)
      model.preferences = prefs
      model.conflicts = [longKey.label]
      model.activeKeys = prefs.enabledKeys.count - 1
      window.setContentSize(NSSize(width: 760, height: 800))
      split.setPosition(360, ofDividerAt: 0)
      navigation.show(.keys, target: .shortcut(.move))
      settle()
      navigation.jump = nil
      settle()
      try capture("Shortcuts-long")
    }
    print(
      "Sidebar resize, minimum content width, saved width, independent search and double-click reset passed"
    )
  }

  @MainActor static func checkSettingsSearch(output: URL?, interactive: Bool) throws {
    let model = SettingsModel()
    var changes = 0
    model.preferencesChanged = { _, _ in changes += 1 }
    model.activeKeys = model.preferences.enabledKeys.count
    let owner = SettingsWindow(model: model, page: .general, defaults: nil)
    let nav = owner.navigation
    let window = owner.window
    let field = nav.field
    let editor = NSTextView()
    let view = window.contentView!
    prepareFixture(window)
    window.setContentSize(NSSize(width: 760, height: 540))
    window.orderBack(nil)
    defer { window.close() }
    func settle() {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.14))
      view.layoutSubtreeIfNeeded()
    }
    func type(_ query: String) {
      field.stringValue = query
      nav.controlTextDidChange(
        Notification(name: NSControl.textDidChangeNotification, object: field))
    }
    func send(_ command: Selector) {
      precondition(nav.control(field, textView: editor, doCommandBy: command))
    }
    func capture(_ name: String) throws {
      guard let output, !interactive else { return }
      for style in [NSAppearance.Name.aqua, .darkAqua] {
        window.appearance = NSAppearance(named: style)
        settle()
        let file = name + (style == .aqua ? "-light.png" : "-dark.png")
        try captureWindow(window, to: output.appendingPathComponent(file))
      }
    }
    settle()
    precondition(!nav.canGoBack && !nav.canGoForward && window.title == "General")
    nav.show(.rules)
    nav.show(.rules)
    settle()
    precondition(window.title == "Window Rules" && nav.canGoBack && !nav.canGoForward)
    if interactive { try runProbe("Back") } else { nav.back() }
    settle()
    precondition(nav.page == .general && !nav.canGoBack && nav.canGoForward)
    type("window")
    settle()
    precondition(window.title == "Search Results" && nav.canGoBack && !nav.canGoForward)
    if interactive { try runProbe("Back") } else { nav.back() }
    settle()
    precondition(window.title == "General" && !nav.searching && field.stringValue.isEmpty)
    if interactive { try runProbe("Forward") } else { nav.forward() }
    settle()
    precondition(nav.page == .rules && !nav.canGoForward)
    nav.back()
    nav.show(.keys)
    precondition(!nav.canGoForward)
    nav.back()
    settle()
    precondition(nav.page == .general && changes == 0)
    print("Native toolbar, page history, search cancellation and branching passed")
    // Exercise the native field editor locally without a key window,
    // synthetic events, or changing the foreground app.
    precondition(window.makeFirstResponder(field) && !window.isKeyWindow)
    if let input = field.currentEditor() as? NSTextView {
      input.insertText("spacing", replacementRange: input.selectedRange())
      settle()
      precondition(nav.query == "spacing" && nav.results.first?.id == .spacing)
      input.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
      settle()
      precondition(!nav.searching && field.stringValue.isEmpty && !window.isKeyWindow)
      print("Native search field editing and Escape passed")
    }
    for (query, target) in [
      ("edgePadding", SettingsTarget.spacing), ("  pAdDinG  ", .spacing),
      ("match macOS", .spacing), ("no gaps", .spacing), ("tiled windows have margins", .spacing),
      ("appearance opacity", .outlines), ("outlineColor", .outlines), ("mouse", .mouse),
      ("drag to maximize", .mouse), ("double-click title bar", .mouse),
      ("mirror", .layouts), ("tall", .primary), ("desktopLayouts", .desktops),
      ("import", .configuration), ("bottom left", .shortcut(.stack)),
      ("ctrl+option+shift+h", .shortcut(.stack)), ("⌃⇧7", .shortcut(.move)),
      ("ctrl+shift+5", .shortcut(.move)), ("ctrl+5", .missionControl), ("classic", .presets),
      ("undoLayout", .shortcut(.changes)), ("desktop 7", .shortcut(.desktop)),
      ("script directory", .scripts), ("script folders", .scripts),
      ("workspaceMemory", .memory), ("restore positions", .memory), ("return and follow", .memory),
      ("diagnostics", .access), ("brew", .updates),
    ] {
      type(query)
      precondition(nav.results.first?.id == target, "Unexpected match for \(query)")
    }
    type("quick actions")
    precondition(nav.results.map(\.id) == [.shortcut(.toggle), .shortcut(.app)])
    precondition(nav.results.map(\.title) == ["Toggle floating", "Open Settings"])
    precondition(nav.results.map(\.subtitle) == ["Shortcuts · ⌥⇧Space", "Shortcuts · Unassigned"])
    type("Wahoo Settings")
    precondition(nav.results.contains { $0.id == .shortcut(.app) && $0.title == "Open Settings" })
    type("bottom left")
    precondition(nav.results.first?.subtitle.contains("Bottom left") == true)
    type("arrow.left")
    precondition(nav.results.first?.subtitle.contains("⌥←") == true)
    type("second.swap.left")
    precondition(nav.results.first?.id == .shortcut(.swap))
    type("option+shift+left")
    precondition(nav.results.isEmpty)
    type("shift+option+ctrl+h")
    precondition(nav.results.map(\.id) == [.shortcut(.stack)])
    type("Raycast stack window at bottom left")
    precondition(nav.results.map(\.id) == [.command("stack.left")])
    let commandIDs = CommandGroup.allCases.flatMap(\.actions).map(\.id)
    precondition(commandIDs.sorted() == RaycastAction.all.map(\.id).sorted())
    for command in RaycastAction.all {
      let results = SettingsResult.matching(
        "Raycast " + command.title, preferences: model.preferences)
      precondition(results.first?.id == .command(command.id), "Missing command \(command.title)")
    }
    let config = try JSONSerialization.jsonObject(with: Configuration().encoded()) as! [String: Any]
    for field in Array(config.keys) + [
      "desktopLayouts", "edgePadding", "pinwheelDirection", "scrollStyle", "primaryPanes",
      "spacingMode",
      "spacingEnabled",
    ] {
      let results = SettingsResult.matching(field, preferences: model.preferences)
      precondition(!results.isEmpty, "Missing setting \(field)")
    }
    print("All Raycast command titles and configuration fields are searchable")
    let special = Hotkey.all.first { $0.id == "stack.left" }!
    var preferences = Preferences()
    preferences.bind(special, to: KeyChord("cmd+ctrl+f7"))
    precondition(
      SettingsResult.matching("ctrl+cmd+f7", preferences: preferences).first?.id
        == .shortcut(.stack))
    precondition(SettingsResult.matching("⌃⌥⇧H", preferences: preferences).isEmpty)
    preferences.bind(special.secondary, to: KeyChord("ctrl+option+shift+left"))
    let pair = SettingsResult.matching("bottom left", preferences: preferences)
    precondition(
      pair.first?.subtitle.contains("⌃⌥⇧←") == true && pair.first?.subtitle.contains("⌃⌘F7") == true
    )
    precondition(
      SettingsResult.matching("shift+ctrl+option+left", preferences: preferences).first?.id
        == .shortcut(.stack))
    for key in Hotkey.all {
      precondition(
        SettingsResult.matching(key.id, preferences: preferences).contains {
          $0.id == .shortcut(ShortcutGroup(key))
        })
    }
    type("   ")
    precondition(!nav.searching)
    type("no-such-setting")
    send(#selector(NSResponder.moveDown(_:)))
    send(#selector(NSResponder.insertNewline(_:)))
    precondition(nav.results.isEmpty && nav.page == .general && nav.searching)
    try capture("Search-empty")
    type("window")
    settle()
    precondition(nav.results.count > 2)
    send(#selector(NSResponder.moveDown(_:)))
    precondition(nav.selected == 1)
    try capture("Search")
    send(#selector(NSResponder.moveUp(_:)))
    precondition(nav.selected == 0)
    send(#selector(NSResponder.cancelOperation(_:)))
    precondition(!nav.searching && nav.page == .general && field.stringValue.isEmpty)
    type("outline opacity")
    send(#selector(NSResponder.insertNewline(_:)))
    settle()
    precondition(!nav.searching && nav.page == .appearance && nav.jump?.target == .outlines)
    try capture("Search-outlines")
    type("Match macOS")
    send(#selector(NSResponder.insertNewline(_:)))
    settle()
    precondition(nav.page == .appearance && nav.jump?.target == .spacing)
    try capture("Search-spacing")
    type("bottom left")
    settle()
    try capture("Search-corner")
    if interactive {
      try runProbe("SearchStack")
    } else {
      send(#selector(NSResponder.insertNewline(_:)))
    }
    settle()
    precondition(nav.page == .keys && !nav.searching && nav.jump?.target == .shortcut(.stack))
    try capture("Search-stack")
    type("maximize")
    send(#selector(NSResponder.insertNewline(_:)))
    settle()
    precondition(nav.jump?.target == .shortcut(.changes))
    if interactive { try runProbe("SearchMaximize") }
    try capture("Search-maximize")
    type("Raycast stack window at bottom left")
    send(#selector(NSResponder.insertNewline(_:)))
    settle()
    precondition(nav.page == .raycast && nav.jump?.target == .command("stack.left"))
    try capture("Search-command")
    if interactive { try runProbe("SearchRaycast") }
    precondition(!window.isKeyWindow && changes == 0)
    precondition(model.preferences == Preferences())
    if output != nil && !interactive {
      model.preferences.showFocusOutline = false
      model.preferences.outlineColor = .systemTeal
      model.preferences.outlineOpacity = 65
      nav.show(.appearance, target: .outlines)
      try capture("Outlines-drop")
      model.preferences.showDropOutline = false
      try capture("Outlines-hidden")
    }
    print(
      "Settings search, navigation, shortcut lookup and cancellation passed without editing preferences"
    )
  }

  @MainActor static func checkDockGeometry() {
    let screen = CGRect(x: 0, y: 0, width: 3200, height: 1800)
    let visible = CGRect(x: 64, y: 0, width: 3136, height: 1770)
    let expected = CGRect(x: 0, y: 0, width: 3200, height: 1770)
    let zero = NSEdgeInsets()
    let restored = AutoHiddenDock.left.reclaim(in: visible, screen: screen, safe: zero)
    precondition(restored == expected)
    precondition(AutoHiddenDock.left.reclaim(in: restored, screen: screen, safe: zero) == restored)
    precondition(AutoHiddenDock.right.reclaim(in: visible, screen: screen, safe: zero) == visible)
    precondition(AutoHiddenDock.bottom.reclaim(in: visible, screen: screen, safe: zero) == visible)
    let other = CGRect(x: -1600, y: -200, width: 1600, height: 1000)
    let inset = CGRect(x: -1590, y: -140, width: 1530, height: 910)
    let safe = NSEdgeInsets(top: 30, left: 10, bottom: 12, right: 4)
    precondition(AutoHiddenDock.left.reclaim(in: inset, screen: other, safe: safe) == inset)
    precondition(
      AutoHiddenDock.right.reclaim(in: inset, screen: other, safe: safe)
        == CGRect(x: -1590, y: -140, width: 1586, height: 910))
    precondition(
      AutoHiddenDock.bottom.reclaim(in: inset, screen: other, safe: safe)
        == CGRect(x: -1590, y: -188, width: 1530, height: 958))
    for display in NSScreen.screens {
      precondition(display.workArea(dock: nil) == display.visibleFrame)
    }
    print("Hidden Dock edges, safe insets, menu bar and visible Dock geometry passed")
  }

  // Apply each change to the same two tiles and a floating window, keeping
  // the menu bar outside the usable screen just as Region.screens does.
  @MainActor static func checkSpacingGeometry() {
    let board = BoardKey(display: "Test", space: 42)
    let screen = CGRect(x: 0, y: 30, width: 1600, height: 1000)
    let windows = ["Editor", "Browser", "Messages"].enumerated().map { index, app in
      TileWindow(
        id: ID(index + 1), pid: 123, name: WindowName(app: app, bundle: "", title: ""),
        board: board, frame: CGRect(x: 160, y: 130, width: 600, height: 450),
        resizable: true, visible: true)
    }
    var prefs = Preferences()
    prefs.gap = 16
    prefs.edgePadding = EdgePadding(top: 10, right: 6, bottom: 12, left: 8, unit: .pixels)
    func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
      let horizontal = max(a.minX, b.minX) - min(a.maxX, b.maxX)
      let vertical = max(a.minY, b.minY) - min(a.maxY, b.maxY)
      return max(horizontal, vertical)
    }
    for (layout, direction) in TileLayout.tilingLayouts.map({ ($0, PinwheelDirection.clockwise) })
      + [(.pinwheel, .mirrored)]
    {
      var scene = TileSnapshot(
        areas: [:], windows: windows, owners: [1: 123, 2: 123, 3: 123], focused: 1)
      scene.displays[board.display] = screen
      var engine = TileEngine(layout: layout, pinwheelDirection: direction)
      engine.rules.set(.float, for: windows[2].name, byTitle: false)
      prefs.layout = layout
      prefs.pinwheelDirection = direction
      func apply(
        _ enabled: Bool, _ mode: SpacingMode, _ amount: Int,
        expected area: CGRect, gap: CGFloat
      ) {
        prefs.spacingEnabled = enabled
        prefs.spacingMode = mode
        let spacing = prefs.resolvedSpacing(systemMargin: amount)
        scene.areas[board] = spacing.padding.inset(
          screen, pointsPerPixel: CGSize(width: 0.5, height: 0.5))
        engine.gap = spacing.gap
        let changes = engine.arrange(scene)
        precondition(changes[3] == nil && engine.targets.count == 2)
        let a = engine.targets[1]!
        let b = engine.targets[2]!
        precondition(a.union(b) == area && distance(a, b) == gap)
        for index in scene.windows.indices {
          if let frame = changes[scene.windows[index].id] { scene.windows[index].frame = frame }
        }
        precondition(engine.arrange(scene).isEmpty)
        let preview = LayoutPreview.frames(
          layout, count: 2, prefs: prefs, spacing: spacing,
          size: screen.size, displayScale: 2)
        let first = preview[1]!
        let second = preview[2]!
        precondition(distance(first, second) == 2 * gap)
        if gap == 0 {
          precondition(first.union(second) == CGRect(origin: .zero, size: screen.size))
        }
      }
      let custom = CGRect(x: 4, y: 35, width: 1593, height: 989)
      apply(true, .custom, 13, expected: custom, gap: 16)
      // A spacing change must keep a manual swap, even in mirrored Pinwheel.
      let original = engine.targets
      engine.swap(scene.windows[0], with: 2)
      apply(true, .custom, 13, expected: custom, gap: 16)
      precondition(engine.targets[1] == original[2] && engine.targets[2] == original[1])
      apply(false, .custom, 13, expected: screen, gap: 0)
      apply(true, .macOS, 13, expected: screen.insetBy(dx: 13, dy: 13), gap: 13)
      apply(true, .macOS, 0, expected: screen, gap: 0)
      apply(true, .custom, 0, expected: custom, gap: 16)
      precondition(engine.targets[1] == original[2] && engine.targets[2] == original[1])
      let largest = LayoutPreview.frames(
        layout, count: 10, prefs: prefs, spacing: .uniform(EdgePadding.range.upperBound),
        size: CGSize(width: 224, height: LayoutPreview.height(layout, count: 10)), displayScale: 2)
      precondition(
        largest.count == 10, "Missing preview tiles at maximum system spacing in \(layout)")
    }
    print("All six layouts preserved swaps and floating windows across spacing changes")
  }

  @MainActor static func checkPreviews() {
    var prefs = Preferences()
    let asymmetric = EdgePadding(top: 0, right: 7, bottom: 80, left: 26, unit: .pixels)
    for (layout, direction) in TileLayout.tilingLayouts.map({ ($0, PinwheelDirection.clockwise) })
      + [(.pinwheel, .mirrored)]
    {
      prefs.pinwheelDirection = direction
      for edges in [nil, .uniform(0), .uniform(80), asymmetric] {
        prefs.edgePadding = edges
        for gap in [0, 8, 40] {
          prefs.gap = gap
          for scale: CGFloat in [1, 2] {
            for count in 1...10 {
              let size = CGSize(
                width: count <= 4 ? 78 : layout.pane() == nil ? 224 : 142,
                height: LayoutPreview.height(layout, count: count))
              let frames = LayoutPreview.frames(
                layout, count: count, prefs: prefs, spacing: prefs.resolvedSpacing(), size: size,
                displayScale: scale)
              precondition(frames.count == count, "Missing preview tile in \(layout) at \(count)")
              if layout == .pinwheel && count == 4 {
                precondition(frames[1]!.minX == frames[4]!.minX)
                precondition(frames[1]!.minY == frames[2]!.minY)
                precondition((frames[1]!.minX < frames[2]!.minX) == (direction == .clockwise))
              }
              for id in 1...count {
                let rect = frames[ID(id)]!
                let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -0.01, dy: -0.01)
                if layout == .scroll && count > 2 {
                  precondition(!rect.isEmpty && rect.minY >= 0 && rect.maxY <= bounds.maxY)
                  if id == 3 { precondition(rect.minX < size.width && rect.maxX > size.width) }
                } else {
                  precondition(!rect.isEmpty && bounds.contains(rect))
                }
                if edges == nil && gap == 8 { precondition(rect.height >= 16) }
                precondition(
                  frames.allSatisfy { other, tile in
                    other == ID(id) || !rect.insetBy(dx: 0.01, dy: 0.01).intersects(tile)
                  })
              }
            }
          }
        }
      }
    }
    print(
      "All layout previews for 1–10 tiles, both display scales and maximum spacing passed"
    )
  }

  @MainActor static func checkPanes(interactive: Bool, output: URL?) throws {
    let model = SettingsModel()
    var changes = 0
    model.preferencesChanged = { _, _ in changes += 1 }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 564, height: 540), styleMask: [.titled],
      backing: .buffered, defer: false)
    prepareFixture(window)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    func render<Sheet: View>(_ sheet: Sheet, as name: String) throws {
      let view = NSHostingView(rootView: sheet.background(Color(nsColor: .windowBackgroundColor)))
      window.contentView = view
      window.setContentSize(view.fittingSize)
      window.orderBack(nil)
      for style in [NSAppearance.Name.aqua, .darkAqua] {
        window.appearance = NSAppearance(named: style)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.18))
        if let output, !interactive {
          let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
          view.cacheDisplay(in: view.bounds, to: image)
          let file = name + (style == .aqua ? "-light.png" : "-dark.png")
          try image.representation(using: .png, properties: [:])!.write(
            to: output.appendingPathComponent(file))
        }
      }
    }
    let names = interactive ? ["Cancel", "Apply", "Reset"] : ["Preview"]
    for name in names {
      var dismissed = false
      try render(PrimaryPaneSettings(model: model) { dismissed = true }, as: "Panes")
      if interactive {
        try runProbe("Panes" + name)
        precondition(dismissed && !window.isKeyWindow && model.preferences.layout == .pinwheel)
        switch name {
        case "Apply":
          precondition(
            changes == 1
              && model.preferences.primaryPanes == [
                .tall: PrimaryPane(position: .right, percent: 61),
                .wide: PrimaryPane(position: .bottom, percent: 59),
                .centered: PrimaryPane(position: .center, percent: 51),
              ])
        default:
          precondition(changes == (name == "Cancel" ? 0 : 2) && model.preferences == Preferences())
        }
      }
    }
    if output != nil && !interactive {
      model.layoutDesktops = [1, 2, 3, 4]
      model.preferences.desktopLayouts = [2: .float, 3: .pinwheel, 4: .scroll]
      try render(
        Form { DesktopLayoutSettings(model: model) }.formStyle(.grouped).frame(
          width: 528, height: 282), as: "Desktops")
      try render(PresetPreview(model: model, preset: .vim) {}, as: "Shortcut-preset")
      for group in ShortcutGroup.quick {
        let key = group.actions[0]
        try render(
          ShortcutRecorder(model: model, key: key, available: { _ in true }) {},
          as: "Shortcut-recorder-" + key.id)
      }
    }
    if interactive { print("Primary pane edits, cancel, single apply and reset passed") }
  }

  @MainActor static func runProbe(_ page: String) throws {
    guard desktopSessionAvailable() else {
      print("Desktop unavailable before \(page). Unlock the Mac and rerun the Settings checks.")
      exit(2)
    }
    let probe = Process()
    probe.executableURL = Bundle.main.executableURL!.deletingLastPathComponent()
      .appendingPathComponent("settings-probe")
    probe.arguments = [String(getpid()), page]
    try probe.run()
    while probe.isRunning { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
    if probe.terminationStatus != 0 {
      if !desktopSessionAvailable() {
        print(
          "Desktop became unavailable during \(page). Unlock the Mac and rerun the Settings checks."
        )
        exit(2)
      }
      print("Probe failed on \(page) with \(probe.terminationStatus)")
      exit(1)
    }
  }

  // Exercise the actual controls with fake callbacks, without opening System
  // Settings, displaying a popover over other apps, or editing a real config.
  @MainActor static func checkIssues(output: URL?, interactive: Bool) throws {
    let model = SettingsModel()
    precondition(model.issue == nil)
    model.needsAccess = true
    model.rulesReadable = false
    model.configError = "Use 0–100 for outlineOpacity."
    model.waitingDesktops = [.init(number: 3, apps: ["Editor"])]
    var requests = 0
    var reloads = 0
    var retries = 0
    model.requestAccess = { requests += 1 }
    model.reloadConfig = { reloads += 1 }
    model.checkLayout = { retries += 1 }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 410, height: 370),
      styleMask: [.titled], backing: .buffered, defer: false)
    prepareFixture(window)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    let view = NSHostingView(rootView: AnyView(EmptyView()))
    window.contentView = view
    window.orderBack(nil)
    defer { window.close() }
    for issue in [SettingsModel.Issue.accessibility, .configuration, .overview, .layout] {
      precondition(model.issue == issue)
      model.showingIssue = false
      view.rootView = AnyView(
        VStack {
          IssueButton(issue: issue) { model.showingIssue = true }.frame(width: 160)
          IssueDetails(model: model, appURL: URL(fileURLWithPath: "/Applications/Wahoo.app"))
        }.padding(10).background(Color(nsColor: .windowBackgroundColor)))
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.16))
      if let output {
        view.layoutSubtreeIfNeeded()
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: image)
        try image.representation(using: .png, properties: [:])!.write(
          to: output.appendingPathComponent("\(issue)-help.png"))
      }
      if interactive {
        try runProbe("Issue")
        precondition(model.showingIssue)
        switch issue {
        case .accessibility: try runProbe("Access")
        case .configuration: try runProbe("Reload")
        case .overview: break
        case .layout: try runProbe("CheckLayout")
        }
        precondition(requests == 1 && reloads == (issue == .accessibility ? 0 : 1))
        precondition(retries == (issue == .layout ? 1 : 0))
        precondition(!window.isKeyWindow)
      }
      model.needsAccess = false
      if issue == .configuration {
        model.rulesReadable = true
        precondition(model.issue == .configuration)
        model.configError = nil
        let overview = Tiler.ScanReport.overview
        for second in 0..<30 { model.recordScan(overview, now: Double(second)) }
        precondition(model.issue == .layout)
        model.recordScan(overview, now: 30)
        precondition(model.issue == .overview)
        model.recordScan(overview, now: 50)
        precondition(model.issue == .layout)
        for second in 51...80 { model.recordScan(overview, now: Double(second)) }
      } else if issue == .overview {
        model.recordScan(.noDesktop, now: 81)
        precondition(!model.prolongedOverview)
      }
    }
    model.paused = true
    precondition(model.issue == nil)
    model.paused = false
    precondition(model.issue == .layout)
    model.waitingDesktops = []
    precondition(model.issue == nil)
    print("Accessibility, config and layout warnings, simultaneous errors and recovery passed")
  }

  @MainActor static func checkSummary(output: URL?, interactive: Bool) throws {
    let model = SettingsModel()
    model.preferences.desktopLayouts = [7: .dwindle]
    model.preferences.disabledKeys = ["move.5"]
    model.activeKeys = 31
    model.conflicts = ["private combination"]
    model.rules.set(
      .float,
      for: WindowName(app: "Private editor", bundle: "private.bundle", title: "Private title"),
      byTitle: true)
    model.waitingDesktops = [.init(number: 7, apps: ["Private editor"])]
    model.configError = "Invalid file at /Users/private/config.json"
    func sample() -> SupportSummary {
      SupportSummary(
        model: model, installation: .homebrew, version: "0.7.0",
        system: .init(majorVersion: 15, minorVersion: 6, patchVersion: 1), displays: 2,
        separate: true)
    }
    precondition(sample().text.contains("Last scan · No scan yet"))
    model.recordScan(.overview)
    precondition(sample().text.contains("Last scan · Mission Control detected"))
    model.recordScan(.inspected(candidates: 5, standard: 4, resizable: 3, targets: 2, aligned: 0))
    let failed = sample()
    precondition(failed.text.contains("Visible candidates 5 · standard 4 · resizable 3"))
    precondition(failed.text.contains("Tile targets 2 · matching frames 0"))
    precondition(failed.text.contains("using last valid settings"))
    precondition(!failed.text.lowercased().contains("private") && !failed.text.contains("/"))
    model.configError = nil
    let summary = sample()
    precondition(summary.text.contains("Pinwheel direction clockwise"))
    model.preferences.pinwheelDirection = .mirrored
    precondition(sample().text.contains("Pinwheel direction mirrored"))
    precondition(summary.text.contains("0.7.0 · Homebrew") && summary.text.contains("macOS 15.6.1"))
    precondition(summary.text.contains("31 of 32 active · conflicts 1"))
    precondition(
      summary.text.contains("desktop overrides 1") && summary.text.contains("window details 1"))
    precondition(!summary.text.lowercased().contains("private") && !summary.text.contains("move.5"))
    model.paused = true
    model.needsAccess = true
    model.rulesReadable = false
    precondition(sample().text.contains("Tiling paused · Accessibility required"))
    precondition(
      sample().text.contains("Configuration unavailable") && summary.text.contains("Tiling active"))
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.setString("unchanged", forType: .string)
    var closed = false
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 450, height: 350), styleMask: [.titled],
      backing: .buffered, defer: false)
    prepareFixture(window)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    let view = NSHostingView(
      rootView: SupportReview(summary: summary, board: board) { closed = true }
        .background(Color(nsColor: .windowBackgroundColor)))
    window.contentView = view
    window.orderBack(nil)
    defer { window.close() }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.14))
    precondition(board.string(forType: .string) == "unchanged")
    if let output {
      view.layoutSubtreeIfNeeded()
      let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: image)
      try image.representation(using: .png, properties: [:])!.write(
        to: output.appendingPathComponent("support-review.png"))
    }
    if interactive {
      try runProbe("CopySummary")
      precondition(!closed && !window.isKeyWindow)
      try runProbe("CloseSummary")
      precondition(closed && !window.isKeyWindow)
    } else {
      precondition(summary.copy(to: board))
    }
    precondition(board.string(forType: .string) == summary.text)
    print(
      "Support summary excludes private app, title, path, hotkey and error text and copies only the reviewed snapshot"
    )
  }

  // Render the recorder alone so it never opens a modal sheet over the
  // user's desktop. Deliver events only inside this test process.
  @MainActor static func checkRecorder() throws {
    let key = Hotkey.all.first { $0.id == "stack.left" }!
    let model = SettingsModel()
    let replacement = KeyChord("ctrl+option+shift+u")!
    var transitions = [Bool]()
    model.recordingChanged = { transitions.append($0) }
    let optional = Hotkey.all.first { $0.id == "toggleMaximize" }!
    let arrow = KeyChord("ctrl+option+shift+left")!
    let secondarySteps = ["Duplicate", "Reserved", "Unavailable", "Second", "ClearSecond"]
    for step in [
      "Record", "Cancel", "Duplicate", "Reserved", "Unavailable", "Second", "Restore",
      "ClearSecond", "Assign", "Clear",
    ] {
      let primary = ["Assign", "Clear"].contains(step) ? optional : key
      let key = secondarySteps.contains(step) ? primary.secondary : primary
      let before = model.preferences
      transitions.removeAll()
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 448, height: 300),
        styleMask: [.titled], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      prepareFixture(window)
      var dismissed = false
      let view = NSHostingView(
        rootView: AnyView(
          ShortcutRecorder(
            model: model, key: key,
            available: { _ in step != "Unavailable" }, dismiss: { dismissed = true })))
      window.contentView = view
      window.orderBack(nil)
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.16))
      precondition(!window.isKeyWindow && transitions == [true])
      if !["Restore", "Clear", "ClearSecond"].contains(step) {
        let code: UInt16 =
          switch step {
          case "Cancel": 34
          case "Reserved": 18
          case "Unavailable", "Second": 123
          default: 32
          }
        let event = NSEvent.keyEvent(
          with: .keyDown, location: .zero,
          modifierFlags: step == "Reserved" ? [.control] : [.control, .option, .shift],
          timestamp: 0,
          windowNumber: window.windowNumber, context: nil, characters: "U",
          charactersIgnoringModifiers: "U", isARepeat: false, keyCode: code)!
        NSApp.sendEvent(event)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
      }
      try runProbe(step)
      precondition(dismissed && !window.isKeyWindow, "Recorder failed to dismiss after \(step)")
      view.rootView = AnyView(EmptyView())
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
      window.close()
      precondition(transitions == [true, false])
      var expected = before
      switch step {
      case "Record", "Assign": expected.bind(key, to: replacement)
      case "Second": expected.bind(key, to: arrow)
      case "Restore", "Clear", "ClearSecond": expected.bind(key, to: key.chord)
      default: break
      }
      precondition(model.preferences == expected, "Unexpected edit during \(step)")
    }
    precondition(model.preferences.shortcuts.isEmpty)
    print("Recorder Save, Cancel, Restore Default and registration lifecycle passed")
    print("Second shortcut recording, clearing, shared defaults and conflict safeguards passed")
  }

  @MainActor static func checkShortcutGroups() {
    let groups = ShortcutGroup.quick + ShortcutGroup.windows + ShortcutGroup.desktops
    precondition(groups.count == ShortcutGroup.allCases.count)
    precondition(Set(groups) == Set(ShortcutGroup.allCases))
    for group in groups {
      precondition(group.isQuick ? group.actions.count == 1 : group.actions.count > 1)
      if group.isQuick {
        precondition(group.keys.allSatisfy { $0.shortcutTitle() == $0.actionLabel })
      }
    }
    let slots = groups.flatMap(\.keys)
    precondition(slots.map(\.id).sorted() == Hotkey.all.map(\.id).sorted())
    for key in Hotkey.actions {
      precondition(key.actionLabel == key.secondary.actionLabel)
      precondition(ShortcutGroup(key) == ShortcutGroup(key.secondary))
    }
    print("All shortcuts are represented in Settings")
  }

  @MainActor static func checkSetup(interactive: Bool) throws {
    let model = SettingsModel()
    model.needsAccess = true
    var requests = 0
    model.requestAccess = { requests += 1 }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 576, height: 540),
      styleMask: [.titled], backing: .buffered, defer: false)
    prepareFixture(window)
    window.isReleasedWhenClosed = false
    let holder = NSHostingView(rootView: AnyView(SetupSettings(model: model) { _ in }))
    holder.sizingOptions = []
    window.contentView = holder
    window.orderBack(nil)
    defer { window.close() }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
    if interactive {
      try runProbe("SetupAccess")
      precondition(requests == 1)
    }
    model.needsAccess = false
    model.conflicts = ["⌘⇧5"]
    model.desktopNumbers = [1, 2, 5]
    model.desktopKeys = [1, 2]
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    var dismissed = 0
    for name in ["Cancel", "Preset"] {
      holder.rootView = AnyView(PresetPreview(model: model, preset: .vim) { dismissed += 1 })
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
      if interactive {
        try runProbe(name)
        precondition(
          model.preferences
            == (name == "Cancel" ? Preferences() : ShortcutPreset.vim.applying(to: Preferences())))
      }
    }
    precondition(!window.isKeyWindow && dismissed == (interactive ? 2 : 0))
    print("Setup access, conflicts, missing desktops and preset review passed")
  }

  static func checkPresets() throws {
    var custom = Preferences()
    custom.raycastCommands = true
    custom.openAtLogin = true
    custom.gap = 19
    custom.layout = .dwindle
    custom.disabledKeys = ["move.5"]
    custom.shortcuts = ["move.5": KeyChord("ctrl+cmd+u")!]
    for preset in ShortcutPreset.allCases {
      let prefs = preset.applying(to: custom)
      var original = prefs
      original.shortcuts = custom.shortcuts
      original.disabledKeys = custom.disabledKeys
      precondition(original == custom && preset.applying(to: prefs) == prefs)
      let decoded = try Configuration.decode(Configuration(preferences: prefs).encoded())
      precondition(decoded.preferences == prefs)
      let keyboard = Keyboard(unbind: { _ in })
      let errors = keyboard.register(disabled: prefs.disabledKeys, shortcuts: prefs.shortcuts) {
        _, _, _ in 0
      }
      precondition(errors.isEmpty)
      switch preset {
      case .wahoo:
        precondition(prefs.shortcuts.isEmpty && prefs.disabledKeys == Hotkey.switchIDs)
        precondition(keyboard.count == 24 && keyboard.moveCount == 9)
      case .classic:
        precondition(prefs.disabledKeys.isEmpty && keyboard.count == 33)
        precondition(prefs.shortcuts["move.5"]?.text == "shift+cmd+5")
        let result = SettingsResult.matching("cmd+shift+5", preferences: prefs)
        precondition(result.first?.id == .shortcut(.move))
      case .vim:
        precondition(prefs.shortcuts["move.5"]?.text == "ctrl+option+shift+5")
        precondition(prefs.shortcuts["desktop.1"]?.text == "ctrl+option+1")
        precondition(
          keyboard.count == 29
            && prefs.disabledKeys == Set(["arrow.left", "arrow.down", "arrow.up", "arrow.right"]))
      case .raycast:
        precondition(keyboard.count == 0 && !preset.applying(to: Preferences()).raycastCommands)
      }
    }
    print("Wahoo, Classic, Vim and Raycast presets, effective keys and preserved settings passed")
  }

  @MainActor static func checkWorkspaceChoice(interactive: Bool, output: URL?) throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 414, height: 390),
      styleMask: [.titled], backing: .buffered, defer: false)
    prepareFixture(window)
    window.isReleasedWhenClosed = false
    let host = NSHostingView(rootView: AnyView(EmptyView()))
    window.contentView = host
    window.orderBack(nil)
    defer { window.close() }
    for (name, expected) in [
      ("Cancel", WorkspaceMode.off), ("MemoryStay", .stay), ("MemoryReturn", .restore),
      ("MemoryFollow", .follow),
    ] {
      var confirmed: WorkspaceMode?
      var closed = false
      host.rootView = AnyView(
        WorkspaceChoice { answer in
          confirmed = answer
          closed = true
        }.id(name))
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.14))
      if let output, name == "MemoryStay" {
        try captureWindow(window, to: output.appendingPathComponent("memory-prompt.png"))
      }
      if interactive {
        try runProbe(name)
        precondition(
          closed && !window.isKeyWindow && confirmed == (expected == .off ? nil : expected))
      }
    }
    let model = SettingsModel(Preferences())
    model.preferences.workspaceMemory = .follow
    model.workspaceStatus = WorkspaceStatus(hasFile: true, setups: 2)
    window.setContentSize(NSSize(width: 528, height: 510))
    host.rootView = AnyView(Form { WorkspaceMemorySettings(model: model) }.formStyle(.grouped))
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.16))
    if interactive {
      try runProbe("MemoryOff")
      precondition(model.preferences.workspaceMemory == .off && model.workspaceStatus.hasFile)
    }
    print("Workspace Memory prompt, choices, cancellation and saved data controls passed")
  }

  @MainActor static func checkTransferUI(interactive: Bool, output: URL?) throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: directory) }
    let config = ConfigurationFile(url: directory.appendingPathComponent("config.json"))
    let source = directory.appendingPathComponent("Wahoo.json")
    _ = try config.load(create: true) { Configuration() }
    var next = Configuration()
    next.preferences.layout = .dwindle
    next.preferences.pinwheelDirection = .mirrored
    next.preferences.edgePadding = EdgePadding(
      top: 36, right: 16, bottom: 22, left: 12, unit: .pixels)
    next.preferences.raycastCommands = true
    next.preferences.workspaceMemory = .restore
    next.preferences.openAtLogin = true
    next.preferences.disabledKeys = ["move.3", "move.4", "move.5"]
    next.rules.set(
      .float, for: WindowName(app: "Editor", bundle: "example", title: "Private"), byTitle: true)
    try next.encoded().write(to: source)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 468, height: 480),
      styleMask: [.titled], backing: .buffered, defer: false)
    prepareFixture(window)
    window.isReleasedWhenClosed = false
    let holder = NSHostingView(rootView: AnyView(EmptyView()))
    window.contentView = holder
    window.orderBack(nil)
    defer { window.close() }
    for name in ["Cancel", "Import", "Reset"] {
      let review = try config.review(from: name == "Reset" ? nil : source)
      var closed = false
      holder.rootView = AnyView(
        ConfigurationReview(review: review, save: config.apply) { closed = true })
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.14))
      if let output, name == "Import" {
        holder.layoutSubtreeIfNeeded()
        let image = holder.bitmapImageRepForCachingDisplay(in: holder.bounds)!
        holder.cacheDisplay(in: holder.bounds, to: image)
        try image.representation(using: .png, properties: [:])!.write(
          to: output.appendingPathComponent("config-review.png"))
      }
      if interactive {
        try runProbe(name)
        precondition(closed && !window.isKeyWindow)
        precondition(config.saved == (name == "Import" ? next : Configuration()))
      }
    }
    print("Configuration review, import, reset and cancellation controls passed")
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
    precondition(WindowOutline.ringRadius(for: nil) == 18)
    precondition(WindowOutline.ringRadius(for: 0) == 0)
    precondition(WindowOutline.ringRadius(for: 16) == 18)
    precondition(WindowOutline.ringRadius(for: 8) == 10)
    checkOutlineEdges()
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
  // Compare each combination of flush display edges with an uninterrupted
  // path. A seam, missing pixel or double-painted hairline changes the bitmap.
  @MainActor static func checkOutlineEdges() {
    func render(_ box: CGRect, parts: [CGRect], scale: Int, radius: CGFloat = 18) -> Data {
      let width = Int(box.width) * scale
      let height = Int(box.height) * scale
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32)!
      let context = NSGraphicsContext(bitmapImageRep: bitmap)!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = context
      let cg = context.cgContext
      cg.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
      cg.clear(CGRect(origin: .zero, size: box.size))
      for piece in parts {
        cg.saveGState()
        cg.translateBy(x: piece.minX - box.minX, y: piece.minY - box.minY)
        let view = OutlineView(frame: CGRect(origin: .zero, size: piece.size))
        view.pathRadius = radius
        view.pathBounds = box.offsetBy(dx: -piece.minX, dy: -piece.minY)
        cg.clip(to: view.bounds)
        view.draw(view.bounds)
        cg.restoreGState()
      }
      NSGraphicsContext.restoreGraphicsState()
      return Data(bytes: bitmap.bitmapData!, count: bitmap.bytesPerRow * height)
    }

    let screen = CGRect(x: -1364, y: 490, width: 480, height: 240)
    for mask in 0..<16 {
      let x = mask & 1 == 0 ? 16 : 0
      let y = mask & 2 == 0 ? 16 : 0
      let w = 480 - x - (mask & 4 == 0 ? 16 : 0)
      let h = 240 - y - (mask & 8 == 0 ? 16 : 0)
      let tile = CGRect(x: -1364 + x, y: -130 + y, width: w, height: h)
      let outer = WindowOutline.outerFrame(for: tile, primaryTop: 600)
      let box = WindowOutline.bounds(for: tile, primaryTop: 600, visible: [screen])!
      let clear = WindowOutline.layers(outer: outer, visible: box, overlapsPanel: false)
      precondition(clear.back == (mask == 0 ? box : nil))
      precondition(clear.front == (mask == 0 ? [] : [box]))
      let layers = WindowOutline.layers(outer: outer, visible: box, overlapsPanel: true)
      let parts = layers.front + [layers.back].compactMap { $0 }
      precondition((layers.back == nil) == (mask == 15))
      precondition(layers.front.count == (mask == 15 ? 1 : mask.nonzeroBitCount))
      precondition(parts.allSatisfy { box.contains($0) && !$0.isEmpty })
      precondition(parts.reduce(0) { $0 + $1.width * $1.height } == box.width * box.height)
      for (i, part) in parts.enumerated() {
        precondition(parts.dropFirst(i + 1).allSatisfy { part.intersection($0).isEmpty })
      }
      let square = WindowOutline.layers(outer: outer, visible: box, overlapsPanel: true, radius: 0)
      let squareParts = square.front + [square.back].compactMap { $0 }
      for scale in [1, 2] {
        let sharp = render(box, parts: squareParts, scale: scale, radius: 0)
        precondition(sharp == render(box, parts: [box], scale: scale, radius: 0))
        precondition(sharp != render(box, parts: [box], scale: scale))
        precondition(
          render(box, parts: parts, scale: scale) == render(box, parts: [box], scale: scale),
          "Focus seam at edge mask \(mask) on a \(scale)× screen")
      }
    }
    print("All 16 combinations of flush display edges matched the continuous stroke at 1× and 2×")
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
    // A compact panel may have transparent margins. Every pixel of the
    // outer stroke stays drawn. WindowServer composites the child above it.
    let ring = overlay.contentView as! OutlineView
    let popup = NSPanel(
      contentRect: NSRect(x: a.frame.midX - 177, y: a.frame.minY - 14, width: 355, height: 38),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    popup.isReleasedWhenClosed = false
    popup.alphaValue = 0
    a.addChildWindow(popup, ordered: .above)
    show(first)
    let pixels = ring.bitmapImageRepForCachingDisplay(in: ring.bounds)!
    ring.cacheDisplay(in: ring.bounds, to: pixels)
    let y = pixels.pixelsHigh - Int(3 * overlay.backingScaleFactor) - 1
    let corner = Int(22 * overlay.backingScaleFactor)
    for x in corner..<(pixels.pixelsWide - corner) {
      precondition(pixels.colorAt(x: x, y: y)!.alphaComponent > 0.98)
    }
    a.removeChildWindow(popup)
    popup.close()
    precondition(overlay.isVisible && overlay.edgePanels.allSatisfy { !$0.isVisible })
    // Reuse the same outline across three clipped edges, an ordinary
    // window, a drag and cancellation. Inward strips must never linger.
    let screen = NSScreen.screens[0]
    let work = screen.workArea(dock: AutoHiddenDock.current)
    let edge = CGRect(
      x: work.minX, y: screen.frame.maxY - work.maxY,
      width: work.width, height: 236)
    func showEdge() {
      overlay.show(around: edge, color: color, focused: first.ref)
      precondition(overlay.isVisible && overlay.edgePanels.allSatisfy { !$0.isVisible })
      precondition(overlay.level == .normal && overlay.ignoresMouseEvents && !overlay.isKeyWindow)
      precondition(overlay.alphaValue == 0 && ring.color == color)
      precondition(
        overlay.frame
          == WindowOutline.bounds(
            for: edge, primaryTop: screen.frame.maxY,
            visible: [work]))
    }
    showEdge()
    focus.cancel()
    precondition(!overlay.isVisible && overlay.edgePanels.allSatisfy { !$0.isVisible })
    overlay.setOpacity(38)
    precondition(abs(overlay.alphaValue - 0.38) < 0.005)
    overlay.setOpacity(0)
    showEdge()
    overlay.show(around: first.frame, color: color)
    precondition(overlay.edgePanels.allSatisfy { !$0.isVisible })
    precondition(overlay.level.rawValue == Int(CGWindowLevelForKey(.draggingWindow)))
    showEdge()
    show(first)
    precondition(overlay.edgePanels.allSatisfy { !$0.isVisible })
    print("Continuous focus stroke, inset edge reuse, opacity and drag handoff passed")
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
    // A swipe can reverse before the active Space changes. No notification
    // or deferred refresh is available to repair a doubly translated ring.
    let desktop = CGRect(x: 530, y: 234, width: 863, height: 490)
    for shift: CGFloat in [-111, -768, 180, 0] {
      let visible = desktop.offsetBy(dx: shift, dy: 0)
      let corrected = FocusTarget.desktopFrame(visible, position: desktop.origin)
      precondition(corrected.offsetBy(dx: shift, dy: 0) == visible)
      precondition(FocusTarget.desktopFrame(visible, position: nil) == visible)
      precondition(FocusTarget.desktopFrame(visible, position: visible.origin) == visible)
      precondition(FocusTarget.desktopFrame(visible, position: CGPoint(x: 0, y: 0)) == visible)
    }
    print("Space swipe coordinates kept the focus outline aligned in both directions")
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
