import Cocoa

let diagnostic = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/Wahoo.log")
let logLock = NSLock()
func trace(_ message: String) {
  guard !CommandLine.arguments.contains("--doctor") else { return }
  logLock.lock()
  defer { logLock.unlock() }
  let old = (try? String(contentsOf: diagnostic, encoding: .utf8)) ?? ""
  try? (old.suffix(6000) + "\(Date()) \(message)\n").write(
    to: diagnostic, atomically: true, encoding: .utf8)
}
func diagnosticConfiguration() -> Configuration {
  let file = ConfigurationFile()
  do {
    var loaded = try file.load(create: false) { try Configuration.legacy() }
    loaded.preferences = loaded.preferences.overridingLayout()
    return loaded
  } catch {
    print("Could not load config.json. \(error.localizedDescription)")
    exit(1)
  }
}

if CommandLine.arguments.dropFirst().first == "--list-actions" {
  for action in RaycastAction.all { print(action.id + "\t" + action.title) }
  exit(0)
}
if CommandLine.arguments.dropFirst().first == "--action" {
  guard CommandLine.arguments.count == 3, let action = RaycastAction.named(CommandLine.arguments[2])
  else {
    print("Choose one action from Wahoo --list-actions.")
    exit(2)
  }
  if let error = ActionPort.send(action) {
    print(error)
    exit(1)
  }
  exit(0)
}
if CommandLine.arguments.dropFirst().first == "--check-config" {
  let supplied = CommandLine.arguments.dropFirst(2).first
  let url = supplied.map { URL(fileURLWithPath: $0) } ?? ConfigurationFile.location
  do {
    let config = try ConfigurationFile(url: url).read()
    print(
      "Valid Wahoo config · \(config.preferences.layout.rawValue) · \(config.rules.entries.count) rules"
    )
    exit(0)
  } catch {
    print("Invalid Wahoo config. \(error.localizedDescription)")
    exit(1)
  }
}
if CommandLine.arguments.contains("--request-accessibility") {
  let host = NSApplication.shared
  host.setActivationPolicy(.accessory)
  DispatchQueue.main.async {
    trace("Accessibility setup opened")
    guard AccessPrompt.show() else {
      trace("Accessibility setup deferred")
      exit(2)
    }
    if AXIsProcessTrusted() {
      trace("Accessibility approved")
      exit(0)
    }
    trace("Waiting for Accessibility approval")
    _ = AccessPrompt.waitForApproval {
      trace("Accessibility approved")
      exit(0)
    }
  }
  host.run()
}

// These checks must run as the app launched by macOS. A shell invocation
// can inherit the terminal's Accessibility permission.
if CommandLine.arguments.contains("--verify-native") {
  let host = NSApplication.shared
  host.setActivationPolicy(.accessory)
  host.finishLaunching()
  let trusted = AXIsProcessTrusted()
  guard trusted else {
    trace("Native check · Accessibility approval required")
    exit(2)
  }
  let config = diagnosticConfiguration()
  let screens = config.preferences.resolvedSpacing().screens
  let access = WindowAccess()
  guard let rooms = Inventory(screens: screens),
    let snapshot = rooms.snapshot(access, rules: config.rules)
  else {
    trace("Native check · window inventory unavailable")
    exit(3)
  }
  let post = CGPreflightPostEventAccess()
  let ready = rooms.active.isDisjoint(with: snapshot.incomplete) && post && !rooms.areas.isEmpty
  let message =
    "Native check · AX=\(trusted) · post=\(post) · \(snapshot.windows.count) windows · \(snapshot.incomplete.count) incomplete desktops · \(ready ? "ready" : "pending")"
  trace(message)
  print(message)
  exit(ready ? 0 : 1)
}

if CommandLine.arguments.contains("--preview") {
  let access = WindowAccess()
  let configuration = diagnosticConfiguration()
  let spacing = configuration.preferences.resolvedSpacing()
  let screens = spacing.screens
  guard let inventory = Inventory(screens: screens),
    let snapshot = inventory.snapshot(access, rules: configuration.rules)
  else {
    print("Window inventory unavailable")
    exit(1)
  }
  let preferences = configuration.preferences
  var engine = TileEngine(
    layout: preferences.layout, gap: spacing.gap,
    desktopLayouts: preferences.desktopLayouts, primaryPanes: preferences.primaryPanes,
    pinwheelDirection: preferences.pinwheelDirection, scrollStyle: preferences.scrollStyle,
    recoverPaneSizes: Preferences.layoutOverride() == nil)
  engine.rules = configuration.rules
  let changes = engine.arrange(snapshot)
  print(
    "Read-only \(engine.layout.rawValue) preview ·", "Accessibility"
  )
  for w in snapshot.windows {
    let space = snapshot.numbers[w.board.space] ?? 0
    print(
      "Desktop", space, w.name.app, w.id, engine.placement(w, in: snapshot).rawValue,
      engine.layout(for: w.board, in: snapshot).rawValue,
      w.frame,
      snapshot.incomplete.contains(w.board)
        ? "layout deferred" : (changes[w.id].map { "→ \($0)" } ?? "unchanged"))
  }
  print("Unknown windows on", snapshot.incomplete.count, "desktops")
  let waiting = DeferredLayouts.details(
    for: snapshot.incomplete.intersection(snapshot.active), in: snapshot, coverage: access.coverage)
  for desktop in waiting { print("Waiting for window details on", desktop.label) }
  access.release()
  exit(0)
}

