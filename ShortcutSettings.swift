import SwiftUI

// A preset is a one-time edit to ordinary shortcut fields. There is no
// hidden mode to override later UI or dotfile changes.
enum ShortcutPreset: String, CaseIterable, Identifiable {
  case wahoo = "Wahoo"
  case vim = "Vim"
  case raycast = "Raycast"
  var id: Self { self }

  var summary: String {
    switch self {
    case .wahoo:
      "Use Command with numbers for desktops, Option with H/J/K/L or arrows for focus, and Shift for moves and swaps."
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
    case .wahoo: break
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
    .frame(width: 370).padding(22)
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

  var symbol: String {
    switch self {
    case .desktop: "rectangle.3.group"
    case .move: "rectangle.portrait.and.arrow.forward"
    case .focus: "scope"
    case .app: "gearshape"
    case .swap: "arrow.left.arrow.right"
    case .stack: "square.split.2x1"
    case .toggle: "macwindow.on.rectangle"
    case .resize: "arrow.up.left.and.arrow.down.right"
    case .changes: "rectangle.3.group.fill"
    case .display: "display.2"
    case .layouts: "rectangle.split.2x2"
    }
  }

  var legend: [String] {
    switch self {
    case .desktop: ["⌘", "1–9"]
    case .move: ["⇧", "⌘", "1–9"]
    case .focus: ["⌥", "H J K L", "← ↓ ↑ →"]
    case .swap: ["⇧", "⌥", "H", "J", "K", "L"]
    case .toggle: ["⇧", "⌥", "Space"]
    case .stack: ["⌃", "⌥", "⇧", "H", "L"]
    case .resize, .changes, .display, .layouts, .app: ["Unassigned"]
    }
  }
}

extension Hotkey {
  var slotLabel: String { isSecondary ? "Secondary" : "Primary" }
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

private struct ShortcutHeading: View {
  let group: ShortcutGroup
  let open: Bool
  let assigned: Int
  let enabled: Int
  let conflict: Bool
  let legend: [String]

  var body: some View {
    HStack(spacing: 9) {
      Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
        .rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
        .frame(width: 10)
      Image(systemName: group.symbol).font(.system(size: 14, weight: .medium))
        .foregroundStyle(Color.accentColor).frame(width: 19)
      Text(group.rawValue).fontWeight(open ? .semibold : .regular)
      if conflict {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
          .help("A shortcut in this group is already in use")
      }
      if enabled > 0 && enabled < assigned {
        Text("\(enabled)/\(assigned)").font(.caption).foregroundStyle(.secondary)
      }
      Spacer(minLength: 2)
      if assigned == 0 {
        Text(open ? "Unassigned" : "Assign shortcuts")
          .font(.callout.weight(.medium))
          .foregroundStyle(open ? Color.secondary : Color.accentColor)
      } else {
        ShortcutLegend(legend: legend).opacity(enabled == 0 ? 0.62 : 1)
      }
    }.frame(minHeight: 42).contentShape(Rectangle())
  }
}

private struct ShortcutLegend: View {
  let legend: [String]
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 3) {
        ForEach(Array(legend.enumerated()), id: \.offset) { _, key in
          Text(key).font(.system(size: 12, weight: .medium, design: .rounded))
            .padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
            .background(SettingsSurface.canvas, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.13)))
        }
      }.fixedSize()
      Text("Custom").font(.callout).foregroundStyle(.secondary)
    }
  }
}

