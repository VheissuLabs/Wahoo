import Foundation

// A tab, filename or terminal command can contain either word. Only match
// conventional panel titles, and never infer a panel from a browser tab.
func settingsTitle(_ title: String, app: String) -> Bool {
  title == "Settings" || title == "Preferences"
    || title == "\(app) Settings" || title == "\(app) Preferences"
}

func floats(_ app: String, title: String, isBrowser: Bool = false) -> Bool {
  !isBrowser && !["Yab", "Zen"].contains(app) && settingsTitle(title, app: app)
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
    // Rex renames its Settings window on every pane change. The client
    // shares the bundle, so an app-wide default would float both windows.
    if bundle == "com.superlogical.rex", title.hasPrefix("Settings - ") { return .float }
    return floats(app, title: title, isBrowser: isBrowser)
      ? .float : .tile
  }
}

struct PlacementRule: Codable, Equatable {
  var app: String
  var key: String
  var title: String?
  var placement: Placement
  var titlePattern: String? = nil

  var label: String? { titlePattern.map { "Wildcard · " + $0 } ?? title }
  // Terminal appends the current grid size to its title. A resize must not
  // drop an exact rule and restore the frame that made it match.
  private func matchesTitle(_ other: String?) -> Bool {
    if title == other { return true }
    guard key == "com.apple.Terminal", let title, let other else { return false }
    func stem(_ value: String) -> Substring? {
      guard let suffix = value.range(of: #" — [0-9]+×[0-9]+\z"#, options: .regularExpression),
        suffix.lowerBound != value.startIndex
      else { return nil }
      return value[..<suffix.lowerBound]
    }
    guard let saved = stem(title) else { return false }
    return saved == stem(other)
  }

  func sameTarget(as other: Self) -> Bool {
    key == other.key && matchesTitle(other.title) && titlePattern == other.titlePattern
  }

  static func validPattern(_ pattern: String) -> Bool {
    pattern.contains("*") && pattern.contains { $0 != "*" }
  }

  func matches(_ name: WindowName) -> Bool {
    guard key == name.key else { return false }
    guard let pattern = titlePattern else { return title == nil || matchesTitle(name.title) }
    // Anchor both ends and consume literal pieces in order. No regex syntax
    // or backtracking, even for titles containing punctuation and newlines.
    let parts = pattern.split(separator: "*", omittingEmptySubsequences: false)
    guard let first = parts.first, let last = parts.last, parts.count > 1,
      name.title.hasPrefix(first)
    else { return false }
    var remaining = name.title.dropFirst(first.count)
    guard remaining.hasSuffix(last) else { return false }
    remaining = remaining.dropLast(last.count)
    for part in parts.dropFirst().dropLast() where !part.isEmpty {
      guard let match = remaining.range(of: part) else { return false }
      remaining = remaining[match.upperBound...]
    }
    return true
  }
}

struct Rules: Codable, Equatable {
  private(set) var entries: [PlacementRule] = []

  func placement(for name: WindowName) -> Placement {
    rule(for: name, byTitle: true)?.placement ?? patternRule(for: name)?.placement
      ?? rule(for: name, byTitle: false)?.placement ?? name.defaultPlacement
  }

  func patternRule(for name: WindowName) -> PlacementRule? {
    var best: PlacementRule?
    var score = -1
    for rule in entries where rule.key == name.key {
      guard let pattern = rule.titlePattern, rule.matches(name) else { continue }
      let count = pattern.lazy.filter { $0 != "*" }.count
      if count > score || (count == score && pattern < (best?.titlePattern ?? "")) {
        best = rule
        score = count
      }
    }
    return best
  }

  func rule(for name: WindowName, byTitle: Bool) -> PlacementRule? {
    entries.last {
      $0.titlePattern == nil && ($0.title != nil) == byTitle && $0.matches(name)
    }
  }

  mutating func set(_ value: Placement?, for name: WindowName, byTitle: Bool) {
    if byTitle && name.title.isEmpty { return }
    let title = byTitle ? name.title : nil
    update(
      PlacementRule(app: name.app, key: name.key, title: title, placement: value ?? .tile),
      remove: value == nil)
  }

  // Keep older files with multiple sizes of one Terminal title readable.
  // The last match wins until the user replaces that title rule.
  mutating func appendFromFile(_ rule: PlacementRule) -> Bool {
    guard
      !entries.contains(where: {
        $0.key == rule.key && $0.title == rule.title && $0.titlePattern == rule.titlePattern
      })
    else { return false }
    entries.append(rule)
    return true
  }

  mutating func update(_ rule: PlacementRule, remove: Bool = false) {
    entries.removeAll { $0.sameTarget(as: rule) }
    if !remove { entries.append(rule) }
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
