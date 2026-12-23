import AppKit
import SwiftUI

// Search only Wahoo's own controls and bindings. In particular, don't index
// the user's rules, running apps, file paths, or window titles.
enum SettingsTarget: Hashable {
  case layouts, desktops, primary, spacing, mouse, outlines
  case rules, presets
  case shortcut(ShortcutGroup)
  case missionControl
  case raycast, scripts, actions
  case commands(CommandGroup)
  case command(String)
  case startup, displays, configuration, access, updates
  case setup, firstLayout
}

struct SettingsResult: Identifiable, Equatable {
  let id: SettingsTarget
  let page: SettingsPage
  let title: String
  private let keywords: String
  private var detail: String?

  var subtitle: String {
    if let detail { return "\(page.rawValue) · \(detail)" }
    if id == .layouts { return "Layout · Select Pinwheel to change direction" }
    return page.rawValue
  }

  init(_ id: SettingsTarget, _ page: SettingsPage, _ title: String, _ keywords: String) {
    self.id = id
    self.page = page
    self.title = title
    self.keywords = keywords
  }

  private static let sections: [Self] = [
    Self(
      .layouts, .layout, "Default layout",
      "pinwheel direction mirrored reverse clockwise dwindle preview windows pinwheelDirection"),
    Self(.desktops, .layout, "Desktop layouts", "spaces overrides desktopLayouts"),
    Self(
      .primary, .layout, "Primary layouts",
      "adjust panes tall wide centered size width height position primaryPanes"),
    Self(
      .spacing, .layout, "Spacing",
      "between windows gap gaps screen edges padding pixels points per edge edgePadding margins"),
    Self(.mouse, .layout, "Mouse", "drag swap tiles float option resize snap divider dragToResize"),
    Self(
      .outlines, .layout, "Outlines",
      "color opacity border focus drop target hide when alone single window showFocusOutline showDropOutline hideFocusWhenAlone outlineOpacity outlineColor"
    ),
    Self(.rules, .rules, "Float and tile apps", "always exact title add rule"),
    Self(
      .presets, .keys, "Shortcut presets",
      "keyboard hotkeys reset keys vim raycast enable all disabledKeys"),
    Self(
      .missionControl, .keys, "Mission Control", "keyboard settings control number switch desktops"),
    Self(.raycast, .raycast, "Enable Raycast commands", "raycastCommands"),
    Self(
      .scripts, .raycast, "Connect Raycast",
      "extensions add script directory copy folder path finder"),
    Self(.actions, .raycast, "Available actions", "commands browse scripts"),
    Self(
      .startup, .general, "Startup and menu bar",
      "launch open at login show desktop number switching showNumber openAtLogin"),
    Self(.displays, .general, "Displays", "connect monitor refresh dock refreshDock"),
    Self(
      .configuration, .general, "Configuration",
      "settings file config.json dotfiles show reload import export reset"),
    Self(
      .access, .general, "System access and diagnostics",
      "accessibility permissions view summary support log"),
    Self(.updates, .general, "Updates", "homebrew upgrade download release version brew"),
    Self(
      .setup, .setup, "Set up Wahoo",
      "accessibility permission mission control global shortcuts check again"),
    Self(.firstLayout, .setup, "Try your first layout", "getting started"),
  ]

  static func matching(_ query: String, preferences: Preferences) -> [Self] {
    let combination = query.contains("+") ? KeyChord(query) : nil
    let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
    guard !terms.isEmpty else { return [] }
    func matches(_ text: String) -> Bool {
      terms.allSatisfy { text.localizedStandardContains($0) }
    }

    var titles = [Self]()
    var related = [Self]()
    for entry in sections {
      if matches(entry.title) {
        titles.append(entry)
      } else if matches(entry.title + " " + entry.page.rawValue + " " + entry.keywords) {
        related.append(entry)
      }
    }

    // Match all the words against a single action. For example, a search
    // for "desktop 2" must not combine a number from an unrelated binding.
    for group in ShortcutGroup.allCases {
      let keys = group.keys.filter { key in
        let chord = preferences.binding(for: key)
        if let combination { return chord == combination }
        let name = preferences.shortcuts[key.id] == nil ? key.name : ""
        let words = [
          group.rawValue, "Shortcuts", key.id, key.slotLabel, key.actionLabel, name,
          chord?.label ?? "",
          chord?.text ?? "",
        ]
        return matches(words.joined(separator: " "))
      }
      guard let first = keys.first else { continue }
      var entry = Self(.shortcut(group), .keys, group.rawValue, "")
      if keys.allSatisfy({ $0.command == first.command }) {
        let labels = keys.compactMap { preferences.binding(for: $0)?.label }
        let label = labels.isEmpty ? "Unassigned" : labels.joined(separator: " or ")
        entry.detail = group == .toggle ? label : "\(first.actionLabel)  \(label)"
      }
      if matches(group.rawValue) { titles.append(entry) } else { related.append(entry) }
    }

    // A specific script leads to its command name. Broader searches show
    // one result per category, after the editable shortcuts.
    for group in CommandGroup.allCases {
      let hits = group.actions.filter { matches("Raycast \(group.rawValue) \($0.title)") }
      guard let first = hits.first else { continue }
      if hits.count == 1 {
        related.append(Self(.command(first.id), .raycast, first.title, ""))
      } else {
        related.append(Self(.commands(group), .raycast, group.rawValue, ""))
      }
    }
    return titles + related
  }
}

