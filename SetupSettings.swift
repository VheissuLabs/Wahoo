import SwiftUI

struct SetupSettings: View {
  @ObservedObject var model: SettingsModel
  let go: (SettingsPage) -> Void

  private var layoutMessage: String {
    let side = model.preferences.pinwheelDirection == .clockwise ? "right" : "left"
    return
      "Open two resizable windows on the same desktop. They should sit side by side. With three windows, Pinwheel stacks two on the \(side). Chat apps and Finder float by default."
  }

  private var desktopMessage: String {
    if model.desktopNumbers.isEmpty {
      return "Switch to an ordinary desktop and check again."
    }
    if model.desktopNumbers.count == 1 {
      return
        "Tiling works on one desktop. Add another in Mission Control to move windows between desktops."
    }
    if !model.missingDesktopKeys.isEmpty {
      let numbers = model.missingDesktopKeys.map(String.init).joined(separator: ", ")
      return
        "Open Keyboard Shortcuts → Mission Control. Enable Switch to Desktop for \(numbers) and use Control with each number."
    }
    return "Control–number is ready for all \(model.desktopNumbers.count) detected desktops."
  }

  private var shortcutMessage: String {
    if model.needsAccess || !model.rulesReadable {
      return "Wahoo checks for conflicts once it has access and can read your settings."
    }
    if model.paused { return "Resume Wahoo to check global shortcuts." }
    if !model.conflicts.isEmpty {
      return "Already in use  " + model.conflicts.joined(separator: "   ")
    }
    if model.activeKeys == 0 {
      return "No shortcuts are active. Choose a preset or enable individual keys in Shortcuts."
    }
    return
      "\(model.activeKeys) shortcuts active. The default bindings can take over browser tabs (⌘1–9) and screenshots (⇧⌘3–5)."
  }

  var body: some View {
    PaneHeader("Set up Wahoo") {
      Button("Check Again") {
        model.checkDesktopKeys()
        model.retry?()
      }
      .accessibilityIdentifier("setup.check")
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Text("Wahoo lives in the four-tile menu. You can return here from Settings at any time.")
          .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        PreferenceBox {
          step(
            "Accessibility", symbol: "accessibility", ready: !model.needsAccess,
            text: model.needsAccess
              ? "Allow Wahoo to read window titles and move, resize and focus windows. Enable it in Privacy & Security → Accessibility."
              : "Wahoo has permission to arrange your windows."
          ) {
            if model.needsAccess {
              Button("Open Accessibility…") { model.requestAccess?() }
                .accessibilityIdentifier("setup.access")
            }
          }
          if model.needsAccess {
            Button("Show this copy in Finder") {
              NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            }.buttonStyle(.link).padding(.leading, 34).padding(.bottom, 12)
          }
          if let error = model.configError {
            Divider()
            step("Settings file", symbol: "doc", ready: false, text: error) {
              Button("Review File") { go(.general) }
            }
          }
          Divider()
          step(
            "Mission Control", symbol: "rectangle.3.group",
            ready: model.desktopNumbers.count > 1 && model.missingDesktopKeys.isEmpty,
            text: desktopMessage
          ) {
            Button("Keyboard Settings…", action: Self.openKeyboardSettings)
          }
          Divider()
          step(
            "Global shortcuts", symbol: "keyboard",
            ready: !model.needsAccess && model.rulesReadable
              && !model.paused && model.conflicts.isEmpty && model.activeKeys > 0,
            text: shortcutMessage
          ) {
            Button("Review Shortcuts") { go(.keys) }
              .accessibilityIdentifier("setup.shortcuts")
          }
        }
        VStack(alignment: .leading, spacing: 8) {
          SectionLabel("Try your first layout")
          Text(layoutMessage)
            .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
          Button("Choose a Layout") { go(.layout) }
            .accessibilityIdentifier("setup.layout")
        }
      }.padding(.horizontal, 28).padding(.bottom, 24)
    }.onAppear { model.checkDesktopKeys() }
  }

  static func openKeyboardSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }

  private func step<Control: View>(
    _ title: String, symbol: String, ready: Bool, text: String,
    @ViewBuilder control: () -> Control
  ) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: ready ? "checkmark.circle.fill" : symbol)
        .font(.system(size: 17)).foregroundStyle(ready ? Color.green : Color.accentColor)
        .frame(width: 22).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 5) {
        Text(title).fontWeight(.medium)
        Text(text).font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 4)
      control()
    }.padding(.vertical, 16)
  }
}
