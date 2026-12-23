import ServiceManagement
import SwiftUI

struct GeneralSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var loginStatus = SMAppService.mainApp.status
  @State private var loginError: String?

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
            PreferenceRow("Open Wahoo at login", loginError) {
              if loginStatus == .requiresApproval {
                Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
              } else {
                Toggle(
                  "Open Wahoo at login",
                  isOn: Binding(
                    get: { loginStatus == .enabled }, set: setLogin)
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
            PreferenceRow("Diagnostics", "Show startup, shortcut and desktop events in Finder.") {
              Button("Show Log") {
                let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                  "Library/Logs/Wahoo.log")
                NSWorkspace.shared.activateFileViewerSelecting([url])
              }
            }
          }
        }
      }.padding(.horizontal, 28).padding(.bottom, 24)
    }.onAppear { refreshLogin() }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in refreshLogin() }
  }

  private func refreshLogin() {
    loginStatus = SMAppService.mainApp.status
    if loginStatus == .requiresApproval {
      loginError = "Allow Wahoo in System Settings to finish setup."
    } else if loginStatus == .enabled {
      loginError = nil
    }
  }

  private func setLogin(_ enabled: Bool) {
    loginError = nil
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch { loginError = error.localizedDescription }
    refreshLogin()
  }
}
