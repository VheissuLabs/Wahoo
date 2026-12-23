import SwiftUI

struct SetupSettings: View {
  @ObservedObject var model: SettingsModel
  let go: (SettingsPage) -> Void

  private var firstLayout: some View {
    let prefs = model.preferences
    return PreferenceBox {
      HStack(spacing: 18) {
        LayoutThumbnail(layout: prefs.layout, count: 3, prefs: prefs, selected: true)
          .frame(width: 152, height: 96).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 6) {
          Text("Try \(prefs.layout.rawValue) with three windows").font(.headline)
          Text(
            "Open three resizable windows on a desktop using your default layout. Finder and chat apps float by default."
          )
          .font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          Button("Choose a Layout") { go(.layout) }
            .accessibilityIdentifier("setup.layout").padding(.top, 3)
        }
        Spacer(minLength: 0)
      }.padding(.vertical, 16)
    }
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
    SettingsScroll(spacing: 18) {
      HStack(spacing: 7) {
        Image(systemName: "square.grid.2x2.fill").foregroundStyle(Color.accentColor)
          .accessibilityHidden(true)
        Text("Open the four-tile menu in the menu bar to return to Settings.")
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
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
      }.settingsTarget(.setup)
      firstLayout.settingsTarget(.firstLayout)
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
        Text(title).fontWeight(.semibold)
        Text(text).font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 4)
      control()
    }.padding(.vertical, 16)
  }
}
