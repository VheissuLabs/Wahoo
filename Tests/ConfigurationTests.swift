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
  try checkInstallation(in: folder)
  try checkDesktopDefaults(in: folder, store: store)

  let initial = Preferences.load(from: store, arguments: [])
  precondition(initial.workspaceMemory == .off)
  for mode in WorkspaceMode.allCases {
    let file = try Configuration.decode(Data("{\"workspaceMemory\":\"\(mode.rawValue)\"}".utf8))
    let bytes = try file.encoded()
    let fields = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
    let roundTrip = try Configuration.decode(bytes)
    precondition(file.preferences.workspaceMemory == mode && roundTrip == file)
    precondition(fields["workspaceMemory"] as? String == (mode == .off ? nil : mode.rawValue))
  }
  for invalid in ["true", "null", "1", "\"sometimes\"", "{}"] {
    let bytes = Data("{\"workspaceMemory\":\(invalid)}".utf8)
    precondition((try? Configuration.decode(bytes)) == nil)
  }
  print("Workspace Memory defaults, explicit choices, invalid values and round trips passed")
  try checkSpacing(in: folder)
  let desktops = try Configuration.decode(
    Data(#"{"desktopLayouts":{"2":"Float","3":"Pinwheel","4":"Scroll"}}"#.utf8))
  precondition(desktops.preferences.desktopLayouts == [2: .float, 3: .pinwheel, 4: .scroll])
  let decoded = try Configuration.decode(desktops.encoded())
  precondition(decoded == desktops)
  precondition((try? Configuration.decode(Data(#"{"layout":"Float"}"#.utf8))) == nil)
  let mixed = try Configuration.decode(
    Data(#"{"layout":"Pinwheel","desktopLayouts":{"3":"Dwindle","5":"Pinwheel"}}"#.utf8))
  precondition(mixed.preferences.desktopLayouts == [3: .dwindle, 5: .pinwheel])
  let scroll = try Configuration.decode(
    Data(
      #"{"layout":"Scroll","scrollStyle":"fullWidth","desktopLayouts":{"2":"Scroll"},"shortcuts":{"layout.scroll":"ctrl+option+s"}}"#
        .utf8))
  let scrollCopy = try Configuration.decode(scroll.encoded())
  precondition(
    scrollCopy == scroll && scroll.preferences.layout == .scroll
      && scroll.preferences.scrollStyle == .fullWidth && mixed.preferences.scrollStyle == .columns
      && scroll.preferences.desktopLayouts[2] == .scroll)
  let oldLayout = folder.appendingPathComponent("old-layout.json")
  let oldBytes = Data(#"{"layout":"Fib","desktopLayouts":{"3":"Dwindle","5":"Fib"}}"#.utf8)
  try oldBytes.write(to: oldLayout)
  let oldFile = ConfigurationFile(url: oldLayout)
  let migrated = try oldFile.read()
  precondition(migrated == mixed && (try? Data(contentsOf: oldLayout)) == oldBytes)
  let updated = try migrated.encoded()
  let fields = try JSONSerialization.jsonObject(with: updated) as! [String: Any]
  precondition(fields["layout"] as? String == "Pinwheel")
  precondition(fields["desktopLayouts"] as? [String: String] == ["3": "Dwindle", "5": "Pinwheel"])
  let mixedCopy = try Configuration.decode(updated)
  precondition(mixedCopy == mixed)
  precondition(
    mixed.preferences.pinwheelDirection == .clockwise && fields["pinwheelDirection"] == nil)
  let reverse = try Configuration.decode(Data(#"{"pinwheelDirection":"mirrored"}"#.utf8))
  precondition(reverse.preferences.layout == .pinwheel)
  precondition(reverse.preferences.pinwheelDirection == .mirrored)
  let reverseCopy = try Configuration.decode(reverse.encoded())
  precondition(reverseCopy == reverse)
  let directionFile = ConfigurationFile(url: folder.appendingPathComponent("direction.json"))
  _ = try directionFile.load(create: true) { mixed }
  var editedDirection = mixed.preferences
  editedDirection.pinwheelDirection = .mirrored
  try directionFile.savePreferences(changing: mixed.preferences, to: editedDirection)
  let reloaded = try directionFile.read()
  precondition(reloaded.preferences == editedDirection)
  try directionFile.savePreferences(changing: editedDirection, to: mixed.preferences)
  precondition((try? Data(contentsOf: directionFile.url)) == updated)
  print("Pinwheel direction, partial settings, persistence and default-file compatibility passed")
  store.set("Fib", forKey: "layout")
  precondition(Preferences.load(from: store, arguments: []).layout == .pinwheel)
  var other = mixed.preferences
  other.layout = .dwindle
  for flag in ["--pinwheel", "--fib"] {
    let overridden = other.overridingLayout(arguments: [flag])
    precondition(overridden.layout == .pinwheel && overridden.desktopLayouts.isEmpty)
  }
  print("Pinwheel, legacy Fib settings, per-desktop overrides and both launch flags passed")
  let primary = try Configuration.decode(
    Data(
      """
      {"layout":"Tall", "desktopLayouts":{"2":"Wide","4":"Centered","7":"Fib"},
       "primaryPanes":{"Tall":{"position":"right"},"Wide":{"position":"bottom","percent":30},
                       "Centered":{"percent":70}},
       "shortcuts":{"layout.tall":"ctrl+option+t","layout.centered":"ctrl+option+c"},
       "disabledKeys":["layout.wide"]}
      """.utf8))
  let panes = primary.preferences.primaryPanes
  precondition(
    panes == [
      .tall: PrimaryPane(position: .right, percent: 60),
      .wide: PrimaryPane(position: .bottom, percent: 30),
      .centered: PrimaryPane(position: .center, percent: 70),
    ])
  precondition(primary.preferences.desktopLayouts == [2: .wide, 4: .centered, 7: .pinwheel])
  let primaryCopy = try Configuration.decode(primary.encoded())
  precondition(primaryCopy == primary)
  let normalized = try Configuration.decode(Data(#"{"primaryPanes":{"Tall":{"percent":60}}}"#.utf8))
  precondition(normalized == (try? Configuration.decode(Data("{}".utf8))))
  for mode in TileLayout.tilingLayouts {
    let launch = primary.preferences.overridingLayout(arguments: ["--" + mode.rawValue.lowercased()]
    )
    precondition(
      launch.layout == mode && launch.desktopLayouts.isEmpty && launch.primaryPanes == panes)
  }
  print("Primary layout defaults, positions, percentages, bindings, flags and overrides passed")
  let legacy = try String(decoding: Configuration().encoded(), as: UTF8.self)
  precondition(
    !legacy.contains("desktopLayouts") && !legacy.contains("edgePadding")
      && !legacy.contains("primaryPanes"))
  let plain = try Configuration.decode(Data(#"{"padding":19}"#.utf8))
  precondition(plain.preferences.screenPadding == .uniform(19))
  let custom = try Configuration.decode(
    Data(#"{"padding":19,"edgePadding":{"top":0,"right":32,"bottom":80,"left":9}}"#.utf8))
  precondition(custom.preferences.padding == 19 && custom.preferences.gap == initial.gap)
  precondition(
    custom.preferences.screenPadding
      == EdgePadding(top: 0, right: 32, bottom: 80, left: 9, unit: .points))
  var reverted = custom
  reverted.preferences.edgePadding = nil
  precondition(reverted == plain)
  let revertedFile = try String(decoding: reverted.encoded(), as: UTF8.self)
  precondition(!revertedFile.contains("edgePadding"))
  precondition(initial == Preferences() && initial.layout == .pinwheel && initial.drag == .swap)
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
  precondition(imported.preferences.shortcuts["move.5"]?.text == "shift+cmd+5")
  precondition(imported.preferences.padding == 8 && imported.preferences.gap == 8)
  precondition(
    imported.preferences.outlineOpacity == 60 && imported.preferences.outlineRGB == 0x3366CC)
  precondition(imported.rules == savedRules)
  let wild = try Configuration.decode(
    Data(
      #"{"rules":[{"app":"E","key":"ed","titlePattern":"Settings - *","placement":"float"}]}"#.utf8)
  )
  let roundTrip = try Configuration.decode(wild.encoded())
  precondition(roundTrip == wild)
  precondition(
    roundTrip.rules.placement(for: WindowName(app: "E", bundle: "ed", title: "Settings - Editor"))
      == .float)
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
  let runtime = imported.preferences.overridingLayout(arguments: ["--pinwheel"])
  var edited = runtime
  edited.padding = 23
  edited.edgePadding = EdgePadding(top: 10, right: 8, bottom: 12, left: 8, unit: .pixels)
  edited.gap = 0
  edited.drag = .float
  edited.dragToResize = false
  edited.dragToMaximize = true
  edited.doubleClickToMaximize = true
  edited.showFocusOutline = false
  edited.hideFocusWhenAlone = true
  edited.refreshDock = false
  edited.showNumber = true
  edited.raycastCommands = true
  let lowerLeft = Hotkey.all.first { $0.id == "stack.left" }!
  edited.bind(lowerLeft, to: KeyChord("cmd+ctrl+u")!)
  edited.bind(lowerLeft.secondary, to: KeyChord("ctrl+option+shift+left")!)
  edited.disabledKeys.insert(lowerLeft.secondary.id)
  edited.outlineColor = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 0.7)
  precondition(edited.outlineRGB == 0x3366CC && edited.outlineColor.alphaComponent == 1)
  try file.savePreferences(changing: runtime, to: edited)
  edited.layout = .dwindle
  let preserved = try file.read()
  precondition(preserved.preferences == edited && preserved.rules == savedRules)
  precondition(preserved.preferences.shortcuts["stack.left"]?.text == "ctrl+cmd+u")
  precondition(
    preserved.preferences.shortcuts["second.stack.left"]?.text == "ctrl+option+shift+left")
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
    #"{"spacingEnabled":"false"}"#, #"{"spacingEnabled":1}"#, #"{"spacingEnabled":null}"#,
    #"{"spacingMode":false}"#, #"{"spacingMode":"auto"}"#, #"{"spacingMode":null}"#,
    #"{"spacingEnabled":false,"gap":-1}"#, #"{"spacingMode":"macOS","padding":41}"#,
    #"{"scrollStyle":null}"#, #"{"scrollStyle":"invalid"}"#,
    #"{"pinwheelDirection":null}"#, #"{"pinwheelDirection":"reverse"}"#,
    #"{"pinwheelDirection":true}"#, #"{"pinwheelDirection":["clockwise"]}"#,
    #"{"primaryPanes":null}"#, #"{"primaryPanes":[]}"#, #"{"primaryPanes":{"Tall":false}}"#,
    #"{"primaryPanes":{"Tall":{"position":"top"}}}"#,
    #"{"primaryPanes":{"Wide":{"position":"right"}}}"#,
    #"{"primaryPanes":{"Centered":{"position":"left"}}}"#, #"{"primaryPanes":{"Pinwheel":{}}}"#,
    #"{"primaryPanes":{"Dwindle":{}}}"#, #"{"primaryPanes":{"Toll":{"percent":52}}}"#,
    #"{"primaryPanes":{"Tall":{"size":60}}}"#, #"{"primaryPanes":{"Wide":{"percent":true}}}"#,
    #"{"primaryPanes":{"Tall":{"percent":71}}}"#, #"{"primaryPanes":{"Wide":{"percent":29}}}"#,
    #"{"primaryPanes":{"Tall":{"percent":40.5}}}"#, #"{"primaryPanes":{"Wide":{"percent":"52"}}}"#,
    #"{"primaryPanes":{"Wide":{"position":null}}}"#, #"{"primaryPanes":{"Tall":{"percent":null}}}"#,
    #"{"edgePadding":null}"#, #"{"edgePadding":[]}"#, #"{"edgePadding":8}"#,
    #"{"edgePadding":{"top":1,"bottom":2,"right":3}}"#,
    #"{"edgePadding":{"top":1,"bottom":2,"right":3,"left":4,"side":5}}"#,
    #"{"edgePadding":{"top":1,"bottom":2,"right":3,"left":4,"unit":"inch"}}"#,
    #"{"edgePadding":{"top":1,"bottom":2,"right":3,"left":4,"unit":null}}"#,
    #"{"edgePadding":{"top":-1,"bottom":2,"right":3,"left":4}}"#,
    #"{"edgePadding":{"top":1,"bottom":81,"right":3,"left":4}}"#,
    #"{"edgePadding":{"top":1,"bottom":2,"right":3.5,"left":4}}"#,
    #"{"edgePadding":{"top":1,"bottom":2,"right":3,"left":true}}"#,
    #"{"edgePadding":{"top":1,"bottom":"2","right":3,"left":4}}"#,
    #"{"desktopLayouts":{"01":"Pinwheel"}}"#, #"{"desktopLayouts":{"0":"Pinwheel"}}"#,
    #"{"desktopLayouts":{"2":"Other"}}"#, #"{"desktopLayouts":null}"#,
    #"{"desktopLayouts":{"1":1}}"#, #"{"desktopLayouts":[]}"#,
    "{", "[]", #"{"version":2}"#, #"{"unknown":42}"#, #"{"layout":"Typo"}"#,
    #"{"gap":41}"#, #"{"outlineOpacity":-1}"#, #"{"outlineOpacity":101}"#,
    ##"{"outlineColor":"#xyzxyz"}"##, #"{"disabledKeys":["Nope"]}"#,
    #"{"shortcuts":{"stack.left":"option+h"}}"#, #"{"shortcuts":{"typo":"ctrl+h"}}"#,
    #"{"shortcuts":{"second.stack.left":"ctrl+option+shift+h"}}"#,
    #"{"shortcuts":{"second.swap.right":"option+h"}}"#,
    #"{"shortcuts":{"second.move.1":"ctrl+1"}}"#,
    #"{"shortcuts":{"second.move.1":"ctrl+b","second.move.2":"ctrl+b"}}"#,
    #"{"shortcuts":{"second.arrow.left":"cmd+option+f6"}}"#,
    #"{"shortcuts":{"second.toggleFloat":"option+left"},"disabledKeys":["arrow.left"]}"#,
    #"{"shortcuts":{"second.makePrimary":"shift+left"}}"#,
    #"{"shortcuts":{"stack.left":"shift+h"}}"#, #"{"shortcuts":{"stack.right":"ctrl+3"}}"#,
    #"{"rules":[{"app":"E","key":"ed","placement":"tile","typo":1}]}"#,
    #"{"rules":[{"app":"E","key":"ed","titlePattern":"***","placement":"tile"}]}"#,
    #"{"rules":[{"app":"E","key":"ed","titlePattern":"abc","placement":"tile"}]}"#,
    #"{"rules":[{"app":"E","key":"ed","titlePattern":null,"placement":"tile"}]}"#,
    #"{"rules":[{"app":"E","key":"ed","titlePattern":"x*","title":"x","placement":"tile"}]}"#,
    #"{"rules":[{"app":"E","key":"ed","titlePattern":"x*","placement":"tile"},{"app":"E","key":"ed","titlePattern":"x*","placement":"float"}]}"#,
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
  let valid = Data(
    """
    {"layout":"Pinwheel","pinwheelDirection":"mirrored","gap":17,
     "shortcuts":{"stack.left":"ctrl+option+u","second.stack.left":"ctrl+option+shift+left"},
     "desktopLayouts":{"4":"Wide"},"primaryPanes":{"Wide":{"position":"bottom","percent":64}},
     "edgePadding":{"top":18,"right":12,"bottom":26,"left":6,"unit":"px"}}
    """.utf8)
  try valid.write(to: real, options: .atomic)
  wait { events == 1 }
  precondition(stowed.saved.preferences.gap == 17 && stowed.saved.preferences.layout == .pinwheel)
  precondition(stowed.saved.preferences.pinwheelDirection == .mirrored)
  precondition(stowed.saved.preferences.desktopLayouts == [4: .wide])
  precondition(
    stowed.saved.preferences.primaryPanes == [.wide: PrimaryPane(position: .bottom, percent: 64)])
  precondition(
    stowed.saved.preferences.screenPadding
      == EdgePadding(top: 18, right: 12, bottom: 26, left: 6, unit: .pixels))
  let errors = rejected
  try Data(#"{"edgePadding":{"left":4}}"#.utf8).write(to: real, options: .atomic)
  wait { rejected > errors }
  precondition(stowed.saved.preferences.edgePadding?.top == 18 && events == 1)
  precondition(stowed.saved.preferences.pinwheelDirection == .mirrored)
  precondition(stowed.saved.preferences.binding(for: lowerLeft)?.code == 32)
  precondition(stowed.saved.preferences.binding(for: lowerLeft.secondary)?.code == 123)
  let prior = stowed.saved
  var off = prior
  off.preferences.spacingEnabled = false
  off.preferences.spacingMode = .macOS
  try off.encoded().write(to: real, options: .atomic)
  wait { events == 2 }
  precondition(stowed.saved == off && stowed.saved.preferences.resolvedSpacing() == .uniform(0))
  try valid.write(to: real, options: .atomic)
  wait { events == 3 }
  precondition(stowed.saved == prior)
  let handle = try FileHandle(forWritingTo: real)
  try handle.truncate(atOffset: 0)
  try handle.write(contentsOf: bytes)
  try handle.close()
  wait { events == 4 }
  precondition(stowed.saved == imported)
  try stowed.save(preserved)
  RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
  precondition(events == 4 && stowed.saved == preserved)
  let broken = folder.appendingPathComponent("broken.json")
  try manager.createSymbolicLink(atPath: broken.path, withDestinationPath: "deleted.json")
  precondition((try? ConfigurationFile(url: broken).load(create: true) { imported }) == nil)
  precondition(tryLink(broken) == "deleted.json")
  watcher.stop()
  try checkTransfers(file: stowed, exportFolder: folder, real: real, link: linkedFile)
  print(
    "Settings migration, round trip, CLI override, both Stow link types, conflicts, invalid JSON and live reload passed"
  )
}

private func checkDesktopDefaults(in folder: URL, store: UserDefaults) throws {
  let url = folder.appendingPathComponent("first-install.json")
  let file = ConfigurationFile(url: url)
  let rules = folder.appendingPathComponent("prior-rules.json")
  let fresh = try file.load(create: true) {
    try Configuration.legacy(from: store, rulesURL: rules)
  }
  precondition(fresh == Configuration() && fresh.preferences.enabledKeys.count == 24)
  let bytes = try Data(contentsOf: url)
  let doc = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
  let bindings = doc["shortcuts"] as! [String: String]
  precondition(doc["disabledKeys"] as? [String] == (1...9).map { "desktop.\($0)" })
  precondition(bindings.count == 9)
  for n in 1...9 { precondition(bindings["move.\(n)"] == "ctrl+shift+\(n)") }
  let reopened = try file.load(create: true) {
    preconditionFailure("Recreated the config on launch")
  }
  precondition(reopened == fresh)

  let previous = try Configuration.decode(Data("{}".utf8))
  precondition(previous.preferences == ShortcutPreset.classic.applying(to: Preferences()))
  precondition(previous.preferences.enabledKeys.count == 33)
  let login = try Configuration.legacy(from: store, rulesURL: rules, login: true)
  precondition(login.preferences.shortcuts == previous.preferences.shortcuts)
  try Rules().save(to: rules)
  let oldRules = try Configuration.legacy(from: store, rulesURL: rules)
  precondition(oldRules == previous)
  for text in [
    "{}", #"{"version":1,"shortcuts":{},"disabledKeys":[]}"#,
    #"{"disabledKeys":["desktop.4","move.2","arrow.down"]}"#,
    #"{"shortcuts":{"move.2":"ctrl+option+2","second.desktop.1":"ctrl+shift+2","focus.left":"ctrl+shift+3"},"disabledKeys":["desktop.2","move.2","arrow.up"]}"#,
  ] {
    let data = Data(text.utf8)
    try data.write(to: url)
    let existing = try file.load(create: true) { preconditionFailure("Lost existing shortcuts") }
    precondition((try? Data(contentsOf: url)) == data)
    let oldDoc = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let custom = oldDoc["shortcuts"] as? [String: String] ?? [:]
    let disabled = Set(oldDoc["disabledKeys"] as? [String] ?? [])
    let p = existing.preferences
    precondition(p.disabledKeys == disabled)
    for key in Hotkey.all {
      let expected = custom[key.id] ?? previous.preferences.binding(for: key)?.text
      precondition(p.binding(for: key)?.text == expected)
    }
    var edited = p
    edited.gap += 1
    try file.savePreferences(changing: p, to: edited)
    let reloaded = try file.read()
    precondition(reloaded.preferences == edited)
    let written = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    precondition(written["shortcuts"] as? [String: String] == custom)
  }
  print(
    "Fresh install, partial and classic configs, remapped and disabled keys, legacy data and unrelated saves passed"
  )
}

@MainActor
private func checkSpacing(in folder: URL) throws {
  let old = try Configuration.decode(
    Data(
      #"{"gap":16,"padding":7,"edgePadding":{"top":10,"right":6,"bottom":12,"left":8,"unit":"px"}}"#
        .utf8))
  let bytes = try old.encoded()
  let text = String(decoding: bytes, as: UTF8.self)
  precondition(!text.contains("spacingEnabled") && !text.contains("spacingMode"))
  let explicit = try Configuration.decode(
    Data(#"{"spacingEnabled":true,"spacingMode":"custom"}"#.utf8))
  precondition(explicit == (try? Configuration.decode(Data("{}".utf8))))
  let file = ConfigurationFile(url: folder.appendingPathComponent("spacing.json"))
  _ = try file.load(create: true) { old }
  var margin = 11
  var reads = 0
  let model = SettingsModel(old.preferences) {
    reads += 1
    return margin
  }
  model.preferencesChanged = { before, after in
    try! file.savePreferences(changing: before, to: after)
  }
  let custom = WindowSpacing(gap: 16, padding: old.preferences.edgePadding!)
  precondition(model.spacing == custom && reads == 0)
  model.preferences.spacingEnabled = false
  precondition(model.spacing == .uniform(0) && !model.refreshSystemMargin() && reads == 0)
  model.preferences.spacingEnabled = true
  precondition(model.spacing == custom)
  model.preferences.spacingMode = .macOS
  precondition(model.spacing == .uniform(11) && reads == 1)
  let matched = try Data(contentsOf: file.url)
  margin = 0
  precondition(model.refreshSystemMargin() && model.spacing == .uniform(0))
  precondition(!model.refreshSystemMargin() && (try? Data(contentsOf: file.url)) == matched)
  model.preferences.spacingEnabled = false
  let saved = try file.read()
  precondition(saved.preferences == model.preferences && saved.preferences.spacingMode == .macOS)
  margin = 17
  precondition(!model.refreshSystemMargin() && model.spacing == .uniform(0))
  model.preferences.spacingEnabled = true
  precondition(model.spacing == .uniform(17))
  model.preferences.spacingMode = .custom
  precondition(model.spacing == custom && (try? Data(contentsOf: file.url)) == bytes)
  precondition(SystemMargins.points(enabled: false, amount: 12) == 0)
  precondition(SystemMargins.points(enabled: true, amount: 12) == 12)
  precondition(SystemMargins.points(enabled: nil, amount: nil) == 8)
  for invalid: NSNumber in [-1, 5000, 1.5, true] {
    precondition(SystemMargins.points(enabled: true, amount: invalid) == 8)
  }
  print("Spacing modes, system changes without writes and restoring custom pixel margins passed")
}

private func checkInstallation(in folder: URL) throws {
  let files = FileManager.default
  let room = folder.appendingPathComponent("test prefix/Caskroom")
  let cask = room.appendingPathComponent("wahoo/0.7.0")
  let bundle = folder.appendingPathComponent("Applications/Wahoo.app")
  let other = folder.appendingPathComponent("Downloads/Wahoo.app")
  for dir in [cask, bundle, other] {
    try files.createDirectory(at: dir, withIntermediateDirectories: true)
  }
  let record = cask.appendingPathComponent("Wahoo.app")
  precondition(Installation.detect(app: bundle, local: false, roots: [room]) == .direct)
  try files.createSymbolicLink(at: record, withDestinationURL: bundle)
  precondition(Installation.detect(app: bundle, local: false, roots: [room]) == .homebrew)
  precondition(Installation.detect(app: other, local: false, roots: [room]) == .direct)
  precondition(Installation.detect(app: bundle, local: true, roots: [room]) == .development)
  let alias = folder.appendingPathComponent("Wahoo.app")
  try files.createSymbolicLink(at: alias, withDestinationURL: bundle)
  precondition(Installation.detect(app: alias, local: false, roots: [room]) == .homebrew)
  try files.removeItem(at: bundle)
  precondition(Installation.detect(app: bundle, local: false, roots: [room]) == .direct)
  print(
    "Direct download, matching Homebrew receipt, other copy, aliases, local build and stale link passed"
  )
}

private func checkTransfers(file: ConfigurationFile, exportFolder: URL, real: URL, link: URL) throws
{
  let files = FileManager.default
  let exported = exportFolder.appendingPathComponent("Export with spaces.json")
  let invalid = exportFolder.appendingPathComponent("Broken.json")
  let original = file.saved
  let before = try Data(contentsOf: real)
  try file.export(to: exported)
  let exportedValue = try ConfigurationFile(url: exported).read()
  precondition(exportedValue == original)
  let attributes = try files.attributesOfItem(atPath: exported.path)
  precondition(attributes[.posixPermissions] as? Int == 0o600)
  let alias = exportFolder.appendingPathComponent("Alias.json")
  try files.linkItem(at: real, to: alias)
  for target in [real, link, alias] {
    do {
      try file.export(to: target)
      preconditionFailure("Export overwrote the active config")
    } catch is Configuration.Problem {}
  }
  try Data(#"{"shortcuts":{"move.1":"ctrl+1"}}"#.utf8).write(to: invalid)
  precondition((try? file.review(from: invalid)) == nil)
  let cancelled = try file.review(from: nil)
  precondition(cancelled.proposed == Configuration() && file.saved == original)
  precondition((try? Data(contentsOf: real)) == before)
  var changed = original
  changed.preferences.gap = 21
  try changed.encoded().write(to: real, options: .atomic)
  do {
    try file.apply(cancelled)
    preconditionFailure("Review overwrote an external edit")
  } catch is Configuration.Problem {}
  _ = try file.read()
  do {
    try file.apply(cancelled)
    preconditionFailure("Review overwrote a watcher reload")
  } catch is Configuration.Problem {}
  precondition(file.saved == changed)
  try file.apply(file.review(from: nil))
  precondition(file.saved == Configuration() && tryLink(link) == "wahoo/config.json")
  let imported = try file.review(from: exported)
  precondition(imported.proposed == original)
  // Only install the content the user actually reviewed.
  try changed.encoded().write(to: exported, options: .atomic)
  try file.apply(imported)
  precondition(file.saved == original && tryLink(link) == "wahoo/config.json")
  precondition((try? Data(contentsOf: real)) == before)
  try file.export(to: exported)
  precondition((try? Data(contentsOf: exported)) == before)
  print(
    "Private export, alias refusal, review, cancel, stale edits, reset and import through links passed"
  )
}

private func tryLink(_ url: URL) -> String? {
  try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)
}