struct ShortcutSettings: View {
  @ObservedObject var model: SettingsModel
  @Environment(\.settingsTarget) private var target
  @State private var expanded: Set<ShortcutGroup> = []
  @State private var hover: ShortcutGroup?
  @State private var editing: Hotkey?
  @State private var preset: ShortcutPreset?
  private var disabled: Set<String> { model.preferences.disabledKeys }
  private var missing: [Int] {
    model.missingDesktopKeys
  }
  var body: some View {
    PaneHeader("Shortcuts") {
      Text(
        model.paused
          ? "Paused" : "\(model.activeKeys) of \(model.preferences.assignedKeys.count) active"
      )
      .foregroundStyle(.secondary).monospacedDigit()
      Menu("Presets") {
        ForEach(ShortcutPreset.allCases) { choice in
          Button(choice.rawValue + "…") { preset = choice }
        }
        Divider()
        Button("Reset Keys") { model.preferences.shortcuts = [:] }
          .disabled(model.preferences.shortcuts.isEmpty)
        Button("Enable All") { model.preferences.disabledKeys = [] }
          .disabled(disabled.isEmpty)
      }.fixedSize().settingsTarget(.presets)
    }
    SettingsScroll(spacing: 16) {
      if !model.conflicts.isEmpty {
        PreferenceBox {
          PreferenceRow("Already in use", model.conflicts.joined(separator: "   ")) {
            Button("Retry") { model.retry?() }
          }
        }
      }
      Text(
        "Each action can have two shortcuts. Open a group to record or disable either one."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      PreferenceBox {
        ForEach(ShortcutGroup.allCases, id: \.self) { group in
          if group != .desktop { Divider() }
          VStack(spacing: 0) { row(group) }.settingsTarget(.shortcut(group))
        }
      }
      PreferenceBox {
        PreferenceRow(
          "Mission Control",
          model.desktopNumbers.isEmpty
            ? "Switch to an ordinary desktop to check your keys."
            : missing.isEmpty
              ? "Control–number is ready for your current desktops."
              : "Enable Switch to Desktop for \(missing.map(String.init).joined(separator: ", ")) under Keyboard Shortcuts → Mission Control."
        ) {
          Button("Keyboard Settings…", action: SetupSettings.openKeyboardSettings)
        }
      }.settingsTarget(.missionControl)
    }
    .onChange(of: target, initial: true) {
      if case .shortcut(let group) = target { expanded.insert(group) }
    }
    .sheet(item: $editing) { key in
      ShortcutRecorder(model: model, key: key) { editing = nil }
    }
    .sheet(item: $preset) { choice in
      PresetPreview(model: model, preset: choice) { preset = nil }
    }
  }

  @ViewBuilder private func row(_ group: ShortcutGroup) -> some View {
    let keys = group.keys
    let assigned = keys.filter { model.preferences.binding(for: $0) != nil }
    let enabled = assigned.filter { !disabled.contains($0.id) }.count
    let customized = keys.contains { model.preferences.shortcuts[$0.id] != nil }
    let legend =
      customized ? keys.compactMap { model.preferences.binding(for: $0)?.label } : group.legend
    let open = expanded.contains(group)
    let conflict = assigned.contains {
      model.conflicts.contains(model.preferences.shortcuts[$0.id]?.label ?? $0.name)
    }
    HStack(spacing: 12) {
      Button {
        if open { expanded.remove(group) } else { expanded.insert(group) }
      } label: {
        ShortcutHeading(
          group: group, open: open, assigned: assigned.count, enabled: enabled,
          conflict: conflict, legend: legend)
      }.buttonStyle(.plain)
        .onHover { hover = $0 ? group : nil }
        .accessibilityLabel(group.rawValue + " " + legend.joined(separator: " "))
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .accessibilityHint(
          conflict ? "A shortcut is already in use" : "Show or hide individual shortcuts"
        )
        .accessibilityIdentifier("expand." + group.rawValue)
      if !assigned.isEmpty { toggle(assigned, title: group.rawValue) }
    }
    .background(
      Color.primary.opacity(hover == group ? 0.04 : 0),
      in: RoundedRectangle(cornerRadius: 7))
    if open { actions(group) }
  }

  @ViewBuilder private func actions(_ group: ShortcutGroup) -> some View {
    if group == .layouts {
      Text("Desktops with their own layout keep it when you change the default.")
        .font(.callout).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 47).padding(.bottom, 6)
    }
    if group == .stack {
      Text(
        "With three Pinwheel tiles, put the focused tile below another window on the chosen side."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 47).padding(.bottom, 6)
    }
    VStack(spacing: 8) {
      HStack(spacing: 12) {
        Spacer()
        Text("Primary").frame(width: 130)
        Text("Secondary").frame(width: 130)
      }
      .font(.caption.weight(.medium)).foregroundStyle(.secondary)
      ForEach(group.actions) { key in
        HStack(spacing: 12) {
          Text(key.actionLabel).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
          bindingButton(key)
          bindingButton(key.secondary)
        }
        .frame(minHeight: 28)
      }
    }
    .padding(.leading, 28).padding(.bottom, 13)
  }