if CommandLine.arguments.contains("--doctor") {
  print("Installation:", Installation.current.rawValue)
  print("Accessibility:", AXIsProcessTrusted(), "Displays via SkyLight:", displays()?.count ?? 0)
  print("Enabled Mission Control number keys:", (1...9).filter { desktopKey($0) != nil })
  let prefs = diagnosticConfiguration().preferences
  print("Scroll style:", prefs.scrollStyle.rawValue)
  print("Pinwheel direction:", prefs.pinwheelDirection.rawValue)
  let spacing = prefs.resolvedSpacing()
  let mode = prefs.spacingEnabled ? prefs.spacingMode.rawValue : "off"
  let padding =
    prefs.spacingEnabled && !prefs.followsSystemMargins && prefs.edgePadding != nil
    ? spacing.padding.summary : "\(spacing.padding.top) pt"
  print(
    "Layout", prefs.layout.rawValue, "· spacing", mode, "· gap", Int(spacing.gap), "· padding",
    padding)
  print("Event posting allowed", CGPreflightPostEventAccess())
  print(
    "Desktop indices:",
    nativeDesktops().map {
      "\($0.number.map(String.init) ?? "fullscreen"):\($0.id)\($0.active ? "*" : "")"
    })
  if let active = NSWorkspace.shared.frontmostApplication {
    print("Front app:", active.localizedName ?? "unknown", "Dock pin:", dockPin(active))
    print("Desktop windows:", desktopWindows(active.processIdentifier) ?? [])
  }
  exit(0)
}

if CommandLine.arguments.dropFirst().first == "--move-focused" {
  guard CommandLine.arguments.count == 4, let window = ID(CommandLine.arguments[2]), window > 0,
    let number = Int(CommandLine.arguments[3]), (1...9).contains(number)
  else {
    print("Usage: Wahoo --move-focused <expected-window-id> <desktop-number>")
    exit(2)
  }
  let gui = NSApplication.shared
  let front = NSWorkspace.shared.frontmostApplication
  DispatchQueue.main.async {
    DispatchQueue.global(qos: .userInitiated).async {
      let result = moveAndFollow(number, app: front, expected: window)
      trace("CLI move · AX=\(AXIsProcessTrusted()) · \(result)")
      print(result)
      exit(result == "Desktop \(number)" ? 0 : 1)
    }
  }
  gui.run()
}

let app = NSApplication.shared
let controls = Controls()
if CommandLine.arguments.contains("--check-menu") {
  let configuration = diagnosticConfiguration()
  controls.state.preferences = configuration.preferences
  controls.state.rules = configuration.rules
  let menu = NSMenu()
  let begin = ProcessInfo.processInfo.systemUptime
  controls.menuNeedsUpdate(menu)
  print(
    String(format: "Menu built in %.2f ms", (ProcessInfo.processInfo.systemUptime - begin) * 1000))
  while controls.loadingMenu && ProcessInfo.processInfo.systemUptime - begin < 5 {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
  }
  precondition(
    menu.items.first { $0.title.hasPrefix("Layout") }?.submenu?.items.compactMap {
      $0.representedObject as? TileLayout
    } == TileLayout.allCases)
  for item in menu.items where !item.isSeparatorItem {
    print(item.title, item.submenu.map { "(\($0.items.count) choices)" } ?? "")
    if item.isEnabled && item.submenu == nil {
      precondition(item.action != nil && item.target != nil)
    }
  }
  WindowAccess().release()
  exit(0)
}
let managerLock: ManagerLock
do {
  guard ManagerLock.runningCopy == nil, let lock = try ManagerLock() else {
    print("Wahoo is already running. Quit the active copy before starting this one.")
    exit(0)
  }
  managerLock = lock
} catch {
  let message = "Could not lock the Wahoo application support folder. \(error.localizedDescription)"
  print(message)
  trace(message)
  exit(1)
}
if CommandLine.arguments.contains("--check-instance") {
  print("No other Wahoo manager is running.")
  exit(0)
}
app.delegate = controls
signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
termination.setEventHandler { app.terminate(nil) }
termination.resume()
withExtendedLifetime(managerLock) { app.run() }
