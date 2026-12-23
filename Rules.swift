import Foundation

// The settings list and window classification share one catalog. Bundle
// identifiers also match localized names. Keep the aliases for older apps.
struct FloatingApp {
  let name: String
  let bundle: String
  let aliases: [String]

  init(_ name: String, _ bundle: String, _ aliases: [String] = []) {
    self.name = name
    self.bundle = bundle
    self.aliases = aliases
  }

  static let defaults = [
    FloatingApp("Finder", "com.apple.finder"),
    FloatingApp("Messages", "com.apple.MobileSMS"),
    FloatingApp("Slack", "com.tinyspeck.slackmacgap"),
    FloatingApp("Discord", "com.hnc.Discord"),
    FloatingApp(
      "Microsoft Teams", "com.microsoft.teams2", ["Microsoft Teams (work or school)", "Teams"]),
    FloatingApp("FaceTime", "com.apple.FaceTime"),
    FloatingApp("Telegram", "ru.keepcoder.Telegram"),
    FloatingApp("Zoom Workplace", "us.zoom.xos", ["zoom Workplace", "zoom.us"]),
    FloatingApp("Harvest", "com.getharvest.harvestxapp"),
    FloatingApp("1Password", "com.1password.1password"),
    FloatingApp("OrbStack", "dev.kdrag0n.MacVirt"),
    FloatingApp("LilyView", "com.softwareambience.lilyview"),
    FloatingApp("System Settings", "com.apple.systempreferences"),
  ]
  static let names = Set(defaults.flatMap { [$0.name] + $0.aliases })
  static let bundles = Set(defaults.map(\.bundle) + ["com.microsoft.teams"])
}

// A tab, filename or terminal command can contain either word. Only match
// conventional panel titles, and never infer a panel from a browser tab.
func settingsTitle(_ title: String, app: String) -> Bool {
  title == "Settings" || title == "Preferences"
    || title == "\(app) Settings" || title == "\(app) Preferences"
}

func floats(_ app: String, title: String, isBrowser: Bool = false) -> Bool {
  FloatingApp.names.contains(app)
    || (!isBrowser && !["Yab", "Zen"].contains(app) && settingsTitle(title, app: app))
}

enum Placement: String, Codable {
  case float, tile
}

struct WindowName: Equatable {
  let app: String
  let bundle: String
  let title: String
  var isBrowser = false
  var key: String { bundle.isEmpty ? "name:" + app : bundle }
  var defaultPlacement: Placement {
    FloatingApp.bundles.contains(bundle) || floats(app, title: title, isBrowser: isBrowser)
      ? .float : .tile
  }
}

struct PlacementRule: Codable, Equatable {
  var app: String
  var key: String
  var title: String?
  var placement: Placement

  func matches(_ name: WindowName) -> Bool {
    key == name.key && (title == nil || title == name.title)
  }
}

struct Rules: Codable, Equatable {
  private(set) var entries: [PlacementRule] = []

  func placement(for name: WindowName) -> Placement {
    rule(for: name, byTitle: true)?.placement ?? rule(for: name, byTitle: false)?.placement
      ?? name.defaultPlacement
  }

  func rule(for name: WindowName, byTitle: Bool) -> PlacementRule? {
    entries.first { $0.key == name.key && $0.title == (byTitle ? name.title : nil) }
  }

  mutating func set(_ value: Placement?, for name: WindowName, byTitle: Bool) {
    if byTitle && name.title.isEmpty { return }
    let title = byTitle ? name.title : nil
    entries.removeAll { $0.key == name.key && $0.title == title }
    if let value {
      entries.append(PlacementRule(app: name.app, key: name.key, title: title, placement: value))
    }
  }
  mutating func remove(_ rule: PlacementRule) { entries.removeAll { $0 == rule } }

  static var file: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Wahoo/rules.json")
  }
  static func load(from url: URL = file) throws -> Rules {
    guard FileManager.default.fileExists(atPath: url.path) else { return Rules() }
    return try JSONDecoder().decode(Rules.self, from: Data(contentsOf: url))
  }
  func save(to url: URL = file) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(self).write(to: url, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }
}
