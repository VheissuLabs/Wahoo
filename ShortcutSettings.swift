import SwiftUI

// A preset is a one-time edit to ordinary shortcut fields. There is no
// hidden mode to override later UI or dotfile changes.
enum ShortcutPreset: String, CaseIterable, Identifiable {
  case wahoo = "Wahoo"
  case classic = "Classic"
  case vim = "Vim"
  case raycast = "Raycast"
  var id: Self { self }

  var summary: String {
    switch self {
    case .wahoo:
      "Switch desktops with Mission Control (⌃1–9) and move windows with ⌃⇧1–9. Focus with Option and H/J/K/L or arrows. Leave ⌘1–9 and ⇧⌘1–9 free."
    case .classic:
      "Use Wahoo’s original ⌘1–9 to switch desktops and ⇧⌘1–9 to move windows. These keys can take over browser tabs and screenshots. Focus with Option and H/J/K/L or arrows."
    case .vim:
      "Use Option with H/J/K/L for focus and add Shift to swap. Leave arrow keys free. Use Control–Option with numbers for desktops and add Shift to move windows."
    case .raycast:
      "Release all Wahoo shortcuts. Assign hotkeys in Raycast and enable commands separately in Wahoo’s Raycast pane. Tiling and mouse controls stay available."
    }
  }

  func applying(to original: Preferences) -> Preferences {
    var next = original
    next.shortcuts = [:]
    next.disabledKeys = []
    switch self {
    case .wahoo: next.disabledKeys = Hotkey.switchIDs
    case .classic: next.useClassicMoves()
    case .vim:
      next.disabledKeys = Set(ShortcutGroup.focus.actions.map { $0.secondary.id })
      for key in Hotkey.actions {
        if case .desktop(_, let move) = key.command, let code = key.chord?.code {
          let flags = controlKey | optionKey | (move ? shiftKey : 0)
          next.bind(key, to: KeyChord(code: code, flags: flags))
        }
      }
    case .raycast:
      next.disabledKeys = Set(next.assignedKeys.map(\.id))
    }
    return next
  }
}

struct PresetPreview: View {
  @ObservedObject var model: SettingsModel
  let preset: ShortcutPreset
  let dismiss: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Use the \(preset.rawValue) preset?").font(.headline)
      Text(preset.summary)
      Text(
        "This replaces custom and disabled shortcuts. It leaves your other settings and rules alone."
      )
      .foregroundStyle(.secondary)
      if let error = model.configError {
        Text(error).foregroundStyle(.orange)
      }
      HStack {
        Spacer()
        Button("Cancel", action: dismiss).keyboardShortcut(.cancelAction)
        Button("Apply Preset") {
          model.preferences = preset.applying(to: model.preferences)
          if model.configError == nil { dismiss() }
        }.keyboardShortcut(.defaultAction).disabled(model.configError != nil)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: 364).padding(20)
  }
}

enum ShortcutGroup: String, CaseIterable {
  case desktop = "Switch desktops"
  case move = "Move window and follow"
  case focus = "Focus a window"
  case swap = "Swap tiles"
  case stack = "Stack in a lower corner"
  case toggle = "Toggle floating"
  case resize = "Resize a tile"
  case changes = "Arrange window"
  case display = "Move between displays"
  case layouts = "Choose default layout"
  case app = "Wahoo Settings"

  init(_ hotkey: Hotkey) {
    switch hotkey.command {
    case .desktop(_, let move): self = move ? .move : .desktop
    case .layout(.toggle): self = .toggle
    case .layout(.stack): self = .stack
    case .layout(.swap): self = .swap
    case .layout(.focus): self = .focus
    case .settings: self = .app
    case .layout(.resize): self = .resize
    case .layout(.maximize), .layout(.undo), .layout(.makePrimary): self = .changes
    case .layout(.display): self = .display
    case .select: self = .layouts
    }
  }
  var actions: [Hotkey] { Hotkey.actions.filter { ShortcutGroup($0) == self } }
  var keys: [Hotkey] { actions.flatMap { [$0, $0.secondary] } }

