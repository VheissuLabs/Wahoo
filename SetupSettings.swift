import SwiftUI

struct SetupSettings: View {
  @ObservedObject var model: SettingsModel
  let go: (SettingsPage) -> Void

  private var firstLayout: some View {
    let prefs = model.preferences
    return HStack(spacing: 16) {
      LayoutThumbnail(
        layout: prefs.layout, count: 3, prefs: prefs, spacing: model.spacing, selected: true
      )
      .frame(width: 130, height: 82).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 6) {
        Text("\(prefs.layout.rawValue) with three windows")
        Text(
          "Open three resizable windows on a desktop using your default layout. Add a rule in Window Rules to keep an app floating."
        )
        .font(.callout).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        Button("Choose a Layout") { go(.layout) }
          .accessibilityIdentifier("setup.layout").padding(.top, 3)
      }
      Spacer(minLength: 0)
    }.padding(.vertical, 5)
      .accessibilityHint(
        prefs.layout.hint(in: prefs.primaryPanes, direction: prefs.pinwheelDirection))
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
    let keys = model.preferences.enabledKeys.compactMap { model.preferences.binding(for: $0) }
    let count = "\(model.activeKeys) shortcuts active."
    if keys.contains(where: { chord in
      numberCodes.contains(chord.code)
        && (chord.flags == cmdKey || chord.flags == (cmdKey | shiftKey))
    }) {
      return count + " Some Command–number shortcuts can take over browser tabs or screenshots."
    }
    if ShortcutGroup.move.actions.allSatisfy({ key in
      !model.preferences.disabledKeys.contains(key.id)
        && model.preferences.binding(for: key) == key.chord
    }) {
      return count
        + " Switch desktops with ⌃1–9 in Mission Control. Use ⌃⇧1–9 to move a window and follow it."
    }
    return count
  }

  var body: some View {
    Form {
      Section {
        step(
          "Accessibility", ready: !model.needsAccess,
          text: model.needsAccess
            ? "Turn on Wahoo in Privacy & Security → Accessibility so it can read window titles and arrange windows."
            : "Wahoo can move, resize and focus windows."
        ) {
          if model.needsAccess {
            Button("Open Accessibility…") { model.requestAccess?() }
              .accessibilityIdentifier("setup.access")
          }
        }.settingsTarget(.setup)
        if model.needsAccess {
          Button("Show this copy in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
          }
        }
        if let error = model.configError {
          step("Settings file", ready: false, text: error) {
            Button("Review File") { go(.general) }
          }
        }
        step(
          "Mission Control",
          ready: model.desktopNumbers.count > 1 && model.missingDesktopKeys.isEmpty,
          text: desktopMessage
        ) {
          Button("Keyboard Settings…", action: Self.openKeyboardSettings)
        }
        step(
          "Global shortcuts",
          ready: !model.needsAccess && model.rulesReadable
            && !model.paused && model.conflicts.isEmpty && model.activeKeys > 0,
          text: shortcutMessage
        ) {
          Button("Review Shortcuts") { go(.keys) }.accessibilityIdentifier("setup.shortcuts")
        }
      } header: {
        HStack {
          Text("Set Up Wahoo")
          Spacer()
          Button("Check Again") {
            model.checkDesktopKeys()
            model.retry?()
          }.accessibilityIdentifier("setup.check")
        }
      } footer: {
        Text("Use the four-tile icon in the menu bar to return to Settings.")
      }
      Section("Try Your First Layout") {
        firstLayout.settingsTarget(.firstLayout)
      }
    }.formStyle(.grouped).onAppear { model.checkDesktopKeys() }
  }

  static func openKeyboardSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }

  private func step<Control: View>(
    _ title: String, ready: Bool, text: String, @ViewBuilder control: () -> Control
  ) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
        .foregroundStyle(ready ? Color.green : Color.orange)
        .accessibilityLabel(ready ? "Ready" : "Needs attention")
      LabeledContent {
        control()
      } label: {
        Text(title)
        Text(text).fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}
