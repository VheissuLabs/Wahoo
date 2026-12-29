import Cocoa

final class Controls: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let queue = DispatchQueue(label: "com.vheissulabs.wahoo.layout", qos: .userInitiated)
  private let keyboard = Keyboard()
  private let menuQueue = DispatchQueue(label: "com.vheissulabs.wahoo.menu", qos: .userInitiated)
  private var menuGeneration = 0
  private var menuLookup: DispatchWorkItem?
  private(set) var loadingMenu = false
  private let config = ConfigurationFile()
  private let memory = WorkspaceMemory()
  private var configWatcher: ConfigurationWatcher?
  private var installingConfig = false
  let state = SettingsModel()
  private var preferences: Preferences { state.preferences }
  private var rules: Rules { state.rules }
  private var rulesReadable: Bool { state.rulesReadable }
  private var paused: Bool { state.paused }
  private var needsAccess: Bool { state.needsAccess }
  private var unavailable: [String] { state.conflicts }
  private var settingsWindow: SettingsWindow?
  private let menu = NSMenu()
  private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private var tiler: Tiler?
  private var busy = false
  private var status = "Wahoo"
  private var statusError = false
  private var pendingError: String?
  private var captured: TileWindow?
  private var moveID: ID?
  private var timer: Timer?
  private var mouseMonitor: Any?
  private var schedulePending = false
  private var scanRunning = false
  private var forceScan = false
  private var discovery = WindowDiscovery()
  private var discoveryCheck: DispatchWorkItem?
  private lazy var outline: WindowOutline = {
    let panel = WindowOutline()
    panel.setOpacity(preferences.outlineOpacity)
    return panel
  }()
  private var overviewReturn: OverviewReturn?
  private var overviewVisible = false
  private var overviewID: ID?
  private var overviewGeneration = 0
  private var overviewScreens = [Region]()
  private var overviewTimer: Timer?
  private var samplingOverview = false
  private let overviewQueue = DispatchQueue(label: "com.vheissulabs.wahoo.overview")
  private var windowsWithNeighbors = Set<WindowRef>()
  private lazy var focusIndicator = FocusIndicator(panel: outline)
  private lazy var dropPreview = DropPreview(panel: outline)
  private var mouseDown: CGPoint?
  private var dragging = false
  private var pendingDrag: WindowDrag?
  private let windowEvents = WindowEvents()
  private var topology = DisplayChanges()
  private var settleScreens: DispatchWorkItem?
  private var permissionTimer: Timer?
  private var listening = false
  private var recordingShortcut = false
  private var actionPort: ActionPort?
  private var recovering = false
  private var bannerID = 0
  private var observers = [NSObjectProtocol]()

  func applicationDidFinishLaunching(_ notification: Notification) {
    trace("Starting Wahoo · AX=\(AXIsProcessTrusted())")
    menu.delegate = self
    item.menu = menu
    item.button?.setAccessibilityLabel("Wahoo")
    let firstLaunch = !FileManager.default.fileExists(atPath: config.url.path)
    loadConfiguration(initial: true)
    memory.update = { [weak self] value in
      DispatchQueue.main.async { self?.state.workspaceStatus = value }
    }
    configureMemory()
    state.forgetWorkspaces = { [weak self] in
      guard let self else { return }
      self.state.preferences.workspaceMemory = .off
      // A failed config save restores the old preference. Leave the file
      // intact in that case so we can't immediately start saving again.
      guard self.preferences.workspaceMemory == .off else { return }
      self.queue.async { self.memory.forget() }
    }
    configWatcher = ConfigurationWatcher(url: config.url) { [weak self] in
      guard let self, self.config.changedOnDisk || self.state.configError != nil else { return }
      self.loadConfiguration()
    }
    if state.rulesReadable { status = "Wahoo · \(preferences.layout.rawValue)" }
    refreshIcon()
    state.preferencesChanged = { [weak self] old, next in self?.preferencesEdited(old, next) }
    state.reloadConfig = { [weak self] in self?.loadConfiguration() }
    state.reviewConfig = config.review
    state.exportConfig = config.export
    state.applyReview = { [weak self] review in
      guard let self else { return }
      try self.config.apply(review)
      self.loadConfiguration()
      if let error = self.state.configError { throw Configuration.Problem(error) }
    }
    state.recordingChanged = { [weak self] recording in
      guard let self, recording != self.recordingShortcut else { return }
      self.recordingShortcut = recording
      if recording { self.keyboard.close() } else { self.registerKeys() }
    }
    state.setRule = { [weak self] target, remove in self?.saveRule(target, remove: remove) }
    state.togglePause = { [weak self] in self?.togglePause() }
    state.retry = { [weak self] in self?.registerKeys() }
    state.checkLayout = { [weak self] in
      self?.state.layoutCheck = .checking
      self?.schedule()
    }
    state.requestAccess = { [weak self] in self?.requestAccess() }
    SettingsWindow.installMainMenu(target: self, action: #selector(showSettings(_:)))
    keyboard.openSettings = { [weak self] in self?.showSettings(nil) }
    keyboard.desktop = { [weak self] n, move in self?.desktop(n, move: move) }
    keyboard.handle = { [weak self] action in self?.perform(action) }
    keyboard.select = { [weak self] layout in
      guard let self, !self.busy, !self.topology.settling, !self.needsAccess,
        NSEvent.pressedMouseButtons == 0
      else { return }
      self.state.preferences.layout = layout
    }
    topology.start(screenIDs())
    installObservers()
    if AXIsProcessTrusted() {
      startControls()
    } else {
      state.needsAccess = true
      report("Allow Wahoo Accessibility")
      watchForAccess()
    }
    if firstLaunch || needsAccess {
      DispatchQueue.main.async {
        self.settingsWindow = SettingsWindow(model: self.state, page: .setup)
        self.showSettings(nil)
      }
    }
  }

  private func loadConfiguration(initial: Bool = false) {
    do {
      let next = try config.load(create: initial) {
        guard initial else {
          throw Configuration.Problem("Settings file missing. Restore it and reload.")
        }
        return try Configuration.legacy(login: LoginItem.enabled)
      }
      let previous = preferences
      let oldRules = rules
      state.rulesReadable = true
      state.ruleError = nil
      state.configError = nil
      installingConfig = true
      state.preferences = next.preferences.overridingLayout()
      state.rules = next.rules
      installingConfig = false
      state.loginError = LoginItem.sync(preferences.openAtLogin)
      configureActions()
      guard !initial else { return }
      if tiler == nil { configureMemory() }
      if let service = tiler {
        if next.rules != oldRules {
          queue.async { service.setRules(next.rules) }
        }
        apply(previous, preferences)
        schedule()
      } else if AXIsProcessTrusted() {
        startControls()
      }
      report("Settings reloaded")
    } catch {
      if initial { state.rulesReadable = false }
      configFailure(error)
    }
  }

  private func configFailure(_ error: Error) {
    state.configError = error.localizedDescription
    state.ruleError = "Check the settings file in General. " + error.localizedDescription
    report("Check config.json in Settings → General", error: true)
  }

  private func preferencesEdited(_ old: Preferences, _ next: Preferences) {
    guard !installingConfig else { return }
    do {
      try config.savePreferences(changing: old, to: next)
      state.configError = nil
      state.ruleError = nil
      if old.openAtLogin != next.openAtLogin { state.loginError = LoginItem.sync(next.openAtLogin) }
      apply(old, next)
    } catch {
      // Keep the last working layout, hotkeys and login state on a failed write.
      installingConfig = true
      state.preferences = old
      installingConfig = false
      configFailure(error)
    }
  }

  private func requestAccess() {
    if AXIsProcessTrusted() {
      startControls()
      return
    }
    AccessPrompt.openSettings()
    watchForAccess()
  }

  private func watchForAccess() {
    permissionTimer?.invalidate()
    permissionTimer = AccessPrompt.waitForApproval { [weak self] in self?.startControls() }
  }

  private func checkAccess() {
    guard !needsAccess, !AXIsProcessTrusted() else { return }
    queue.async { self.memory.cancelReturns() }
    state.needsAccess = true
    state.recordScan(.pending)
    state.waitingDesktops = []
    state.layoutCheck = .idle
    keyboard.close()
    state.activeKeys = 0
    state.conflicts = []
    cancelDrag()
    stopDiscovery()
    windowEvents.update([])
    report("Allow Wahoo Accessibility")
    watchForAccess()
  }

  private func startControls() {
    guard AXIsProcessTrusted() else { return }
    permissionTimer?.invalidate()
    state.needsAccess = false
    // Permission and a readable configuration are independent. Once access
    // is granted, reveal any remaining file error instead of asking again.
    guard rulesReadable else {
      report("Check config.json in Settings → General", error: true)
      return
    }
    if tiler == nil {
      tiler = Tiler(
        access: WindowAccess(), rules: rules, layout: preferences.layout,
        gap: state.spacing.gap, desktopLayouts: preferences.desktopLayouts,
        primaryPanes: preferences.primaryPanes,
        pinwheelDirection: preferences.pinwheelDirection, scrollStyle: preferences.scrollStyle,
        recoverPaneSizes: Preferences.layoutOverride() == nil, memory: memory)
      startWatching()
    } else {
      windowEvents.watchRegularApps()
    }
    report("Wahoo · \(preferences.layout.rawValue)")
    registerKeys()
    schedule()
  }

  private func registerKeys() {
    guard !paused, !needsAccess, rulesReadable, !recordingShortcut else { return }
    if !listening {
      let error = listenKeys { index in (NSApp.delegate as? Controls)?.keyPressed(Int(index)) }
      guard error == 0 else {
        report("Hotkey error \(error)", error: true)
        return
      }
      listening = true
    }
    state.conflicts = keyboard.register(
      disabled: preferences.disabledKeys, shortcuts: preferences.shortcuts)
    state.activeKeys = keyboard.count
    let enabled = preferences.enabledKeys
    let moves = enabled.filter(\.movesWindowToDesktop).count
    trace(
      "\(status) · \(keyboard.count)/\(enabled.count) native shortcuts · \(keyboard.moveCount)/\(moves) move shortcuts"
    )
  }

  private func configureMemory() {
    let mode = preferences.workspaceMemory
    queue.async { self.memory.configure(mode) }
  }

  private func apply(_ old: Preferences, _ next: Preferences) {
    if old.workspaceMemory != next.workspaceMemory {
      configureMemory()
      schedule()
    }
    if old.raycastCommands != next.raycastCommands { configureActions() }
    if old.disabledKeys != next.disabledKeys || old.shortcuts != next.shortcuts { registerKeys() }
    if old.showNumber != next.showNumber { refreshIcon() }
    if old.outlineOpacity != next.outlineOpacity { outline.setOpacity(next.outlineOpacity) }
    if old.drag != next.drag || old.dragToMaximize != next.dragToMaximize
      || old.outlineRGB != next.outlineRGB
      || old.showDropOutline != next.showDropOutline
    {
      dropPreview.cancel()
    }
    if old.showFocusOutline != next.showFocusOutline || old.outlineRGB != next.outlineRGB
      || old.hideFocusWhenAlone != next.hideFocusWhenAlone
      || (old.outlineOpacity == 0) != (next.outlineOpacity == 0)
    {
      refreshFocus()
    }
    guard tiler != nil,
      old.layout != next.layout
        || old.resolvedSpacing(systemMargin: state.systemMargin) != state.spacing
        || old.desktopLayouts != next.desktopLayouts || old.primaryPanes != next.primaryPanes
        || old.pinwheelDirection != next.pinwheelDirection || old.scrollStyle != next.scrollStyle
    else { return }
    updateLayout()
    if old.layout != next.layout { report("Wahoo · \(next.layout.rawValue)") }
  }

  private func updateLayout() {
    guard let service = tiler else { return }
    cancelDrag()
    let next = preferences
    let gap = state.spacing.gap
    queue.async {
      service.select(
        next.layout, gap: gap, desktopLayouts: next.desktopLayouts,
        primaryPanes: next.primaryPanes, pinwheelDirection: next.pinwheelDirection,
        scrollStyle: next.scrollStyle)
    }
    schedule()
  }

  @objc private func showSettings(_ sender: Any?) {
    if settingsWindow == nil { settingsWindow = SettingsWindow(model: state) }
    focusIndicator.cancel()
    settingsWindow?.show()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showSettings(nil)
    return true
  }

  private func keyPressed(_ index: Int) {
    if !paused && !recovering && desktopSessionAvailable() { keyboard.press(index) }
  }

  private func installObservers() {
    let center = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      observers.append(
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
          guard let self else { return }
          if name == NSWorkspace.activeSpaceDidChangeNotification {
            self.windowsWithNeighbors.removeAll()
            // Drop coordinates from another Space are stale, but the
            // user's transfer still takes precedence over a queued return.
            if self.dragging || self.pendingDrag != nil {
              self.queue.async { self.memory.draggedAcrossSpaces() }
            }
            self.cancelDrag()
          }
          if name == NSWorkspace.didTerminateApplicationNotification && !self.unavailable.isEmpty {
            self.registerKeys()
          }
          if name == NSWorkspace.didLaunchApplicationNotification, !self.paused,
            self.tiler != nil, !self.needsAccess, desktopSessionAvailable(),
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
            app.activationPolicy == .regular, app.processIdentifier > 0
          {
            self.discovery.launched(app.processIdentifier)
          }
          if self.tiler != nil && !self.needsAccess
            && (name == NSWorkspace.didLaunchApplicationNotification
              || name == NSWorkspace.didTerminateApplicationNotification
              || name == NSWorkspace.didActivateApplicationNotification)
          {
            self.windowEvents.watchRegularApps()
          }
          self.refreshFocus()
          self.schedule()
        })
    }
    observers.append(
      NotificationCenter.default.addObserver(
        forName: WindowEvents.overviewBegan, object: nil, queue: .main
      ) {
        [weak self] _ in
        guard let self else { return }
        self.overviewGeneration += 1
        self.beginOverview(self.focusIndicator.current)
      })
    observers.append(
      NotificationCenter.default.addObserver(
        forName: WindowEvents.changed, object: nil, queue: .main
      ) { [weak self] _ in
        self?.refreshFocus()
        self?.schedule()
      })
    observers.append(
      NotificationCenter.default.addObserver(
        forName: WindowEvents.geometryChanged, object: nil, queue: .main
      ) { [weak self] _ in
        self?.refreshFocus()
      })
    observers.append(
      center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) {
        [weak self] _ in
        guard let self else { return }
        self.settleScreens?.cancel()
        self.cancelDrag()
        self.stopDiscovery()
        self.topology.sleep()
        self.queue.async {
          self.memory.cancelReturns()
          self.memory.flush(force: true)
        }
      })
    observers.append(
      center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
        [weak self] _ in
        self?.topology.wake()
        self?.screensChanged()
      })
    observers.append(
      NotificationCenter.default.addObserver(
        forName: NSApplication.didChangeScreenParametersNotification,
        object: nil, queue: .main
      ) { [weak self] _ in self?.screensChanged() })
  }

  private func screenIDs() -> Set<String> { Set(Region.screens().map(\.display)) }

  private func screensChanged() {
    guard topology.observe(screenIDs()) else {
      schedule()
      return
    }
    cancelDrag()
    waitForScreens(2)
  }

  private func waitForScreens(_ seconds: Double) {
    settleScreens?.cancel()
    let job = DispatchWorkItem { [weak self] in self?.recoverScreens() }
    settleScreens = job
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: job)
  }

  private func recoverScreens() {
    if topology.sleeping { return }
    guard desktopSessionAvailable() else {
      waitForScreens(2)
      return
    }
    let ids = screenIDs()
    if ids.isEmpty || busy || scanRunning {
      waitForScreens(0.3)
      return
    }
    guard let change = topology.finish(ids) else {
      screensChanged()
      return
    }
    guard !paused, !needsAccess else { return }
    if change == .unchanged {
      schedule()
      return
    }
    recovering = true
    let restarted = change == .added && preferences.refreshDock && restartDockForAddedDisplay()
    trace("Displays · \(change) · \(ids.count) connected · Dock refresh=\(restarted)")
    DispatchQueue.main.asyncAfter(deadline: .now() + (restarted ? 0.9 : 0.05)) {
      self.recovering = false
      guard !self.topology.settling, !self.paused else { return }
      if let service = self.tiler {
        self.queue.async { service.invalidateDisplays() }
        self.schedule()
        self.windowEvents.watchRegularApps()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.schedule() }
      }
    }
  }

  private func refreshIcon(number: Int? = nil) {
    let symbol =
      paused
      ? "pause.circle"
      : statusError || state.issue != nil
        ? "exclamationmark.triangle" : "square.grid.2x2.fill"
    let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: "Wahoo")?
      .withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
    icon?.isTemplate = true
    item.button?.image = icon
    item.button?.imagePosition = .imageLeading
    item.button?.title = number.map { " \($0)" } ?? ""
    item.button?.toolTip = paused ? "Wahoo · Paused" : (state.issue?.title ?? status)
  }

  private func report(_ message: String, error: Bool = false, number: Int? = nil) {
    status = message
    statusError = error
    pendingError = error ? message : nil
    trace(message)
    bannerID += 1
    let token = bannerID
    refreshIcon(number: preferences.showNumber ? number : nil)
    if error || number != nil {
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        guard token == self.bannerID else { return }
        self.statusError = false
        self.refreshIcon()
      }
    }
  }

  private func configureActions() {
    state.raycastError = nil
    guard preferences.raycastCommands else {
      actionPort = nil
      return
    }
    guard actionPort == nil else { return }
    actionPort = ActionPort { [weak self] action, reply in
      guard let self else { return reply("Wahoo has closed.") }
      self.run(action, reply: reply)
    }
    if actionPort == nil {
      state.raycastError = "Unable to start commands. Check for another running copy of Wahoo."
    }
  }

  private func run(
    _ action: RaycastAction, attempts: Int = 12,
    reply: @escaping ActionPort.Completion
  ) {
    guard preferences.raycastCommands, actionPort != nil else {
      return reply("Raycast commands are off.")
    }
    guard desktopSessionAvailable() else { return reply("Desktop unavailable.") }
    let command = action.operation
    if command != .settings {
      guard !paused else { return reply("Resume Wahoo first.") }
      guard !needsAccess, tiler != nil else {
        return reply("Check Wahoo’s Accessibility permission.")
      }
      guard !busy, !recovering, !topology.settling, !recordingShortcut,
        NSEvent.pressedMouseButtons == 0
      else { return reply("Wahoo is busy. Try again.") }
    }
    switch command {
    case .settings:
      showSettings(nil)
      reply(nil)
    case .select(let layout):
      state.preferences.layout = layout
      reply(state.configError)
    case .desktop, .layout:
      // Silent Script Commands may arrive before Raycast restores focus.
      // Never guess the target from an unrelated background window.
      let app = NSWorkspace.shared.frontmostApplication
      if app == nil || app?.bundleIdentifier == "com.raycast.macos" {
        guard attempts > 0 else { return reply("Focus a window and try again.") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
          self.run(action, attempts: attempts - 1, reply: reply)
        }
        return
      }
      if case .desktop(let number, false) = command {
        return desktop(number, move: false, completion: reply)
      }
      guard let app, app.activationPolicy == .regular, app.isActive,
        let current = desktopWindows(app.processIdentifier)?.first(where: { $0.onscreen }),
        app.isActive
      else { return reply("No focused window.") }
      if case .desktop(let number, _) = command {
        desktop(number, move: true, expected: current.id, completion: reply)
      } else if case .layout(let action) = command {
        perform(
          action, expected: WindowRef(id: current.id, pid: app.processIdentifier), completion: reply
        )
      }
    }
  }

  private func desktop(
    _ number: Int, move: Bool, expected: ID? = nil,
    completion: ActionPort.Completion? = nil
  ) {
    guard !paused, !busy, !recovering, !needsAccess, !topology.settling, desktopSessionAvailable(),
      let service = tiler
    else {
      completion?("Wahoo is busy. Try again.")
      return
    }
    cancelDrag()
    busy = true
    bannerID += 1
    trace("Desktop \(number) move=\(move)")
    let front = NSWorkspace.shared.frontmostApplication
    let screens = state.spacing.screens
    queue.async {
      if move { self.memory.cancelReturns() }
      let layout = { _ = service.scan(screens, force: true) }
      let result =
        move
        ? moveAndFollow(number, app: front, expected: expected, reflow: layout)
        : focusDesktop(number)
      DispatchQueue.main.async {
        self.busy = false
        let ok = result == "Desktop \(number)"
        self.report(result, error: !ok, number: ok ? number : nil)
        if !ok && completion == nil { NSSound.beep() }
        completion?(ok ? nil : result)
        self.schedule()
      }
    }
  }

  private func beginOverview(_ target: FocusTarget?) {
    if !overviewVisible {
      overviewReturn = target.map(OverviewReturn.init)
      overviewVisible = true
      cancelDrag()
    }
  }

  private func refreshFocus() {
    let expected = overviewReturn?.target
    guard !overviewVisible || overviewReturn?.restored == true, preferences.showFocusOutline,
      preferences.outlineOpacity > 0,
      tiler != nil, !paused,
      !needsAccess,
      !busy, !recovering, !topology.settling, NSApp.keyWindow == nil, desktopSessionAvailable()
    else {
      focusIndicator.cancel()
      return
    }
    // Keep the current ring steady on a click. The drag tracker takes
    // ownership of the panel once the pointer actually starts moving.
    guard mouseDown == nil, pendingDrag == nil else { return }
    focusIndicator.update(
      color: preferences.outlineColor,
      eligible: preferences.hideFocusWhenAlone ? windowsWithNeighbors : nil,
      resolve: { pid in
        guard let target = FocusTarget.resolve(pid), expected == nil || expected == target
        else { return nil }
        return target
      })
  }

  private func sampleOverview() {
    guard !samplingOverview, !paused, !needsAccess, !busy, !recovering,
      mouseDown == nil, pendingDrag == nil, preferences.showFocusOutline,
      preferences.outlineOpacity > 0
    else { return }
    let target = overviewReturn?.target ?? focusIndicator.current
    guard overviewVisible || target != nil else { return }
    let screens = overviewScreens
    guard !screens.isEmpty else { return }
    let id = overviewID
    let generation = overviewGeneration
    samplingOverview = true
    overviewQueue.async {
      let frame = target.flatMap { visibleFrame(of: $0.ref) }
      let found = Inventory.overviewSample(id, target: target, frame: frame, screens: screens)
      DispatchQueue.main.async {
        self.samplingOverview = false
        guard generation == self.overviewGeneration, self.overviewTimer != nil else { return }
        if found != id || self.overviewVisible != (found != nil) {
          self.overviewGeneration += 1
          self.overviewID = found
        }
        if found != nil {
          self.beginOverview(target)
          let wasRestored = self.overviewReturn?.restored
          self.overviewReturn?.observe(frame)
          if wasRestored != self.overviewReturn?.restored { self.refreshFocus() }
        } else if self.overviewVisible {
          self.overviewVisible = false
          self.overviewReturn = nil
          self.refreshFocus()
          self.schedule(delay: 0)
        }
      }
    }
  }

  private func startWatching() {
    overviewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) {
      [weak self] _ in self?.sampleOverview()
    }
    windowEvents.watchRegularApps()
    timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
      guard desktopSessionAvailable() else {
        self?.cancelDrag()
        self?.stopDiscovery()
        return
      }
      self?.checkAccess()
      if let self, self.mouseDown == nil, self.pendingDrag == nil, self.state.refreshSystemMargin()
      {
        self.updateLayout()
      }
      self?.schedule(force: false)
    }
    timer?.tolerance = 0.05
    mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [
      .leftMouseDown, .leftMouseDragged, .leftMouseUp,
    ]) {
      [weak self] event in
      guard let self, let point = event.cgEvent?.location else { return }
      switch event.type {
      case .leftMouseDown:
        self.mousePressed(at: point)
      case .leftMouseDragged:
        if self.mouseDown == nil { self.mousePressed(at: point) }
        self.dragging = self.mouseDown != nil
      case .leftMouseUp:
        let doubleClick =
          event.clickCount == 2 && !self.dragging && self.mouseDown != nil
          && event.modifierFlags.intersection([.option, .shift, .control, .command]).isEmpty
        if self.mouseReleased(at: point, option: event.modifierFlags.contains(.option)) {
          self.schedule()
        } else if doubleClick && self.preferences.doubleClickToMaximize {
          self.titleBarDoubleClick(at: point)
        }
      default: break
      }
    }
  }

  private func titleBarDoubleClick(at point: CGPoint) {
    // Global monitors cannot consume clicks. Leave native zoom, fill and
    // minimize alone unless the user explicitly turned that action off.
    guard UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") == "None",
      let service = tiler, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
    else { return }
    queue.async {
      guard let ref = TitleBar.window(at: point, pid: pid),
        service.commands(for: ref)?.canMaximize == true
      else { return }
      DispatchQueue.main.async {
        guard self.tiler === service, !self.busy, !self.paused, !self.needsAccess,
          !self.recovering, !self.topology.settling, self.preferences.doubleClickToMaximize,
          self.mouseDown == nil, self.pendingDrag == nil, NSEvent.pressedMouseButtons == 0,
          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { return }
        self.perform(.maximize, expected: ref)
      }
    }
  }

  private func cancelDrag() {
    focusIndicator.cancel()
    dropPreview.cancel()
    mouseDown = nil
    dragging = false
    pendingDrag = nil
  }

  private func mousePressed(at point: CGPoint) {
    guard !paused, !needsAccess, !busy, !recovering, !topology.settling, let service = tiler else {
      return
    }
    mouseDown = point
    dragging = false
    guard preferences.outlineOpacity > 0,
      preferences.showDropOutline || preferences.showFocusOutline
    else { return }
    let color = preferences.showDropOutline ? preferences.outlineColor : nil
    dropPreview.begin(
      at: point, behavior: preferences.drag, color: color, queue: queue,
      dragToMaximize: preferences.dragToMaximize, focus: focusIndicator, resolve: service.dropTarget
    ) { [weak self] sample in
      guard let self, self.mouseReleased(at: sample.point, option: sample.option) else { return }
      self.schedule()
    }
  }

  private func mouseReleased(at point: CGPoint, option: Bool) -> Bool {
    dropPreview.cancel()
    guard let start = mouseDown else { return false }
    mouseDown = nil
    dragging = false
    guard !paused, !busy, !recovering, !topology.settling else { return false }
    guard abs(start.x - point.x) > 2 || abs(start.y - point.y) > 2 else {
      refreshFocus()
      return false
    }
    pendingDrag = WindowDrag(
      start: start, end: point,
      behavior: preferences.drag.withOption(option), resize: preferences.dragToResize,
      option: option, dragToMaximize: preferences.dragToMaximize)
    return true
  }

  private func stopWatching() {
    overviewTimer?.invalidate()
    overviewTimer = nil
    windowEvents.update([])
    timer?.invalidate()
    timer = nil
    if let mouseMonitor {
      NSEvent.removeMonitor(mouseMonitor)
      self.mouseMonitor = nil
    }
    forceScan = false
    stopDiscovery()
    cancelDrag()
  }

  private func stopDiscovery() {
    discoveryCheck?.cancel()
    discoveryCheck = nil
    discovery = WindowDiscovery()
  }

  private func retryDiscovery(found: Set<Int32>, missing: Set<WindowRef>) {
    discoveryCheck?.cancel()
    discoveryCheck = nil
    guard let retry = discovery.retry(found: found, missing: missing) else { return }
    let work = DispatchWorkItem { [weak self] in
      self?.discoveryCheck = nil
      guard let self, desktopSessionAvailable(), !self.paused, !self.needsAccess else { return }
      // If only a process is known, the cheap inventory comparison is enough.
      // Once the window is visible, its geometry can stay identical while AX
      // becomes ready. Bypass the five-second cache for that case.
      self.schedule(force: retry.inspect, delay: 0)
    }
    discoveryCheck = work
    DispatchQueue.main.asyncAfter(deadline: .now() + retry.delay, execute: work)
  }

  private func schedule(force: Bool = true, delay: TimeInterval = 0.045) {
    guard tiler != nil, !needsAccess, !paused, !topology.settling, !recovering else { return }
    forceScan = forceScan || force
    guard !busy, !schedulePending, !scanRunning else { return }
    schedulePending = true
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
      self.schedulePending = false
      guard let service = self.tiler, !self.needsAccess, !self.paused, !self.busy,
        !self.scanRunning,
        !self.topology.settling, !self.recovering,
        NSEvent.pressedMouseButtons == 0
      else { return }
      // Some title bars consume the release event in a nested drag loop.
      // Resolve the saved press before any scan can snap the tile back.
      if self.mouseDown != nil, let event = CGEvent(source: nil) {
        _ = self.mouseReleased(at: event.location, option: event.flags.contains(.maskAlternate))
      }
      let screens = self.state.spacing.screens
      let force = self.forceScan
      let drag = self.pendingDrag
      self.forceScan = false
      self.pendingDrag = nil
      self.overviewScreens = screens
      let overviewGeneration = self.overviewGeneration
      self.scanRunning = true
      self.queue.async {
        let previous = service.lastInspection
        let error = service.scan(screens, force: force, drag: drag)
        let scanReport = service.scanReport
        let overview = service.overviewID
        let inspected = previous != service.lastInspection
        let neighbors = inspected ? service.windowsWithNeighbors : nil
        let waiting = service.waitingDesktops
        let found = service.knownWindowPIDs
        let missing = service.missingVisible
        DispatchQueue.main.async {
          self.scanRunning = false
          guard service === self.tiler, !self.paused, !self.needsAccess else { return }
          guard self.overviewGeneration == overviewGeneration else {
            if !self.overviewVisible { self.schedule(delay: 0) }
            return
          }
          let previousWarning = self.state.prolongedOverview
          self.state.recordScan(scanReport)
          if previousWarning != self.state.prolongedOverview { self.refreshIcon() }
          let returningFromOverview = self.overviewVisible && overview == nil
          if overview != self.overviewID || returningFromOverview { self.overviewGeneration += 1 }
          self.overviewID = overview
          if overview != nil {
            self.beginOverview(self.focusIndicator.current)
            return
          }
          self.overviewVisible = false
          self.overviewReturn = nil
          if error == nil, inspected || self.discoveryCheck == nil {
            self.retryDiscovery(found: found, missing: missing)
          }
          if drag != nil, error != nil, self.pendingDrag == nil { self.pendingDrag = drag }
          if let error, self.status != error { self.report(error, error: true) }
          if let neighbors { self.windowsWithNeighbors = neighbors }
          if inspected, waiting.isEmpty, self.status == DeferredLayouts.message {
            self.report("Wahoo · \(self.preferences.layout.rawValue)")
          }
          if waiting != self.state.waitingDesktops {
            self.state.waitingDesktops = waiting
            self.state.layoutCheck = .idle
            self.refreshIcon()
          } else if force && self.state.layoutCheck == .checking && !self.forceScan {
            self.state.layoutCheck = waiting.isEmpty ? .idle : .waiting
          }
          if returningFromOverview || inspected || force || drag != nil { self.refreshFocus() }
          if self.forceScan { self.schedule() }
        }
      }
    }
  }

  private func perform(
    _ action: LayoutAction, expected: WindowRef? = nil,
    completion: ActionPort.Completion? = nil
  ) {
    guard !paused, !busy, !needsAccess, !topology.settling, !recovering, let service = tiler else {
      completion?("Wahoo is busy. Try again.")
      return
    }
    let screens = state.spacing.screens
    queue.async {
      let result = service.scan(screens, force: true, action: action, expected: expected)
      DispatchQueue.main.async {
        if let result { self.report(result, error: true) }
        completion?(result)
        self.refreshFocus()
      }
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    actionPort = nil
    configWatcher?.stop()
    settleScreens?.cancel()
    permissionTimer?.invalidate()
    stopWatching()
    keyboard.close()
    queue.sync { tiler?.stop() }
    trace("Wahoo stopped")
  }

  @objc private func switchMode(_ sender: NSMenuItem) {
    guard !busy, !paused, let requested = sender.representedObject as? TileLayout else { return }
    state.preferences.layout = requested
  }

  @objc private func pause(_ sender: NSMenuItem) { togglePause() }

  private func togglePause() {
    state.paused.toggle()
    if paused {
      queue.async {
        self.tiler?.unparkScroll()
        self.memory.cancelReturns()
      }
      stopDiscovery()
      keyboard.close()
      state.recordScan(.pending)
      state.waitingDesktops = []
      state.layoutCheck = .idle
      state.activeKeys = 0
      state.conflicts = []
      cancelDrag()
    } else {
      registerKeys()
      schedule()
    }
    refreshIcon()
    trace(paused ? "Paused" : "Resumed")
  }

  @objc private func moveWindow(_ sender: NSMenuItem) {
    guard let moveID else { return }
    desktop(sender.tag, move: true, expected: moveID)
  }

  @objc private func toggleWindow(_ sender: NSMenuItem) {
    guard let w = captured, !paused, !busy else { return }
    perform(.toggle, expected: w.ref)
  }

  @objc private func arrangeWindow(_ sender: NSMenuItem) {
    guard let w = captured, let command = sender.representedObject as? LayoutAction else { return }
    perform(command, expected: w.ref)
  }

  private func layoutCommands(_ state: Tiler.WindowCommands) -> NSMenu {
    let list = NSMenu()
    list.autoenablesItems = false
    func action(_ title: String, _ command: LayoutAction, _ enabled: Bool) {
      add(title, #selector(arrangeWindow(_:)), in: list, enabled: enabled).representedObject =
        command
    }
    if state.canMakePrimary { action("Make primary", .makePrimary, true) }
    action(state.maximized ? "Restore tile" : "Maximize tile", .maximize, state.canMaximize)
    list.addItem(.separator())
    for size in TileResize.allCases {
      action("Make tile " + size.rawValue, .resize(size), state.sizes.contains(size))
    }
    list.addItem(.separator())
    action("Undo layout change", .undo, state.canUndo)
    return list
  }

  private struct Edit {
    let rule: PlacementRule
    let remove: Bool
  }

  @objc private func editRule(_ sender: NSMenuItem) {
    guard let edit = sender.representedObject as? Edit, rulesReadable, !busy, !paused else {
      return
    }
    saveRule(edit.rule, remove: edit.remove)
  }

  private func saveRule(_ target: PlacementRule, remove: Bool) {
    guard rulesReadable else { return }
    var edited = rules
    edited.update(target, remove: remove)
    guard edited != rules else { return }
    var next = config.saved
    next.rules = edited
    do {
      try config.save(next)
    } catch {
      configFailure(error)
      return
    }
    state.configError = nil
    state.ruleError = nil
    state.rules = edited
    if let service = tiler {
      let updated = edited
      queue.async { service.setRules(updated) }
    }
    report(remove ? "Rule removed" : "Rule saved")
    schedule()
  }

  @objc private func reviewIssue(_ sender: NSMenuItem) {
    showSettings(sender)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.state.issue != nil else { return }
      self.state.showingIssue = true
    }
  }

  @discardableResult
  private func add(
    _ title: String, _ action: Selector? = nil, in list: NSMenu, enabled: Bool = true,
    submenu: NSMenu? = nil
  ) -> NSMenuItem {
    let entry = list.addItem(withTitle: title, action: action, keyEquivalent: "")
    entry.target = self
    entry.isEnabled = enabled && (action != nil || submenu != nil)
    entry.submenu = submenu
    return entry
  }

  private func short(_ text: String) -> String {
    let line = text.replacingOccurrences(of: "\n", with: " ")
    return line.count > 52 ? String(line.prefix(51)) + "…" : line
  }

  private func choices(for w: TileWindow, byTitle: Bool) -> NSMenu {
    let list = NSMenu()
    list.autoenablesItems = false
    let selected = rules.rule(for: w.name, byTitle: byTitle)?.placement
    if byTitle {
      add(short(w.name.title), in: list)
      list.addItem(.separator())
    }
    let appDefault = WindowName(app: w.name.app, bundle: w.name.bundle, title: "").defaultPlacement
    let pattern = byTitle ? rules.patternRule(for: w.name) : nil
    let inherited =
      byTitle
      ? pattern?.placement ?? rules.rule(for: w.name, byTitle: false)?.placement
        ?? w.name.defaultPlacement : appDefault
    let fallback =
      (pattern != nil ? "Use wildcard" : byTitle ? "Use app setting" : "Use default") + " · "
      + inherited.rawValue.capitalized
    let options: [(String, Placement?)] = [
      (fallback, nil), ("Always float", .float), ("Always tile", .tile),
    ]
    for (text, value) in options {
      let entry = add(text, #selector(editRule(_:)), in: list)
      entry.state = selected == value ? .on : .off
      entry.representedObject = Edit(
        rule: PlacementRule(
          app: w.name.app, key: w.name.key,
          title: byTitle ? w.name.title : nil, placement: value ?? inherited), remove: value == nil)
    }
    return list
  }

  private func savedRules() -> NSMenu {
    let saved = NSMenu()
    saved.autoenablesItems = false
    for rule in rules.entries.sorted(by: {
      $0.app.localizedCaseInsensitiveCompare($1.app) == .orderedAscending
    }) {
      let name = rule.app + (rule.label.map { " · " + short($0) } ?? "")
      let list = NSMenu()
      list.autoenablesItems = false
      let remove = add("Remove rule", #selector(editRule(_:)), in: list)
      remove.representedObject = Edit(rule: rule, remove: true)
      let entry = add(name + " · " + rule.placement.rawValue.capitalized, in: saved, submenu: list)
      entry.toolTip = rule.label
    }
    return saved
  }

  // The initial menu is always local. WindowServer, AX, the tiling worker and
  // other processes can all stall independently. Fill existing rows in place
  // when their data arrives so the menu never jumps under the pointer.
  private struct WindowRows {
    let context: NSMenuItem
    let move: NSMenuItem
    let toggle: NSMenuItem
    let arrange: NSMenuItem
    let app: NSMenuItem
    let title: NSMenuItem
  }

  func menuDidClose(_ menu: NSMenu) {
    menuGeneration += 1
    menuLookup?.cancel()
    menuLookup = nil
    loadingMenu = false
    if let pendingError, menu.items.first?.title == pendingError { self.pendingError = nil }
    // AppKit may deliver the selected action after the menu closes.
  }

  func menuNeedsUpdate(_ list: NSMenu) {
    menuGeneration += 1
    menuLookup?.cancel()
    let generation = menuGeneration
    loadingMenu = false
    captured = nil
    moveID = nil
    list.removeAllItems()
    list.autoenablesItems = false
    let front = NSWorkspace.shared.frontmostApplication
    let ready = !paused && !busy && !needsAccess && rulesReadable
    // The window row below already names the current desktop. Show a
    // separate header only for an action in progress or a problem.
    if let issue = state.issue {
      add(issue.title + "…", #selector(reviewIssue(_:)), in: list)
    } else if paused {
      add("Paused", in: list)
    } else if busy {
      add("Working…", in: list)
    } else if let pendingError {
      add(pendingError, in: list)
    }
    if !unavailable.isEmpty {
      let description =
        unavailable.count > 5
        ? "\(unavailable.count) shortcuts in use"
        : "Unavailable  " + unavailable.joined(separator: "  ")
      add(description, in: list).toolTip = unavailable.joined(separator: "  ")
    }
    if !list.items.isEmpty { list.addItem(.separator()) }
    let name = front?.localizedName ?? "App"
    let rows = WindowRows(
      context: add(front?.localizedName ?? "No visible window", in: list),
      move: add("Move focused window to", in: list, enabled: false, submenu: NSMenu()),
      toggle: add("Toggle floating", #selector(toggleWindow(_:)), in: list, enabled: false),
      arrange: add("Arrange window", in: list, enabled: false, submenu: NSMenu()),
      app: add("All \(name) windows", in: list, enabled: false, submenu: NSMenu()),
      title: add("This window title", in: list, enabled: false, submenu: NSMenu()))
    if ready, let front, front.activationPolicy == .regular {
      loadingMenu = true
      loadWindow(front, rows: rows, generation: generation)
    }
    if !rules.entries.isEmpty {
      add(
        "Saved rules (\(rules.entries.count))", in: list, enabled: ready && rulesReadable,
        submenu: savedRules())
    }
    list.addItem(.separator())
    for layout in TileLayout.allCases {
      let option = add(layout.rawValue, #selector(switchMode(_:)), in: list, enabled: ready)
      option.representedObject = layout
      option.state = layout == preferences.layout ? .on : .off
      option.toolTip = layout.hint(
        in: preferences.primaryPanes, direction: preferences.pinwheelDirection,
        scrollStyle: preferences.scrollStyle)
    }
    add(
      paused ? "Resume Wahoo" : "Pause Wahoo", #selector(pause(_:)), in: list,
      enabled: !busy && !needsAccess && rulesReadable)
    list.addItem(.separator())
    let settings = add("Settings…", #selector(showSettings(_:)), in: list)
    settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
    let quit = add(Installation.current.quitTitle, #selector(NSApplication.terminate(_:)), in: list)
    quit.target = NSApp
  }

  // Deliver while AppKit is tracking an open menu, including nested menus.
  private func updateRows(_ generation: Int, _ update: @escaping () -> Void) {
    RunLoop.main.perform(inModes: [.default, .eventTracking, .modalPanel]) { [weak self] in
      guard let self, self.menuGeneration == generation else { return }
      update()
    }
  }

  private func loadWindow(_ front: NSRunningApplication, rows: WindowRows, generation: Int) {
    let service = tiler
    let lookup = DispatchWorkItem { [weak self] in
      guard let self else { return }
      let spaces = nativeDesktops()
      let current = desktopWindows(front.processIdentifier)?.first(where: { $0.onscreen })
      let source = spaces.first(where: { $0.id == current?.spaces.first })
      let context = describeFrontWindow(front, window: current, spaces: spaces)
      self.updateRows(generation) {
        rows.context.title = context
        guard let current, let source, source.ordinary, current.spaces.count == 1 else { return }
        self.moveID = current.id
        let destinations = NSMenu()
        destinations.autoenablesItems = false
        for d in spaces where d.display == source.display {
          guard let number = d.number, number <= 9 else { continue }
          let option = self.add(
            "Desktop \(number)", #selector(Controls.moveWindow(_:)), in: destinations,
            enabled: d.id != source.id)
          option.tag = number
          option.state = d.id == source.id ? .on : .off
        }
        rows.move.submenu = destinations
        rows.move.isEnabled = !destinations.items.isEmpty
      }
      guard let current, source?.ordinary == true,
        let w = frontWindow(front, window: current, access: WindowAccess()), w.resizable
      else {
        self.updateRows(generation) { self.loadingMenu = false }
        return
      }
      self.updateRows(generation) {
        self.captured = w
        if let moves = rows.move.submenu, NSScreen.screens.count > 1 {
          if !moves.items.isEmpty { moves.addItem(.separator()) }
          let two = NSScreen.screens.count == 2
          for step in DisplayStep.allCases where !two || step == .next {
            let title = two ? "Other display" : step.rawValue.capitalized + " display"
            self.add(title, #selector(Controls.arrangeWindow(_:)), in: moves).representedObject =
              LayoutAction.display(step)
          }
          rows.move.isEnabled = true
        }
        if self.rulesReadable {
          rows.app.submenu = self.choices(for: w, byTitle: false)
          rows.app.isEnabled = true
          rows.title.submenu = self.choices(for: w, byTitle: true)
          rows.title.isEnabled = !w.name.title.isEmpty
          rows.title.toolTip = w.name.title
        }
      }
      let apply: (Tiler.WindowCommands?) -> Void = { options in
        self.updateRows(generation) {
          self.loadingMenu = false
          if let options {
            rows.toggle.title =
              options.placement == .float ? "Tile this window" : "Float this window"
            rows.toggle.isEnabled = true
            rows.arrange.submenu = self.layoutCommands(options)
            rows.arrange.isEnabled =
              options.canMaximize || options.canUndo || !options.sizes.isEmpty
          }
        }
      }
      if let service {
        self.queue.async { apply(service.commands(for: w.ref)) }
      } else {
        self.updateRows(generation) {
          apply(Tiler.WindowCommands(placement: self.rules.placement(for: w.name)))
        }
      }
    }
    menuLookup = lookup
    menuQueue.async(execute: lookup)
  }
}
