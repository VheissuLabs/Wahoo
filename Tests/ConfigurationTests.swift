import Cocoa

@MainActor
func checkConfiguration() throws {
  let manager = FileManager.default
  let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try manager.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? manager.removeItem(at: folder) }
  let suite = "wahoo.tests." + UUID().uuidString
  let store = UserDefaults(suiteName: suite)!
  defer { store.removePersistentDomain(forName: suite) }
  let oldRules = folder.appendingPathComponent("rules.json")

  let initial = Preferences.load(from: store, arguments: [])
  precondition(initial == Preferences() && initial.layout == .fib && initial.drag == .swap)
  precondition(initial.showFocusOutline && initial.showDropOutline && initial.outlineRGB == nil)
  precondition(!initial.hideFocusWhenAlone && initial.outlineOpacity == 100)
  store.set("Dwindle", forKey: "layout")
  store.set(60, forKey: "outlineOpacity")
  store.set(0x3366CC, forKey: "outlineRGB")
  store.set(["⌘⇧5", "⌥J", "unknown"], forKey: "disabledKeys")
  store.set(-20, forKey: "padding")
  store.set(120, forKey: "gap")
  let name = WindowName(app: "Example", bundle: "org.example.editor", title: "Project")
  var savedRules = Rules()
  savedRules.set(.float, for: name, byTitle: false)
  savedRules.set(.tile, for: name, byTitle: true)
  try savedRules.save(to: oldRules)
  let imported = try Configuration.legacy(from: store, rulesURL: oldRules, login: true)
  precondition(imported.preferences.layout == .dwindle && imported.preferences.openAtLogin)
  precondition(imported.preferences.disabledKeys == ["move.5", "focus.down"])
  precondition(imported.preferences.padding == 8 && imported.preferences.gap == 8)
  precondition(
    imported.preferences.outlineOpacity == 60 && imported.preferences.outlineRGB == 0x3366CC)
  precondition(imported.rules == savedRules)
  let root = folder.appendingPathComponent("dotfiles/wahoo")
  try manager.createDirectory(at: root, withIntermediateDirectories: true)
  let link = folder.appendingPathComponent("wahoo")
  try manager.createSymbolicLink(atPath: link.path, withDestinationPath: "dotfiles/wahoo")
  let real = root.appendingPathComponent("config.json")
  let file = ConfigurationFile(url: link.appendingPathComponent("config.json"))
  _ = try file.load(create: false) { imported }
  precondition(!manager.fileExists(atPath: real.path))
  _ = try file.load(create: true) { imported }
  let bytes = try Data(contentsOf: real)
  let loaded = try Configuration.decode(bytes)
  precondition(imported == loaded && !file.changedOnDisk)
  let again = try file.load(create: true) { preconditionFailure("Imported twice") }
  precondition(again == imported)
  let runtime = imported.preferences.overridingLayout(arguments: ["--fib"])
  var edited = runtime
  edited.padding = 23
  edited.gap = 0
  edited.drag = .float
  edited.dragToResize = false
  edited.showFocusOutline = false
  edited.hideFocusWhenAlone = true
  edited.refreshDock = false
  edited.showNumber = true
  edited.raycastCommands = true
  let lowerLeft = Hotkey.all.first { $0.id == "stack.left" }!
  edited.bind(lowerLeft, to: KeyChord("cmd+ctrl+u")!)
  edited.outlineColor = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 0.7)
  precondition(edited.outlineRGB == 0x3366CC && edited.outlineColor.alphaComponent == 1)
  try file.savePreferences(changing: runtime, to: edited)
  edited.layout = .dwindle
  let preserved = try file.read()
  precondition(preserved.preferences == edited && preserved.rules == savedRules)
  precondition(preserved.preferences.shortcuts["stack.left"]?.text == "ctrl+cmd+u")
  let attributes = try manager.attributesOfItem(atPath: real.path)
  precondition(attributes[.posixPermissions] as? Int == 0o600)
  precondition(preserved.preferences.showDropOutline && !preserved.preferences.showFocusOutline)
  for opacity in [0, 35, 100, 67] {
    var next = preserved
    next.preferences.outlineOpacity = opacity
    next.preferences.resetOutlineColor()
    next.preferences.showDropOutline = false
    next.preferences.showFocusOutline = true
    try file.save(next)
    let reread = try file.read()
    precondition(next == reread && next.preferences.outlineRGB == nil)
  }
  precondition(tryLink(link) == "dotfiles/wahoo")
  let linkedFile = folder.appendingPathComponent("stowed.json")
  try manager.createSymbolicLink(atPath: linkedFile.path, withDestinationPath: "wahoo/config.json")
  let stowed = ConfigurationFile(url: linkedFile)
  _ = try stowed.read()
  try stowed.save(imported)
  let identical = try Data(contentsOf: real)
  precondition(tryLink(linkedFile) == "wahoo/config.json" && identical == bytes)
  precondition(file.changedOnDisk)
  do {
    try file.save(preserved)
    preconditionFailure("Overwrote another editor's work")
  } catch is Configuration.Problem {}
  precondition((try? Data(contentsOf: real)) == bytes)
  let invalid = [
    "{", "[]", #"{"version":2}"#, #"{"unknown":42}"#, #"{"layout":"Typo"}"#,
    #"{"gap":41}"#, #"{"outlineOpacity":-1}"#, #"{"outlineOpacity":101}"#,
    ##"{"outlineColor":"#xyzxyz"}"##, #"{"disabledKeys":["Nope"]}"#,
    #"{"shortcuts":{"stack.left":"option+h"}}"#, #"{"shortcuts":{"typo":"ctrl+h"}}"#,
    #"{"shortcuts":{"stack.left":"shift+h"}}"#, #"{"shortcuts":{"stack.right":"ctrl+3"}}"#,
    #"{"rules":[{"app":"E","key":"ed","placement":"tile","typo":1}]}"#,
    #"{"rules":[{"app":"E","key":"ed","placement":"tile"},{"app":"E","key":"ed","placement":"float"}]}"#,
  ]
  for text in invalid {
    precondition((try? Configuration.decode(Data(text.utf8))) == nil, "Accepted \(text)")
  }
  var events = 0
  var rejected = 0
  let watcher = ConfigurationWatcher(url: linkedFile) {
    guard stowed.changedOnDisk else { return }
    do {
      try stowed.read()
      events += 1
    } catch { rejected += 1 }
  }
  defer { watcher.stop() }
  func wait(_ condition: () -> Bool) {
    let deadline = Date(timeIntervalSinceNow: 2)
    while !condition() && Date() < deadline {
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.025))
    }
    precondition(condition(), "Live config change did not arrive")
  }
  try Data("{".utf8).write(to: real, options: .atomic)
  wait { rejected > 0 }
  precondition(stowed.saved == imported)
  let valid = Data(#"{"layout":"Fib","gap":17,"shortcuts":{"stack.left":"ctrl+option+u"}}"#.utf8)
  try valid.write(to: real, options: .atomic)
  wait { events == 1 }
  precondition(stowed.saved.preferences.gap == 17 && stowed.saved.preferences.layout == .fib)
  precondition(stowed.saved.preferences.binding(for: lowerLeft).code == 32)
  let handle = try FileHandle(forWritingTo: real)
  try handle.truncate(atOffset: 0)
  try handle.write(contentsOf: bytes)
  try handle.close()
  wait { events == 2 }
  precondition(stowed.saved == imported)
  try stowed.save(preserved)
  RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
  precondition(events == 2 && stowed.saved == preserved)
  let broken = folder.appendingPathComponent("broken.json")
  try manager.createSymbolicLink(atPath: broken.path, withDestinationPath: "deleted.json")
  precondition((try? ConfigurationFile(url: broken).load(create: true) { imported }) == nil)
  precondition(tryLink(broken) == "deleted.json")
  print(
    "Settings migration, round trip, CLI override, both Stow link types, conflicts, invalid JSON and live reload passed"
  )
}

private func tryLink(_ url: URL) -> String? {
  try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)
}
