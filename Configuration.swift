import Darwin
import Foundation

// A single versioned document for the settings that can travel between Macs.
// Runtime state such as window IDs, hotkey conflicts and AX consent stays local.
struct Configuration: Equatable {
  var preferences = Preferences()
  var rules = Rules()

  struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
  }

  private struct Document: Codable {
    let version: Int
    let layout: String
    let scrollStyle: String?
    let pinwheelDirection: String?
    let desktopLayouts: [String: String]?
    let primaryPanes: [String: PrimaryPane]?
    let spacingEnabled: Bool?
    let spacingMode: String?
    let gap, padding: Int
    let edgePadding: EdgePadding?
    let dragToMaximize, doubleClickToMaximize: Bool?
    let drag: String
    let dragToResize, showFocusOutline, showDropOutline, hideFocusWhenAlone: Bool
    let outlineColor: String
    let outlineOpacity: Int
    let refreshDock, showNumber, openAtLogin, raycastCommands: Bool
    let workspaceMemory: String?
    let disabledKeys: [String]
    let shortcuts: [String: String]
    let rules: [PlacementRule]
  }

  func encoded() throws -> Data {
    let p = preferences
    // Write the current moves explicitly so the same file also works in
    // earlier releases. Only their original Shift-Command moves are implicit.
    var shortcuts = p.shortcuts.mapValues(\.text)
    for key in Hotkey.actions {
      if let classic = key.classicMove, let chord = p.binding(for: key) {
        shortcuts[key.id] = chord == classic ? nil : chord.text
      }
    }
    let doc = Document(
      version: 1, layout: p.layout.rawValue,
      scrollStyle: p.scrollStyle == .columns ? nil : p.scrollStyle.rawValue,
      pinwheelDirection: p.pinwheelDirection == .clockwise ? nil : p.pinwheelDirection.rawValue,
      desktopLayouts: p.desktopLayouts.isEmpty
        ? nil
        : Dictionary(
          uniqueKeysWithValues: p.desktopLayouts.map { (String($0.key), $0.value.rawValue) }),
      primaryPanes: p.primaryPanes.isEmpty
        ? nil
        : Dictionary(uniqueKeysWithValues: p.primaryPanes.map { ($0.key.rawValue, $0.value) }),
      spacingEnabled: p.spacingEnabled ? nil : false,
      spacingMode: p.spacingMode == .custom ? nil : p.spacingMode.rawValue,
      gap: p.gap, padding: p.padding, edgePadding: p.edgePadding,
      dragToMaximize: p.dragToMaximize ? true : nil,
      doubleClickToMaximize: p.doubleClickToMaximize ? true : nil,
      drag: p.drag.rawValue, dragToResize: p.dragToResize, showFocusOutline: p.showFocusOutline,
      showDropOutline: p.showDropOutline, hideFocusWhenAlone: p.hideFocusWhenAlone,
      outlineColor: p.outlineRGB.map { String(format: "#%06X", $0) } ?? "accent",
      outlineOpacity: p.outlineOpacity, refreshDock: p.refreshDock, showNumber: p.showNumber,
      openAtLogin: p.openAtLogin, raycastCommands: p.raycastCommands,
      workspaceMemory: p.workspaceMemory == .off ? nil : p.workspaceMemory.rawValue,
      disabledKeys: p.disabledKeys.sorted(),
      shortcuts: shortcuts, rules: rules.entries)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(doc) + Data([10])
  }

  static func decode(_ data: Data) throws -> Self {
    // Allow partial files. Reject unknown fields so an older build can never
    // silently strip settings written by a newer one, or swallow a typo.
    guard let input = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      var fields = try JSONSerialization.jsonObject(with: Self().encoded()) as? [String: Any]
    else { throw Problem("Expected a JSON object in config.json.") }
    // Omit empty overrides when writing so an untouched file remains
    // readable by releases that predate these settings.
    fields["desktopLayouts"] = [String: String]()
    fields["scrollStyle"] = ScrollStyle.columns.rawValue
    fields["pinwheelDirection"] = PinwheelDirection.clockwise.rawValue
    fields["dragToMaximize"] = false
    fields["doubleClickToMaximize"] = false
    fields["spacingEnabled"] = true
    fields["spacingMode"] = SpacingMode.custom.rawValue
    fields["workspaceMemory"] = WorkspaceMode.off.rawValue
    // Partial files, including {}, predate the Mission Control defaults.
    // Treat an absent field exactly like its original empty value.
    fields["disabledKeys"] = [String]()
    fields["shortcuts"] = [String: String]()
    fields["primaryPanes"] = [String: Any]()
    if let value = input["primaryPanes"] {
      guard let overrides = value as? [String: Any] else {
        throw Problem("Use an object with Tall, Wide or Centered in primaryPanes.")
      }
      var panes = [String: [String: Any]]()
      for (name, raw) in overrides {
        guard let mode = TileLayout(rawValue: name), let defaults = mode.pane(),
          let settings = raw as? [String: Any],
          Set(settings.keys).isSubset(of: ["position", "percent"])
        else {
          throw Problem(
            "Check primaryPanes.\(name). Use position and percent for Tall, Wide or Centered.")
        }
        guard let side = (settings["position"] ?? defaults.position.rawValue) as? String,
          let position = PrimaryPane.Position(rawValue: side), mode.positions.contains(position)
        else {
          let choices = mode.positions.map(\.rawValue).joined(separator: " or ")
          throw Problem("Choose \(choices) for primaryPanes.\(name).position.")
        }
        guard let amount = (settings["percent"] ?? defaults.percent) as? NSNumber,
          CFGetTypeID(amount) != CFBooleanGetTypeID(), let percent = amount as? Int,
          PrimaryPane.range.contains(percent)
        else { throw Problem("Use a whole number from 30 to 70 for primaryPanes.\(name).percent.") }
        panes[name] = ["position": side, "percent": percent]
      }
      fields["primaryPanes"] = panes
    }
    if let layouts = input["desktopLayouts"], !(layouts is [String: String]) {
      throw Problem("Use a desktop number and a layout name for each entry in desktopLayouts.")
    }
    if let edges = input["edgePadding"] {
      let sides = ["top", "right", "bottom", "left"]
      guard var values = edges as? [String: Any],
        Set(values.keys).isSubset(of: sides + ["unit"])
      else { throw Problem("Use top, right, bottom, left and unit in edgePadding.") }
      for side in sides {
        guard let number = values[side] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
          let value = number as? Int, EdgePadding.range.contains(value)
        else {
          throw Problem(
            "Use a whole number from 0 to \(EdgePadding.range.upperBound) for edgePadding.\(side).")
        }
      }
      if values["unit"] == nil { values["unit"] = EdgePadding.Unit.points.rawValue }
      guard let unit = values["unit"] as? String, EdgePadding.Unit(rawValue: unit) != nil
      else { throw Problem("Choose pt or px for edgePadding.unit.") }
      fields["edgePadding"] = values
    }
    for (key, value) in input where key != "edgePadding" && key != "primaryPanes" {
      guard fields[key] != nil else { throw Problem("Unknown setting “\(key)”.") }
      fields[key] = value
    }
    let doc: Document
    do {
      doc = try JSONDecoder().decode(
        Document.self, from: JSONSerialization.data(withJSONObject: fields))
    } catch let DecodingError.typeMismatch(_, details) {
      let path = details.codingPath.map(\.stringValue).joined(separator: ".")
      throw Problem("Check the value of “\(path)” in config.json.")
    }
    guard doc.version == 1 else { throw Problem("Unsupported config version \(doc.version).") }
    guard let layout = TileLayout(savedName: doc.layout), layout != .float else {
      throw Problem("Choose Pinwheel, Dwindle, Tall, Wide, Centered or Scroll for layout.")
    }
    guard let name = doc.pinwheelDirection, let direction = PinwheelDirection(rawValue: name) else {
      throw Problem("Choose clockwise or mirrored for pinwheelDirection.")
    }
    guard let drag = DragBehavior(rawValue: doc.drag) else {
      throw Problem("Invalid drag behavior in config.json.")
    }
    guard let spacingEnabled = doc.spacingEnabled else {
      throw Problem("Use true or false for spacingEnabled.")
    }
    guard let mode = doc.spacingMode, let spacingMode = SpacingMode(rawValue: mode) else {
      throw Problem("Choose custom or macOS for spacingMode.")
    }
    guard Preferences.spacing.contains(doc.gap), Preferences.spacing.contains(doc.padding) else {
      throw Problem("Use 0–40 points for gap and padding.")
    }
    guard (0...100).contains(doc.outlineOpacity) else {
      throw Problem("Use 0–100 for outlineOpacity.")
    }
    guard Set(doc.disabledKeys).isSubset(of: Set(Hotkey.all.map(\.id))) else {
      throw Problem("Unknown shortcut in disabledKeys.")
    }
    var p = Preferences()
    p.layout = layout
    guard let style = doc.scrollStyle.flatMap(ScrollStyle.init(rawValue:)) else {
      throw Problem("Choose columns or fullWidth for scrollStyle.")
    }
    p.scrollStyle = style
    p.pinwheelDirection = direction
    for (key, name) in doc.desktopLayouts ?? [:] {
      guard let number = Int(key), number > 0, String(number) == key,
        let value = TileLayout(savedName: name)
      else {
        throw Problem("Use a positive desktop number and a valid layout in desktopLayouts.")
      }
      p.desktopLayouts[number] = value
    }
    for (name, pane) in doc.primaryPanes ?? [:] {
      if let mode = TileLayout(rawValue: name), mode.pane() != pane { p.primaryPanes[mode] = pane }
    }
    p.dragToMaximize = doc.dragToMaximize ?? false
    p.doubleClickToMaximize = doc.doubleClickToMaximize ?? false
    p.drag = drag
    p.spacingEnabled = spacingEnabled
    p.spacingMode = spacingMode
    p.gap = doc.gap
    p.padding = doc.padding
    p.edgePadding = doc.edgePadding
    p.dragToResize = doc.dragToResize
    p.showFocusOutline = doc.showFocusOutline
    p.showDropOutline = doc.showDropOutline
    p.hideFocusWhenAlone = doc.hideFocusWhenAlone
    if doc.outlineColor != "accent" {
      let digits = doc.outlineColor.dropFirst()
      guard doc.outlineColor.hasPrefix("#"), digits.count == 6, digits.allSatisfy(\.isHexDigit),
        let rgb = Int(digits, radix: 16)
      else { throw Problem("Use #RRGGBB or accent for outlineColor.") }
      p.outlineRGB = rgb
    }
    p.outlineOpacity = doc.outlineOpacity
    p.refreshDock = doc.refreshDock
    guard let name = doc.workspaceMemory, let memory = WorkspaceMode(rawValue: name) else {
      throw Problem("Choose off, stay, restore or follow for workspaceMemory.")
    }
    p.workspaceMemory = memory
    p.showNumber = doc.showNumber
    p.openAtLogin = doc.openAtLogin
    p.raycastCommands = doc.raycastCommands
    p.disabledKeys = Set(doc.disabledKeys)
    p.useClassicMoves()
    for (id, value) in doc.shortcuts {
      guard let key = Hotkey.all.first(where: { $0.id == id }), let chord = KeyChord(value)
      else { throw Problem("Invalid binding for “\(id)”.") }
      guard !chord.usedByMissionControl else {
        throw Problem("Leave \(chord.label) available for Mission Control.")
      }
      p.bind(key, to: chord)
    }
    for key in Hotkey.all {
      if let chord = p.binding(for: key), let other = p.conflict(for: key, with: chord) {
        throw Problem("“\(key.id)” and “\(other.id)” use the same shortcut.")
      }
    }
    var rules = Rules()
    let raw = input["rules"] as? [[String: Any]] ?? []
    for (index, rule) in doc.rules.enumerated() {
      if let pattern = rule.titlePattern {
        guard rule.title == nil, PlacementRule.validPattern(pattern) else {
          throw Problem(
            "Rule \(index + 1) needs a wildcard and literal text in titlePattern, without title.")
        }
      }
      guard !rule.app.isEmpty, !rule.key.isEmpty, rule.title?.isEmpty != true,
        raw.indices.contains(index),
        Set(raw[index].keys).isSubset(of: ["app", "key", "title", "titlePattern", "placement"]),
        raw[index]["titlePattern"] == nil || rule.titlePattern != nil,
        !rules.entries.contains(where: { $0.sameTarget(as: rule) })
      else { throw Problem("Invalid or duplicate window rule \(index + 1).") }
      rules.update(rule)
    }
    return Self(preferences: p, rules: rules)
  }

  static func legacy(
    from store: UserDefaults = .standard, rulesURL: URL = Rules.file, login: Bool = false
  ) throws -> Self {
    var preferences = Preferences.load(
      from: store, arguments: [],
      hasLegacyData: login || FileManager.default.fileExists(atPath: rulesURL.path))
    preferences.openAtLogin = login
    return try Self(preferences: preferences, rules: Rules.load(from: rulesURL))
  }
}