struct SettingsJump: Equatable {
  let id = UUID()
  let target: SettingsTarget
}

final class SettingsNavigation: NSObject, ObservableObject, NSSearchFieldDelegate {
  let field = NSSearchField()
  @Published private(set) var page: SettingsPage
  @Published private(set) var query = ""
  @Published private(set) var selected = 0
  @Published var jump: SettingsJump?
  private let model: SettingsModel

  init(model: SettingsModel, page: SettingsPage) {
    self.model = model
    self.page = page
    super.init()
    field.placeholderString = "Search settings"
    field.setAccessibilityLabel("Search settings")
    field.setAccessibilityIdentifier("settings.search")
    field.toolTip = "Find a setting or shortcut (⌘F)"
    field.recentsAutosaveName = nil
    field.maximumRecents = 0
    field.delegate = self
  }

  var searching: Bool { !query.isEmpty }
  var results: [SettingsResult] { SettingsResult.matching(query, preferences: model.preferences) }

  func show(_ page: SettingsPage, target: SettingsTarget? = nil) {
    if searching { cancel() }
    self.page = page
    jump = target.map { SettingsJump(target: $0) }
  }

  func open(_ result: SettingsResult) { show(result.page, target: result.id) }

  func cancel() {
    field.stringValue = ""
    query = ""
    selected = 0
    if field.currentEditor() != nil { field.window?.makeFirstResponder(nil) }
  }

  func controlTextDidChange(_ notification: Notification) {
    query = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    selected = 0
  }

  // Handle navigation only while this search field is being edited. No
  // event monitor, global shortcut registration, or saved search history.
  func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
    guard !textView.hasMarkedText() else { return false }
    switch command {
    case #selector(NSResponder.cancelOperation(_:)):
      cancel()
    case #selector(NSResponder.moveDown(_:)):
      selected = min(selected + 1, max(0, results.count - 1))
    case #selector(NSResponder.moveUp(_:)):
      selected = max(0, selected - 1)
    case #selector(NSResponder.insertNewline(_:)):
      let matches = results
      if matches.indices.contains(selected) { open(matches[selected]) }
    default:
      return false
    }
    return true
  }
}

struct SettingsSearchField: NSViewRepresentable {
  let field: NSSearchField
  func makeNSView(context: Context) -> NSSearchField { field }
  func updateNSView(_ nsView: NSSearchField, context: Context) {}
}

struct SettingsResults: View {
  @ObservedObject var navigation: SettingsNavigation
  let results: [SettingsResult]
  @State private var hover: SettingsTarget?

  var body: some View {
    VStack(spacing: 0) {
      PaneHeader("Search Results") {
        Text("\(results.count) " + (results.count == 1 ? "match" : "matches"))
          .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        Button("Done") { navigation.cancel() }
      }
      if results.isEmpty {
        ContentUnavailableView(
          "No settings found", systemImage: "magnifyingglass",
          description: Text("Try a setting, an action or a keyboard shortcut."))
      } else {
        ScrollViewReader { reader in
          SettingsScroll {
            ForEach(Array(results.enumerated()), id: \.element.id) { index, entry in
              let selected = index == navigation.selected
              Button {
                navigation.open(entry)
              } label: {
                HStack(spacing: 12) {
                  PageIcon(page: entry.page)
                  VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title).fontWeight(.medium)
                    Text(entry.subtitle).font(.callout).foregroundStyle(.secondary)
                  }
                  Spacer()
                  Image(systemName: selected ? "return" : "chevron.right")
                    .font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).frame(height: 54)
                .background(
                  selected
                    ? Color.accentColor.opacity(0.14)
                    : Color.primary.opacity(hover == entry.id ? 0.06 : 0),
                  in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .onHover { hover = $0 ? entry.id : nil }
              .accessibilityIdentifier("result." + entry.title)
              .accessibilityAddTraits(selected ? .isSelected : [])
              .id(index)
            }
          }
          .onChange(of: navigation.selected) { reader.scrollTo(navigation.selected) }
          .onChange(of: navigation.query) { reader.scrollTo(0, anchor: .top) }
        }
      }
    }
  }
}

private struct JumpTarget: EnvironmentKey {
  static let defaultValue: SettingsTarget? = nil
}

extension EnvironmentValues {
  var settingsTarget: SettingsTarget? {
    get { self[JumpTarget.self] }
    set { self[JumpTarget.self] = newValue }
  }
}

extension View {
  func settingsTarget(_ target: SettingsTarget) -> some View {
    modifier(SearchHighlight(target: target)).id(target)
  }
}

private struct SearchHighlight: ViewModifier {
  let target: SettingsTarget
  @Environment(\.settingsTarget) private var current

  func body(content: Content) -> some View {
    content.overlay {
      if current == target {
        RoundedRectangle(cornerRadius: 14)
          .strokeBorder(Color.accentColor.opacity(0.8), lineWidth: 2)
          .padding(-5).allowsHitTesting(false).accessibilityHidden(true)
      }
    }
  }
}
