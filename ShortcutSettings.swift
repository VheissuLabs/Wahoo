import SwiftUI

enum ShortcutGroup: String, CaseIterable {
  case desktop = "Switch desktops"
  case move = "Move window and follow"
  case focus = "Focus a window"
  case arrows = "Focus with arrow keys"
  case swap = "Swap tiles"
  case toggle = "Toggle floating"

  init(_ hotkey: Hotkey) {
    switch hotkey.command {
    case .desktop(_, let move): self = move ? .move : .desktop
    case .layout(.toggle): self = .toggle
    case .layout(.swap): self = .swap
    case .layout(.focus): self = (123...126).contains(hotkey.code) ? .arrows : .focus
    }
  }
  var keys: [Hotkey] { Hotkey.all.filter { ShortcutGroup($0) == self } }

  var legend: [String] {
    switch self {
    case .desktop: ["⌘", "1–9"]
    case .move: ["⇧", "⌘", "1–9"]
    case .focus: ["⌥", "H", "J", "K", "L"]
    case .arrows: ["⌥", "←", "↓", "↑", "→"]
    case .swap: ["⇧", "⌥", "H", "J", "K", "L"]
    case .toggle: ["⇧", "⌥", "Space"]
    }
  }
}

extension Hotkey {
  fileprivate var actionLabel: String {
    switch command {
    case .desktop(let number, _): "Desktop \(number)"
    case .layout(.toggle): "Toggle floating"
    case .layout(.focus(let direction)), .layout(.swap(let direction)):
      ["Left", "Down", "Up", "Right"][direction.rawValue]
    }
  }
}

struct ShortcutSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var expanded: Set<ShortcutGroup> = []
  private var disabled: Set<String> { model.preferences.disabledKeys }
  private var missing: [Int] {
    (1...9).filter { !model.desktopKeys.contains($0) }
  }
  var body: some View {
    PaneHeader("Shortcuts") {
      Text(model.paused ? "Paused" : "\(model.activeKeys) of \(Hotkey.all.count) active")
        .foregroundStyle(.secondary).monospacedDigit()
      if !disabled.isEmpty {
        Button("Enable All") { model.preferences.disabledKeys = [] }
      }
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if !model.conflicts.isEmpty {
          PreferenceBox {
            PreferenceRow("Already in use", model.conflicts.joined(separator: "   ")) {
              Button("Retry") { model.retry?() }
            }
          }
        }
        Text(
          "Expand a row to turn individual shortcuts on or off. Disabled shortcuts are available to other apps."
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        PreferenceBox {
          ForEach(ShortcutGroup.allCases, id: \.self) { group in
            if group != .desktop { Divider() }
            row(group)
          }
        }
        PreferenceBox {
          PreferenceRow(
            "Mission Control",
            missing.isEmpty
              ? "Control–1 through Control–9 are enabled."
              : "Enable Switch to Desktop for \(missing.map(String.init).joined(separator: ", ")) under Keyboard Shortcuts → Mission Control."
          ) {
            Button("Keyboard Settings…") {
              if let url = URL(
                string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
              {
                NSWorkspace.shared.open(url)
              }
            }
          }
        }
      }.padding(.horizontal, 28).padding(.bottom, 24)
    }
  }

  @ViewBuilder private func row(_ group: ShortcutGroup) -> some View {
    let keys = group.keys
    let enabled = keys.filter { !disabled.contains($0.name) }.count
    let open = expanded.contains(group)
    HStack(spacing: 10) {
      Button {
        if open { expanded.remove(group) } else { expanded.insert(group) }
      } label: {
        HStack(spacing: 9) {
          Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
            .rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
            .frame(width: 10).opacity(keys.count > 1 ? 1 : 0)
          Text(group.rawValue)
          if enabled > 0 && enabled < keys.count {
            Text("\(enabled)/\(keys.count)").font(.caption).foregroundStyle(.secondary)
          }
          Spacer(minLength: 2)
          HStack(spacing: 3) {
            ForEach(group.legend, id: \.self) { key in
              Text(key).font(.system(size: 12, weight: .medium, design: .rounded))
                .padding(.horizontal, 4).frame(minWidth: 22, minHeight: 22)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.1)))
            }
          }.opacity(enabled == 0 ? 0.5 : 1)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).allowsHitTesting(keys.count > 1).accessibilityHidden(keys.count == 1)
        .accessibilityLabel(group.rawValue + " " + group.legend.joined(separator: " "))
      toggle(keys, title: group.rawValue)
    }.frame(height: 50)
    if open && keys.count > 1 {
      ForEach(keys, id: \.name) { key in
        HStack(spacing: 14) {
          Text(key.actionLabel).foregroundStyle(.secondary)
          Spacer()
          if model.conflicts.contains(key.name) {
            Label("In use", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
          }
          Text(key.name).monospacedDigit()
          toggle([key], title: group.rawValue + " " + key.actionLabel).controlSize(.small)
        }.padding(.leading, 19).frame(height: 34)
      }
      Spacer().frame(height: 7)
    }
  }

  private func toggle(_ keys: [Hotkey], title: String) -> some View {
    let group = Set(keys.map(\.name))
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
