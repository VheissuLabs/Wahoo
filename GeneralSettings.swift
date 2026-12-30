import ServiceManagement
import SwiftUI

enum LoginItem {
  static var enabled: Bool {
    let status = SMAppService.mainApp.status
    return status == .enabled || status == .requiresApproval
  }

  static func sync(_ requested: Bool) -> String? {
    guard enabled != requested else { return nil }
    do {
      if requested {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      return nil
    } catch { return error.localizedDescription }
  }
}

struct GeneralSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var loginStatus = SMAppService.mainApp.status
  @State private var summary: SupportSummary?

  var body: some View {
    Form {
      Section("Startup and Menu Bar") {
        Group {
          if loginStatus == .requiresApproval {
            LabeledContent("Open Wahoo at login") {
              Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
          } else {
            Toggle("Open Wahoo at login", isOn: $model.preferences.openAtLogin)
          }
        }.settingsTarget(.startup)
        if let error = model.loginError { SettingsWarning(error) }
        Toggle(isOn: $model.preferences.showNumber) {
          Text("Show desktop number after switching")
          Text("Show the number in the menu bar for two seconds.")
        }.accessibilityLabel("Show desktop number")
      }
      Section("Displays") {
        Toggle(isOn: $model.preferences.refreshDock) {
          Text("Refresh the Dock when a display connects")
          Text(
            "Restart the Dock once to restore desktop shortcuts. Wahoo always retiles after a display change."
          )
        }.settingsTarget(.displays)
      }
      WorkspaceMemorySettings(model: model)
      MouseSettings(model: model)
      Section("Configuration") {
        LabeledContent {
          HStack {
            Button("Show File") {
              NSWorkspace.shared.activateFileViewerSelecting([ConfigurationFile.location])
            }.help("Reveal config.json in Finder")
            Button("Reload") {
              model.reloadConfig?()
              refreshLogin()
            }.help("Apply edits from config.json")
          }
        } label: {
          Text("Settings file")
          Text((ConfigurationFile.location.path as NSString).abbreviatingWithTildeInPath)
            .lineLimit(2).truncationMode(.middle).help(ConfigurationFile.location.path)
        }.settingsTarget(.configuration)
        if let error = model.configError { SettingsWarning(error) }
        ConfigurationTransfer(model: model)
      }
      Section("System Access") {
        LabeledContent {
          if model.needsAccess {
            Button("Allow Access…") { model.requestAccess?() }
          } else {
            Label("Allowed", systemImage: "checkmark.circle.fill")
              .foregroundStyle(.green)
          }
        } label: {
          Text("Accessibility")
          Text("Allow Wahoo to move, resize and focus windows.")
        }.settingsTarget(.access)
        LabeledContent("Diagnostics") {
          HStack {
            Button("View Summary…") { summary = SupportSummary(model: model) }
            Button("Show Log") {
              let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                "Library/Logs/Wahoo.log")
              NSWorkspace.shared.activateFileViewerSelecting([url])
            }
          }
        }
      }
      Section("Updates") {
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
          as? String
        {
          LabeledContent("Wahoo", value: version)
        }
        UpdateSettings().settingsTarget(.updates)
      }
    }
    .formStyle(.grouped)
    .sheet(item: $summary) { snapshot in
      SupportReview(summary: snapshot) { summary = nil }
    }.onAppear { refreshLogin() }
    .onChange(of: model.preferences.openAtLogin) { refreshLogin() }
    .onReceive(
      NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
    ) { _ in refreshLogin() }
  }

  private func refreshLogin() {
    loginStatus = SMAppService.mainApp.status
    if loginStatus == .requiresApproval {
      model.loginError = "Allow Wahoo in System Settings to finish setup."
    } else if LoginItem.enabled == model.preferences.openAtLogin {
      model.loginError = nil
    }
  }
}

private struct MouseSettings: View {
  @ObservedObject var model: SettingsModel
  private var optionHint: String {
    let action = model.preferences.drag == .float ? "Hold ⌥ to swap." : "Hold ⌥ to float."
    return action + " ⌥-drag to the left or right edge to tile again."
  }

  var body: some View {
    Section("Mouse") {
      Picker(selection: $model.preferences.drag) {
        ForEach(DragBehavior.allCases, id: \.self) { mode in
          Text(mode.rawValue).tag(mode)
        }
      } label: {
        Text("Drag a tiled window")
        Text(optionHint)
      }.settingsTarget(.mouse)
      Toggle(
        "Drag an inside edge to resize adjacent tiles", isOn: $model.preferences.dragToResize
      )
      .accessibilityLabel("Resize tiles")
      Toggle(isOn: $model.preferences.dragToMaximize) {
        Text("Drag to the top edge to maximize")
        Text("Release at the top to fill the desktop. Drag down and release to restore the tile.")
      }
      .accessibilityLabel("Drag to maximize")
      Toggle(isOn: $model.preferences.doubleClickToMaximize) {
        Text("Double-click a title bar to maximize or restore")
        Text(
          "Requires the title bar double-click action in System Settings → Desktop & Dock to be set to Do Nothing."
        )
      }
      .accessibilityLabel("Double-click to maximize")
    }
  }
}