  var legend: String {
    switch self {
    case .desktop: "⌘ 1–9"
    case .move: "⌃⇧ 1–9"
    case .focus: "⌥ H J K L    ·    ⌥ ← ↓ ↑ →"
    case .swap: "⌥⇧ H J K L"
    case .stack: "⌃⌥⇧ H L"
    case .toggle, .resize, .changes, .display, .layouts, .app: "Unassigned"
    }
  }
}

extension Hotkey {
  var slotLabel: String { isSecondary ? "Secondary" : "Primary" }

  func shortcutTitle(separator: String = " · ") -> String {
    let group = ShortcutGroup(self)
    return group.isQuick ? actionLabel : group.rawValue + separator + actionLabel
  }

  var actionLabel: String {
    switch command {
    case .settings: "Open Settings"
    case .select(let layout): layout.rawValue
    case .desktop(let number, _): "Desktop \(number)"
    case .layout(.toggle): "Toggle floating"
    case .layout(.resize), .layout(.maximize), .layout(.undo), .layout(.makePrimary),
      .layout(.display):
      name
    case .layout(.stack(let left)): left ? "Bottom left" : "Bottom right"
    case .layout(.focus(let direction)), .layout(.swap(let direction)):
      ["Left", "Down", "Up", "Right"][direction.rawValue]
    }
  }
}

// A single action goes directly in the two-column editor. Only groups
// with more than one action need a disclosure or a group switch.
extension ShortcutGroup {
  static let quick: [Self] = [.toggle, .app]
  static let windows: [Self] = [.focus, .swap, .stack, .resize, .changes, .layouts]
  static let desktops: [Self] = [.desktop, .move, .display]
  var isQuick: Bool { Self.quick.contains(self) }

  var hint: String? {
    switch self {
    case .desktop:
      "Mission Control handles ⌃1–9. Turn on a Wahoo shortcut here only if you want another way to switch desktops."
    case .move:
      "Move the focused window and follow it. Keep the matching ⌃1–9 shortcuts enabled in Mission Control."
    case .stack: "With three Pinwheel tiles, place the focused tile at the bottom of either column."
    case .layouts: "Desktops with their own layout keep it when you change the default."
    default: nil
    }
  }
}

struct ShortcutSettings: View {
  @ObservedObject var model: SettingsModel
  @Environment(\.settingsTarget) private var target
  @State private var expanded: Set<ShortcutGroup> = []
  @State private var editing: Hotkey?
  @State private var preset: ShortcutPreset?
  private var disabled: Set<String> { model.preferences.disabledKeys }
  private var missing: [Int] { model.missingDesktopKeys }

  var body: some View {
    GeometryReader { proxy in
      let width = min(172, max(126, (proxy.size.width - 268) / 2))
      Form {
        Section {
          HStack {
            Text(
              model.paused
                ? "Shortcuts paused"
                : "\(model.activeKeys) of \(model.preferences.enabledKeys.count) shortcuts active"
            )
            .monospacedDigit()
            Spacer()
            presets
          }.settingsTarget(.presets)
          if !model.conflicts.isEmpty {
            HStack {
              SettingsWarning("Already in use  " + model.conflicts.joined(separator: "   "))
              Spacer()
              Button("Retry") { model.retry?() }
            }
          }
        }
        Section {
          ForEach(ShortcutGroup.quick, id: \.self) { group in
            if let key = group.actions.first {
              action(key, width: width).settingsTarget(.shortcut(group))
            }
          }
          ForEach(ShortcutGroup.windows + ShortcutGroup.desktops, id: \.self) { group in
            shortcuts(group, width: width)
          }
        } header: {
          HStack(spacing: 8) {
            Text("Action").accessibilityAddTraits(.isHeader)
            Spacer()
            Text("Primary").frame(width: width).accessibilityAddTraits(.isHeader)
            Text("Secondary").frame(width: width).accessibilityAddTraits(.isHeader)
          }
        }
        Section {
          LabeledContent {
            Button("Keyboard Settings…", action: SetupSettings.openKeyboardSettings)
          } label: {
            Text("Mission Control")
            Text(
              model.desktopNumbers.isEmpty
                ? "Switch to an ordinary desktop to check your keys."
                : missing.isEmpty
                  ? "Control–number is ready for your current desktops."
                  : "Enable Switch to Desktop for \(missing.map(String.init).joined(separator: ", ")) under Keyboard Shortcuts → Mission Control."
            )
          }.settingsTarget(.missionControl)
        }
      }
      .formStyle(.grouped)
    }
    .onChange(of: target, initial: true) {
      if case .shortcut(let group) = target, !group.isQuick { expanded.insert(group) }
    }
    .sheet(item: $editing) { key in
      ShortcutRecorder(model: model, key: key) { editing = nil }
    }
    .sheet(item: $preset) { choice in
      PresetPreview(model: model, preset: choice) { preset = nil }
    }
  }

