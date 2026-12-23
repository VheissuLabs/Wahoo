import Cocoa
import Combine

// Store preferences individually so new options can keep their own defaults.
// A command-line layout override lasts for this launch only.
struct Preferences: Equatable {
  static let spacing = 0...40
  var layout: TileLayout = .fib
  var gap = Int(defaultGap)
  var padding = Int(defaultGap)
  var dragToResize = true
  var drag: DragBehavior = .swap
  var showFocusOutline = true
  var hideFocusWhenAlone = false
  var outlineOpacity = 100
  var showDropOutline = true
  // A missing custom color follows the system accent, including changes
  // made after launch. Save custom colors as opaque, portable sRGB values.
  private(set) var outlineRGB: Int?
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
  var disabledKeys: Set<String> = []

  static func load(
    from store: UserDefaults = .standard, arguments: [String] = CommandLine.arguments
  ) -> Self {
    var prefs = Self()
    if let name = store.string(forKey: "layout"), let layout = TileLayout(rawValue: name) {
      prefs.layout = layout
    }
    if arguments.contains("--fib") {
      prefs.layout = .fib
    } else if arguments.contains("--tile") || arguments.contains("--dwindle") {
      prefs.layout = .dwindle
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
    prefs.disabledKeys = Set(store.stringArray(forKey: "disabledKeys") ?? [])
      .intersection(Hotkey.all.map(\.name))
    return prefs
  }

  func save(changesFrom old: Self, to store: UserDefaults = .standard) {
    if layout != old.layout { store.set(layout.rawValue, forKey: "layout") }
    if gap != old.gap { store.set(gap, forKey: "gap") }
    if padding != old.padding { store.set(padding, forKey: "padding") }
    if showFocusOutline != old.showFocusOutline {
      store.set(showFocusOutline, forKey: "showFocusOutline")
    }
    if hideFocusWhenAlone != old.hideFocusWhenAlone {
      store.set(hideFocusWhenAlone, forKey: "hideFocusWhenAlone")
    }
    if outlineOpacity != old.outlineOpacity { store.set(outlineOpacity, forKey: "outlineOpacity") }
    if showDropOutline != old.showDropOutline {
      store.set(showDropOutline, forKey: "showDropOutline")
    }
    if outlineRGB != old.outlineRGB { store.set(outlineRGB, forKey: "outlineRGB") }
    if drag != old.drag { store.set(drag.rawValue, forKey: "drag") }
    if dragToResize != old.dragToResize { store.set(dragToResize, forKey: "dragToResize") }
    if refreshDock != old.refreshDock { store.set(refreshDock, forKey: "refreshDock") }
    if showNumber != old.showNumber { store.set(showNumber, forKey: "showNumber") }
    if disabledKeys != old.disabledKeys { store.set(disabledKeys.sorted(), forKey: "disabledKeys") }
  }

  var screens: [Region] { Region.screens(padding: CGFloat(padding)) }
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
  @Published var rulesReadable = true
  @Published var savingRule = false
  @Published var paused = false
  @Published var needsAccess = false
  @Published var activeKeys = 0
  @Published var conflicts: [String] = []
  @Published var desktopKeys = Set<Int>()
  var preferencesChanged: ((Preferences, Preferences) -> Void)?
  var setRule: ((PlacementRule, Bool) -> Void)?
  var togglePause: (() -> Void)?
  var retry: (() -> Void)?
  var requestAccess: (() -> Void)?

  init(_ preferences: Preferences = .load()) { self.preferences = preferences }

  func checkDesktopKeys() {
    desktopKeys = Set((1...9).filter { desktopKey($0) != nil })
  }
}