// Accessed on the main thread. Follow both a stowed directory and a linked
// config.json before atomically replacing its contents. Never replace a link.
final class ConfigurationFile {
  static var location: URL {
    let env = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"] ?? ""
    let base =
      env.hasPrefix("/")
      ? URL(fileURLWithPath: env, isDirectory: true)
      : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
    return base.appendingPathComponent("wahoo/config.json")
  }

  let url: URL
  private var lastRead: Data?
  private(set) var saved = Configuration()

  init(url: URL = ConfigurationFile.location) { self.url = url }

  var changedOnDisk: Bool {
    guard let lastRead, let bytes = try? Data(contentsOf: url) else { return true }
    return bytes != lastRead
  }

  @discardableResult
  func read() throws -> Configuration {
    let bytes = try Data(contentsOf: url)
    saved = try Configuration.decode(bytes)
    lastRead = bytes
    return saved
  }

  // Diagnostics use the same precedence as the app but never create files.
  func load(create: Bool, fallback: () throws -> Configuration) throws -> Configuration {
    let manager = FileManager.default
    if manager.fileExists(atPath: url.path) { return try read() }
    if (try? manager.destinationOfSymbolicLink(atPath: url.path)) != nil {
      throw Configuration.Problem("The config.json symlink has a missing target.")
    }
    let initial = try fallback()
    if create {
      let directory = url.deletingLastPathComponent()
      try manager.createDirectory(
        at: directory, withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      let data = try initial.encoded()
      try data.write(to: url, options: .withoutOverwriting)
      try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
      lastRead = data
    }
    saved = initial
    return initial
  }

  func savePreferences(changing old: Preferences, to new: Preferences) throws {
    var next = saved
    next.preferences = new
    // A command line override is only for this launch.
    if old.layout == new.layout { next.preferences.layout = saved.preferences.layout }
    if old.desktopLayouts == new.desktopLayouts {
      next.preferences.desktopLayouts = saved.preferences.desktopLayouts
    }
    try save(next)
  }

  func save(_ next: Configuration) throws {
    let target = url.resolvingSymlinksInPath()
    guard let lastRead, let current = try? Data(contentsOf: target), current == lastRead else {
      throw Configuration.Problem("Settings changed on disk. Reload the file before saving.")
    }
    guard saved != next else { return }
    let bytes = try next.encoded()
    try bytes.write(to: target, options: .atomic)
    self.lastRead = bytes
    saved = next
  }

  // Keep a review tied to the exact file that was open when the user
  // requested it. The watcher can load a different file while the sheet is up.
  struct Review: Identifiable {
    let id = UUID()
    let source: URL?
    let proposed: Configuration
    fileprivate let target: URL
    fileprivate let original: Data
  }

  func review(from source: URL?) throws -> Review {
    guard let lastRead, !changedOnDisk else {
      throw Configuration.Problem("Reload or repair config.json before replacing it.")
    }
    let proposed: Configuration
    if let source {
      let file = source.resolvingSymlinksInPath()
      guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
        throw Configuration.Problem("Choose a JSON file.")
      }
      proposed = try ConfigurationFile(url: file).read()
    } else {
      proposed = Configuration()
    }
    return Review(
      source: source, proposed: proposed,
      target: url.resolvingSymlinksInPath(), original: lastRead)
  }