  private func bindingButton(_ key: Hotkey) -> some View {
    let group = ShortcutGroup(key)
    let binding = model.preferences.binding(for: key)
    let label = binding.map { _ in model.preferences.shortcuts[key.id]?.label ?? key.name }
    let conflict = label.map { model.conflicts.contains($0) } ?? false
    let action = group.rawValue + " " + key.actionLabel
    let title = key.isSecondary ? "Secondary " + action : action
    return HStack(spacing: 7) {
      Button {
        editing = key
      } label: {
        if let label {
          // Keep the actual key visible even with four modifiers and a warning.
          ViewThatFits(in: .horizontal) {
            Text(label).fixedSize()
            Text(label).font(.caption).fixedSize()
            let modifiers = label.prefix { "⌃⌥⇧⌘".contains($0) }
            VStack(spacing: 0) {
              if !modifiers.isEmpty { Text(modifiers) }
              Text(label.dropFirst(modifiers.count)).lineLimit(1).minimumScaleFactor(0.75)
            }.font(.caption)
          }.monospacedDigit().frame(maxWidth: .infinity)
        } else if key.isSecondary {
          Label("Add", systemImage: "plus").foregroundStyle(Color.accentColor)
            .frame(maxWidth: .infinity)
        } else {
          Text("Record…").frame(maxWidth: .infinity)
        }
      }
      .overlay(alignment: .topLeading) {
        if conflict {
          Image(systemName: "exclamationmark.triangle.fill")
            .font(.caption).foregroundStyle(.orange)
            .background(.background, in: Circle()).offset(x: -6, y: -5)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
      }
      .accessibilityLabel("Change " + title)
      .accessibilityValue((label ?? "Unassigned") + (conflict ? ", in use" : ""))
      .accessibilityIdentifier("shortcut." + key.id)
      .help(
        conflict
          ? "\(label ?? "") is already in use"
          : [label, "Record the \(key.slotLabel.lowercased()) shortcut for \(key.actionLabel)"]
            .compactMap { $0 }.joined(separator: " · "))
      if binding != nil {
        toggle([key], title: title).controlSize(.small)
      }
    }.frame(width: 130)
  }

  private func toggle(_ keys: [Hotkey], title: String) -> some View {
    let group = Set(keys.map(\.id))
    return Toggle(
      title,
      isOn: Binding(
        get: { !group.isSubset(of: disabled) },
        set: { on in
          model.preferences.disabledKeys = on ? disabled.subtracting(group) : disabled.union(group)
        })
    ).labelsHidden().toggleStyle(.switch)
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
  private var title: String {
    let group = ShortcutGroup(key)
    return group == .toggle ? key.actionLabel : "\(group.rawValue) · \(key.actionLabel)"
  }

  var body: some View {
    VStack(spacing: 14) {
      VStack(spacing: 4) {
        Text(title).font(.headline)
        Text(key.slotLabel + " shortcut").font(.callout).foregroundStyle(.secondary)
      }
      Text(clearing ? "Unassigned" : (candidate?.label ?? "Press a shortcut"))
        .font(.system(size: 18, weight: .medium, design: .rounded))
        .foregroundStyle(candidate == nil ? Color.secondary : Color.primary)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor))
      if let error = error ?? model.configError {
        Text(error).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      } else {
        Text(
          "Current \(current?.label ?? "Unassigned")   ·   Default \(key.chord?.label ?? "Unassigned")"
        )
        .font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        if let standard = key.chord {
          Button("Restore Default") { offer(standard) }
            .disabled(current == standard && candidate == nil)
        } else {
          Button("Clear Shortcut") {
            candidate = nil
            error = nil
            clearing = true
          }.disabled(current == nil)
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
    .multilineTextAlignment(.center)
    .frame(width: 368)
    .padding(22)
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
          "Already assigned to \(ShortcutGroup(owner).rawValue) · \(owner.actionLabel) (\(owner.slotLabel.lowercased()))."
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
