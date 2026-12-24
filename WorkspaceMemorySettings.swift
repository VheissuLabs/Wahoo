import SwiftUI

struct WorkspaceMemorySettings: View {
  @ObservedObject var model: SettingsModel
  @State private var choosing = false
  @State private var forgetting = false
  private var enabled: Bool { model.preferences.workspaceMemory != .off }

  var body: some View {
    Section {
      Toggle(
        isOn: Binding(
          get: { enabled },
          set: { on in
            if on { choosing = true } else { model.preferences.workspaceMemory = .off }
          })
      ) {
        Text("Remember window arrangements")
        Text("Restore tiles, dividers and floating windows when apps reopen or displays reconnect.")
      }
      .accessibilityLabel("Remember window arrangements")
      .settingsTarget(.memory)
      .sheet(isPresented: $choosing) {
        WorkspaceChoice { mode in
          if let mode { model.preferences.workspaceMemory = mode }
          choosing = false
        }
      }
      if enabled {
        Picker("When an app opens elsewhere", selection: $model.preferences.workspaceMemory) {
          Text("Keep it there").tag(WorkspaceMode.stay)
          Text(WorkspaceMode.restore.label).tag(WorkspaceMode.restore)
          Text(WorkspaceMode.follow.label).tag(WorkspaceMode.follow)
        }.accessibilityIdentifier("memory.return")
      }
      if let warning = model.workspaceStatus.warning { SettingsWarning(warning) }
      if model.workspaceStatus.hasFile {
        LabeledContent {
          Button("Forget…") { forgetting = true }
            .accessibilityIdentifier("memory.forget")
            .alert("Forget all saved workspaces?", isPresented: $forgetting) {
              Button("Cancel", role: .cancel) {}
              Button("Forget Workspaces", role: .destructive) { model.forgetWorkspaces?() }
            } message: {
              Text(
                "This turns off Workspace Memory and deletes every saved arrangement on this Mac. Your windows and window rules stay in place."
              )
            }
        } label: {
          Text("Saved on this Mac")
          if enabled && model.workspaceStatus.setups > 0 {
            let total = model.workspaceStatus.setups
            Text(total == 1 ? "1 display setup" : "\(total) display setups")
          } else if !enabled {
            Text("Memory is off. Saved arrangements are set aside.")
          }
        }
      }
    } header: {
      Text("Workspace Memory")
    } footer: {
      if enabled {
        VStack(alignment: .leading, spacing: 5) {
          if model.preferences.workspaceMemory == .follow {
            Text(
              "If the window still has focus, Wahoo switches to its saved desktop. Background apps return quietly."
            )
            if !model.missingDesktopKeys.isEmpty {
              Text(
                "To follow a window, enable its desktop’s Control–number shortcut in Mission Control."
              )
            }
          } else if model.preferences.workspaceMemory == .restore {
            Text(
              "Wahoo returns the window to its saved desktop and keeps your current desktop in view."
            )
          }
          Text(
            "Wahoo saves app, display and desktop IDs and window positions on this Mac. Saved arrangements exclude window titles and contents."
          )
        }
      }
    }
  }
}

struct WorkspaceChoice: View {
  let done: (WorkspaceMode?) -> Void
  @State private var choice = WorkspaceMode.stay

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("When an app reopens on another desktop")
        .font(.headline)
      Text(
        "Wahoo can return a single window to its saved desktop or display. It skips apps with multiple windows."
      )
      .fixedSize(horizontal: false, vertical: true)
      Picker("When an app reopens", selection: $choice) {
        Text("Keep it where it opens").tag(WorkspaceMode.stay)
        Text(WorkspaceMode.restore.label).tag(WorkspaceMode.restore)
        Text(WorkspaceMode.follow.label).tag(WorkspaceMode.follow)
      }.pickerStyle(.radioGroup).labelsHidden()
      Text(
        "Return when safe keeps your current desktop in view. Return and follow switches desktops only if the window still has focus. Background apps return quietly."
      )
      .fixedSize(horizontal: false, vertical: true)
      Text(
        "This choice applies to all apps. Wahoo saves app, display and desktop IDs and window positions locally. Window titles stay out of Workspace Memory."
      )
      .font(.callout).foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      HStack {
        Spacer()
        Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
        Button("Turn On") { done(choice) }
          .keyboardShortcut(.defaultAction)
          .accessibilityIdentifier("memory.confirm")
      }
    }
    .frame(width: 370).padding(22)
  }
}