  private var presets: some View {
    Menu("Presets") {
      ForEach(ShortcutPreset.allCases) { choice in
        Button(choice.rawValue + "…") { preset = choice }
      }
      Divider()
      Button("Reset Keys") {
        var next = model.preferences
        next.shortcuts = [:]
        next.disabledKeys.formUnion(Hotkey.switchIDs)
        model.preferences = next
      }.disabled(model.preferences.shortcuts.isEmpty && Hotkey.switchIDs.isSubset(of: disabled))
      Button("Enable All") { model.preferences.disabledKeys = [] }.disabled(disabled.isEmpty)
    }.fixedSize()
  }

  private func shortcuts(_ group: ShortcutGroup, width: CGFloat) -> some View {
    let open = Binding(
      get: { expanded.contains(group) },
      set: { show in
        if show { expanded.insert(group) } else { expanded.remove(group) }
      })
    let assigned = group.keys.filter { model.preferences.binding(for: $0) != nil }
    let enabledCount = assigned.filter { !disabled.contains($0.id) }.count
    let conflict = assigned.contains {
      model.conflicts.contains(model.preferences.shortcuts[$0.id]?.label ?? $0.name)
    }
    let custom = assigned.contains { model.preferences.shortcuts[$0.id] != nil }
    let summary: String
    if group == .desktop && enabledCount == 0 {
      summary = "⌃ 1–9 · macOS"
    } else if enabledCount < assigned.count {
      summary = "\(enabledCount) of \(assigned.count) on"
    } else if group == .move
      && assigned.allSatisfy({
        $0.classicMove == model.preferences.binding(for: $0)
      })
    {
      summary = "⇧⌘ 1–9"
    } else {
      summary = custom ? "\(assigned.count) assigned" : group.legend
    }
    // Keep the switch and editors outside the disclosure label. SwiftUI
    // combines interactive descendants of a label into the triangle's AX node.
    return Group {
      HStack(spacing: 12) {
        DisclosureGroup(isExpanded: open) {
          EmptyView()
        } label: {
          HStack(spacing: 10) {
            Text(group.rawValue).layoutPriority(1)
            Spacer(minLength: 0)
            if conflict {
              Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                .help("A shortcut in this group is already in use")
            }
            if !open.wrappedValue {
              Text(summary).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
          }
        }
        .accessibilityIdentifier("expand." + group.rawValue)
        .accessibilityAction { open.wrappedValue.toggle() }
        if !assigned.isEmpty {
          let selection = enabled(assigned)
          Toggle(group.rawValue, isOn: selection)
            .labelsHidden().toggleStyle(.switch)
            .accessibilityAction { selection.wrappedValue.toggle() }
            .help("Enable or disable all assigned shortcuts in this group")
        }
      }.settingsTarget(.shortcut(group))
      if open.wrappedValue {
        if let hint = group.hint {
          Text(hint).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true).padding(.leading, 20)
        }
        ForEach(group.actions) { key in
          action(key, width: width).padding(.leading, 20)
        }
      }
    }
  }