  func apply(_ review: Review) throws {
    guard review.original == lastRead, review.target == url.resolvingSymlinksInPath() else {
      throw Configuration.Problem("Settings changed during review. Open a new review to continue.")
    }
    try save(review.proposed)
  }

  func export(to destination: URL) throws {
    guard lastRead != nil else { throw Configuration.Problem("Load a valid configuration first.") }
    let files = FileManager.default
    let target = destination.resolvingSymlinksInPath()
    let active = url.resolvingSymlinksInPath()
    let currentID = try? active.resourceValues(forKeys: [.fileResourceIdentifierKey])
      .fileResourceIdentifier
    let targetID = try? target.resourceValues(forKeys: [.fileResourceIdentifierKey])
      .fileResourceIdentifier
    guard target != active, currentID?.isEqual(targetID) != true,
      (try? files.destinationOfSymbolicLink(atPath: destination.path)) == nil
    else {
      throw Configuration.Problem(
        "Choose a separate file for export. Keep the active file and its links in place.")
    }
    // Create the private copy on the destination volume, then install it in
    // one rename. A failed export leaves any previous export untouched.
    let staging = try files.url(
      for: .itemReplacementDirectory, in: .userDomainMask,
      appropriateFor: target, create: true)
    defer { try? files.removeItem(at: staging) }
    let file = staging.appendingPathComponent("config.json")
    try saved.encoded().write(to: file, options: .withoutOverwriting)
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    guard rename(file.path, target.path) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}

// Editors and Git may replace a file, edit an inode in place, or switch a
// symlink. Watch both ends and re-arm after each burst of filesystem events.
final class ConfigurationWatcher {
  private let url: URL
  private let changed: () -> Void
  private var sources = [DispatchSourceFileSystemObject]()
  private var pending: DispatchWorkItem?

  init(url: URL, changed: @escaping () -> Void) {
    self.url = url
    self.changed = changed
    observe()
  }

  deinit { stop() }

  func stop() {
    pending?.cancel()
    pending = nil
    for source in sources { source.cancel() }
    sources.removeAll()
  }

  private func observe() {
    let directory = url.deletingLastPathComponent()
    let real = url.resolvingSymlinksInPath()
    let paths = Set(
      [
        real, real.deletingLastPathComponent(), directory,
        directory.deletingLastPathComponent(),
      ].map(\.path))
    for path in paths {
      let fd = open(path, O_EVTONLY | O_CLOEXEC)
      guard fd >= 0 else { continue }
      let source = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename, .revoke], queue: .main)
      source.setCancelHandler { close(fd) }
      source.setEventHandler { [weak self] in self?.schedule() }
      source.resume()
      sources.append(source)
    }
  }

  private func schedule() {
    pending?.cancel()
    let task = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.pending = nil
      self.stop()
      self.observe()
      self.changed()
    }
    pending = task
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: task)
  }
}
