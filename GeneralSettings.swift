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
    PaneHeader("General") {
      Text(
        "Wahoo "
          + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
      )
      .foregroundStyle(.secondary)
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 21) {
        VStack(alignment: .leading, spacing: 9) {
          SectionLabel("Startup and menu bar")
          PreferenceBox {
            PreferenceRow("Open Wahoo at login", model.loginError) {
              if loginStatus == .requiresApproval {
                Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
              } else {
                Toggle(
                  "Open Wahoo at login",
                  isOn: $model.preferences.openAtLogin
                )
                .labelsHidden().toggleStyle(.switch)
              }
            }
            Divider()
            PreferenceRow(
              "Show desktop number after switching",
              "Display the number next to the menu bar icon for two seconds."
            ) {
              Toggle("Show desktop number", isOn: $model.preferences.showNumber).labelsHidden()
                .toggleStyle(.switch)
            }
          }
        }
        VStack(alignment: .leading, spacing: 9) {
          SectionLabel("Displays")
          PreferenceBox {
            PreferenceRow(
              "Refresh the Dock when a display connects",
              "Restarts the Dock once to restore desktop shortcuts. Wahoo always retiles after a display change."
            ) {
              Toggle("Refresh the Dock", isOn: $model.preferences.refreshDock).labelsHidden()
                .toggleStyle(.switch)
            }
          }
        }
        VStack(alignment: .leading, spacing: 9) {
          SectionLabel("Configuration")
          PreferenceBox {
            PreferenceRow(
              "Settings file",
              (ConfigurationFile.location.path as NSString).abbreviatingWithTildeInPath
            ) {
              HStack {
                Button("Show File") {
                  NSWorkspace.shared.activateFileViewerSelecting([ConfigurationFile.location])
                }.help("Reveal config.json in Finder")
                Button("Reload") {
                  model.reloadConfig?()
                  refreshLogin()
                }.help("Apply edits from config.json")
              }
            }
            if let error = model.configError {
              Divider()
              Label(error, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            ConfigurationTransfer(model: model)
          }
        }
        VStack(alignment: .leading, spacing: 9) {
          SectionLabel("System access")
          PreferenceBox {
            PreferenceRow(
              "Accessibility", "Wahoo uses this permission to move, resize and focus windows."
            ) {
              if model.needsAccess {
                Button("Allow Access…") { model.requestAccess?() }
              } else {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                  .foregroundStyle(.green).fontWeight(.medium)
              }
            }
            Divider()
            PreferenceRow("Diagnostics", "Review a summary or reveal the local log in Finder.") {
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
        }
        UpdateSettings()
      }.padding(.horizontal, 28).padding(.bottom, 24)
    }.sheet(item: $summary) { snapshot in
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