  private func action(_ key: Hotkey, width: CGFloat) -> some View {
    HStack(spacing: 8) {
      Text(key.actionLabel).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      bindingButton(key).frame(width: width)
      bindingButton(key.secondary).frame(width: width)
    }
  }

  private func bindingButton(_ key: Hotkey) -> some View {
    // The display order is the same as the recorder. Check conflicts
    // against the registration label, including legacy modifier order.
    let label = model.preferences.binding(for: key)?.label
    let action = key.shortcutTitle(separator: " ")
    let title = key.isSecondary ? "Secondary " + action : action
    let conflict =
      label != nil
      && model.conflicts.contains(model.preferences.shortcuts[key.id]?.label ?? key.name)
    return ShortcutBinding(
      key: key, label: label, title: title, conflict: conflict,
      enabled: enabled([key]), edit: { editing = key })
  }

  private func enabled(_ keys: [Hotkey]) -> Binding<Bool> {
    let ids = Set(keys.map(\.id))
    return Binding(
      get: { !ids.isSubset(of: disabled) },
      set: { on in
        model.preferences.disabledKeys = on ? disabled.subtracting(ids) : disabled.union(ids)
      })
  }
}

// Prefer individual keycaps. Fit rare four-modifier and keypad shortcuts
// without cutting off the key at the end of the combination.
private struct Keycaps: View {
  let label: String

  var body: some View {
    let modifiers = label.prefix { "⌃⌥⇧⌘".contains($0) }
    let name = String(label.dropFirst(modifiers.count))
    let keys = modifiers.map(String.init) + [name]
    ViewThatFits(in: .horizontal) {
      sequence(keys, compact: false)
      sequence(keys, compact: true)
      cap(Text(label).font(.callout.weight(.medium))).fixedSize()
      cap(
        VStack(spacing: 0) {
          if !modifiers.isEmpty { Text(modifiers) }
          Text(name).lineLimit(1).minimumScaleFactor(0.75)
        }.font(.caption)
      )
    }
  }

  private func sequence(_ keys: [String], compact: Bool) -> some View {
    HStack(spacing: 3) {
      ForEach(keys, id: \.self) { key in
        cap(Text(key), compact: compact)
      }
    }
    .font(compact ? .callout : .body)
    .fixedSize()
  }

  private func cap(_ content: some View, compact: Bool = false) -> some View {
    content.padding(.horizontal, compact ? 3 : 5).padding(.vertical, 2)
      .frame(minWidth: compact ? 18 : 22, minHeight: 21)
      .background(Color(nsColor: .controlColor), in: RoundedRectangle(cornerRadius: 4))
      .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
  }
}

private struct ShortcutBinding: View {
  let key: Hotkey
  let label: String?
  let title: String
  let conflict: Bool
  @Binding var enabled: Bool
  let edit: () -> Void

  private var helpText: String {
    if conflict, let label { return "\(label) is already in use" }
    let action = "Record the \(key.slotLabel.lowercased()) shortcut for \(key.shortcutTitle())"
    return [label, action].compactMap { $0 }.joined(separator: " · ")
  }

  var body: some View {
    HStack(spacing: 6) {
      if label != nil {
        Toggle(title, isOn: $enabled)
          .labelsHidden().toggleStyle(.checkbox)
          .help(
            "Enable or disable the \(key.slotLabel.lowercased()) shortcut for \(key.shortcutTitle())"
          )
      }
      Button(action: edit) {
        Group {
          if let label {
            Keycaps(label: label)
              .foregroundStyle(enabled ? Color.primary : Color.secondary)
          } else {
            Image(systemName: "plus.circle")
              .font(.title3).foregroundStyle(.secondary)
              .frame(minWidth: 44)
          }
        }
        .frame(minHeight: 24).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Change " + title)
      .accessibilityValue((label ?? "Unassigned") + (conflict ? ", in use" : ""))
      .accessibilityIdentifier("shortcut." + key.id)
      .accessibilityHint(Text("Record the \(key.slotLabel.lowercased()) shortcut"))
      .help(helpText)
      if conflict {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange).help(helpText)
      }
    }
  }
}

