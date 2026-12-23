import Cocoa
import Combine

// A command-line layout override lasts for this launch only.
struct Preferences: Equatable {
  static let spacing = 0...40
  var layout: TileLayout = .pinwheel
  var pinwheelDirection: PinwheelDirection = .clockwise
  var desktopLayouts: [Int: TileLayout] = [:]
  var primaryPanes: [TileLayout: PrimaryPane] = [:]
  var gap = Int(defaultGap)
  var padding = Int(defaultGap)
  var edgePadding: EdgePadding?
  var screenPadding: EdgePadding { edgePadding ?? .uniform(padding) }
  var dragToResize = true
  var drag: DragBehavior = .swap
  var showFocusOutline = true
  var hideFocusWhenAlone = false
  var outlineOpacity = 100
  var showDropOutline = true
  // A missing custom color follows the system accent, including changes
  // made after launch. Save custom colors as opaque, portable sRGB values.
  var outlineRGB: Int?
  var outlineColor: NSColor {
    get {
      guard let rgb = outlineRGB else { return .controlAccentColor }
      return NSColor(
        srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    set {
      guard let color = newValue.usingColorSpace(.sRGB) else { return }
      func byte(_ value: CGFloat) -> Int { Int((max(0, min(1, value)) * 255).rounded()) }
      outlineRGB =
        (byte(color.redComponent) << 16) | (byte(color.greenComponent) << 8)
        | byte(color.blueComponent)
    }
  }
  mutating func resetOutlineColor() { outlineRGB = nil }
  var refreshDock = true
  var showNumber = false
  var openAtLogin = false
  var raycastCommands = false
  var disabledKeys: Set<String> = []
  var shortcuts: [String: KeyChord] = [:]

  func binding(for key: Hotkey) -> KeyChord? { shortcuts[key.id] ?? key.chord }
  var assignedKeys: [Hotkey] { Hotkey.all.filter { binding(for: $0) != nil } }

  func conflict(for key: Hotkey, with chord: KeyChord) -> Hotkey? {
    Hotkey.all.first { $0.id != key.id && binding(for: $0) == chord }
  }

  mutating func bind(_ key: Hotkey, to chord: KeyChord?) {
    shortcuts[key.id] = chord == key.chord ? nil : chord
  }

  static func layoutOverride(arguments: [String] = CommandLine.arguments) -> TileLayout? {
    let flags = Set(arguments)
    return TileLayout.allCases.first {
      flags.contains("--" + $0.rawValue.lowercased())
        || ($0 == .pinwheel && flags.contains("--fib"))
        || ($0 == .dwindle && flags.contains("--tile"))
    }
  }

  func overridingLayout(arguments: [String] = CommandLine.arguments) -> Self {
    var result = self
    if let override = Self.layoutOverride(arguments: arguments) {
      result.layout = override
      result.desktopLayouts = [:]
    }
    return result
  }

  // Import older builds once, when there is no config.json yet.
  static func load(
    from store: UserDefaults = .standard, arguments: [String] = CommandLine.arguments
  ) -> Self {
    var prefs = Self()
    if let name = store.string(forKey: "layout"), let layout = TileLayout(savedName: name) {
      prefs.layout = layout
    }
    func points(_ key: String) -> Int {
      guard let value = store.object(forKey: key) as? Int, spacing.contains(value) else {
        return Int(defaultGap)
      }
      return value
    }
    prefs.gap = points("gap")
    prefs.padding = points("padding")
    prefs.showFocusOutline = store.object(forKey: "showFocusOutline") as? Bool ?? true
    prefs.hideFocusWhenAlone = store.bool(forKey: "hideFocusWhenAlone")
    if let opacity = store.object(forKey: "outlineOpacity") as? Int, (0...100).contains(opacity) {
      prefs.outlineOpacity = opacity
    }
    prefs.showDropOutline = store.object(forKey: "showDropOutline") as? Bool ?? true
    if let rgb = store.object(forKey: "outlineRGB") as? Int, (0...0xFFFFFF).contains(rgb) {
      prefs.outlineRGB = rgb
    }
    prefs.drag = store.string(forKey: "drag").flatMap(DragBehavior.init) ?? .swap
    prefs.dragToResize = store.object(forKey: "dragToResize") as? Bool ?? true
    prefs.refreshDock = store.object(forKey: "refreshDock") as? Bool ?? true
    prefs.showNumber = store.bool(forKey: "showNumber")
    let disabled = Set(store.stringArray(forKey: "disabledKeys") ?? [])
    prefs.disabledKeys = Set(Hotkey.all.filter { disabled.contains($0.name) }.map(\.id))
    return prefs.overridingLayout(arguments: arguments)
  }

  var screens: [Region] { Region.screens(padding: screenPadding) }
}

final class SettingsModel: ObservableObject {
  @Published var preferences: Preferences {
    didSet {
      guard oldValue != preferences else { return }
      preferencesChanged?(oldValue, preferences)
    }
  }
  @Published var rules = Rules()
  @Published var ruleError: String?
  @Published var configError: String?
  @Published var loginError: String?
  @Published var raycastError: String?
  var reloadConfig: (() -> Void)?
  var reviewConfig: ((URL?) throws -> ConfigurationFile.Review)?
  var applyReview: ((ConfigurationFile.Review) throws -> Void)?
  var exportConfig: ((URL) throws -> Void)?
  var recordingChanged: ((Bool) -> Void)?
  @Published var rulesReadable = true
  @Published var paused = false
  @Published var needsAccess = false
  @Published var waitingDesktops = [DeferredLayouts.Desktop]()
  enum LayoutCheck { case idle, checking, waiting }
  @Published var layoutCheck: LayoutCheck = .idle
  var checkLayout: (() -> Void)?
  @Published var showingIssue = false
  enum Issue {
    case accessibility, configuration, layout
    var label: String {
      switch self {
      case .accessibility: "Accessibility"
      case .configuration: "Config error"
      case .layout: "Check layout"
      }
    }
    var title: String {
      switch self {
      case .accessibility: "Accessibility access required"
      case .configuration: "Check config.json"
      case .layout: DeferredLayouts.message
      }
    }
  }
  var issue: Issue? {
    if needsAccess { return .accessibility }
    if !rulesReadable || configError != nil { return .configuration }
    if !paused && !waitingDesktops.isEmpty { return .layout }
    return nil
  }
  @Published var activeKeys = 0
  @Published var conflicts: [String] = []
  @Published var desktopKeys = Set<Int>()
  @Published var desktopNumbers = Set<Int>()
  @Published var layoutDesktops = Set<Int>()
  var missingDesktopKeys: [Int] {
    desktopNumbers.subtracting(desktopKeys).sorted()
  }
  var preferencesChanged: ((Preferences, Preferences) -> Void)?
  var setRule: ((PlacementRule, Bool) -> Void)?
  var togglePause: (() -> Void)?
  var retry: (() -> Void)?
  var requestAccess: (() -> Void)?

  init(_ preferences: Preferences = Preferences()) { self.preferences = preferences }

  func checkDesktopKeys() {
    layoutDesktops = Set(nativeDesktops().compactMap(\.number))
    desktopNumbers = layoutDesktops.filter { (1...9).contains($0) }
    desktopKeys = Set((1...9).filter { desktopKey($0) != nil })
  }
}