// Only capture keystrokes delivered to Wahoo while its recorder is open.
// Returning to another application or closing the sheet restores the bindings.
struct ShortcutRecorder: View {
  @ObservedObject var model: SettingsModel
  let key: Hotkey
  var available: (KeyChord) -> Bool = Keyboard.available
  let dismiss: () -> Void
  @State private var monitor: Any?
  @State private var candidate: KeyChord?
  @State private var clearing = false
  @State private var error: String?

  private var current: KeyChord? { model.preferences.binding(for: key) }
  private var guidance: String {
    if let current {
      if let standard = key.chord, standard != current {
        return "Current \(current.label)     Default \(standard.label)"
      }
      return "Current shortcut  \(current.label)"
    }
    return "Use Control, Option or Command with a key, or press a function key."
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text(key.shortcutTitle()).font(.headline).accessibilityAddTraits(.isHeader)
        Text(key.slotLabel + " shortcut").font(.callout).foregroundStyle(.secondary)
      }
      VStack(spacing: 9) {
        GroupBox {
          Group {
            if clearing {
              Text("Unassigned").foregroundStyle(.secondary)
            } else if let candidate {
              Keycaps(label: candidate.label)
                .accessibilityElement(children: .ignore).accessibilityLabel(candidate.label)
            } else {
              Label("Press a shortcut", systemImage: "keyboard").foregroundStyle(.secondary)
            }
          }
          .font(.body)
          .frame(maxWidth: .infinity, minHeight: 46)
        }
        if let error = error ?? model.configError {
          Label(error, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
        } else {
          Text(guidance).foregroundStyle(.secondary)
        }
      }
      .font(.callout).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
      HStack {
        if let standard = key.chord {
          Button("Restore Default") { offer(standard) }
            .disabled((candidate ?? current) == standard)
        } else if current != nil {
          Button("Clear Shortcut") {
            candidate = nil
            error = nil
            clearing = true
          }.disabled(clearing)
        }
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          if let candidate { offer(candidate) }
          guard clearing || candidate != nil else { return }
          guard error == nil else { return }
          var next = model.preferences
          if current == nil || clearing { next.disabledKeys.remove(key.id) }
          next.bind(key, to: candidate)
          model.preferences = next
          if model.configError == nil { dismiss() }
        }.keyboardShortcut(.defaultAction).disabled(
          !clearing && (candidate == nil || candidate == current))
      }
    }
    .frame(width: 372)
    .padding(20)
    .onAppear { start() }
    .onDisappear { stop() }
    .onReceive(
      NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)
    ) { _ in
      stop()
      dismiss()
    }
  }

  private func offer(_ value: KeyChord) {
    candidate = nil
    clearing = false
    if value.usedByMissionControl {
      error = "Leave \(value.label) available for Mission Control."
    } else if let owner = model.preferences.conflict(for: key, with: value) {
      if owner.command == key.command {
        error = "The \(owner.slotLabel.lowercased()) shortcut already uses \(value.label)."
      } else {
        error =
          "Already assigned to \(owner.shortcutTitle()) (\(owner.slotLabel.lowercased()))."
      }
    } else if value != current && !available(value) {
      error = "macOS or another app is using \(value.label). Try a different shortcut."
    } else {
      error = nil
      candidate = value
    }
  }

  private func start() {
    guard monitor == nil else { return }
    model.recordingChanged?(true)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      guard !event.isARepeat else { return nil }
      let plain = event.modifierFlags.intersection([.option, .command, .control, .shift]).isEmpty
      if plain && [53, 36, 48].contains(event.keyCode) { return event }
      if let chord = KeyChord(event: event) {
        offer(chord)
      } else {
        candidate = nil
        clearing = false
        error = "Use Control, Option or Command with a key, or press a function key."
      }
      return nil
    }
  }

  private func stop() {
    guard let monitor else { return }
    NSEvent.removeMonitor(monitor)
    self.monitor = nil
    model.recordingChanged?(false)
  }
}
