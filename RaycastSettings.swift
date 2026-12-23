import SwiftUI

struct RaycastSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var copied = false
  private var folder: URL? {
    Bundle.main.resourceURL?.appendingPathComponent("Raycast", isDirectory: true)
  }

  var body: some View {
    PaneHeader("Raycast") {
      Text("\(RaycastAction.all.count) commands").monospacedDigit().foregroundStyle(.secondary)
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        PreferenceBox {
          PreferenceRow(
            "Enable Raycast commands",
            "Allow local commands to control Wahoo while it’s running. Your Wahoo shortcuts stay active."
          ) {
            Toggle("Enable Raycast commands", isOn: $model.preferences.raycastCommands)
              .labelsHidden().toggleStyle(.switch)
          }
          if let error = model.raycastError {
            Divider()
            Label(error, systemImage: "exclamationmark.triangle")
              .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
              .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        VStack(alignment: .leading, spacing: 9) {
          SectionLabel("Connect Raycast")
          PreferenceBox {
            step(1, "In Raycast Settings, open Extensions and choose + → Add Script Directory.")
            Divider()
            step(
              2,
              "Copy the commands folder path below. In the folder picker, press ⇧⌘G, paste the path and press Return. Select the folder."
            )
            HStack {
              Button(copied ? "Copied" : "Copy Folder Path") {
                guard let folder else { return }
                let board = NSPasteboard.general
                board.clearContents()
                copied = board.setString(folder.path, forType: .string)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
              }
              Button("Show in Finder") {
                if let folder { NSWorkspace.shared.open(folder) }
              }
            }.padding(.leading, 32).padding(.bottom, 14)
            Divider()
            step(
              3,
              "Focus a window, open Raycast and search for “Move Window to Desktop 2” or “Stack Window at Bottom Left”."
            )
          }
        }
        VStack(alignment: .leading, spacing: 9) {
          SectionLabel("Available actions")
          PreferenceBox {
            PreferenceRow(
              "Move and switch",
              "Send a window to another display, or move and follow it to a desktop from 1 to 9."
            ) {
              Image(systemName: "rectangle.on.rectangle").foregroundStyle(Color.accentColor)
            }
            Divider()
            PreferenceRow(
              "Arrange windows",
              "Focus, swap, stack, resize, maximize, undo, toggle floating, make a tile primary, choose a layout or open Settings."
            ) {
              Image(systemName: "square.grid.2x2").foregroundStyle(Color.accentColor)
            }
          }
          Text(
            "Prefer Raycast hotkeys? Turn off the matching keys in Wahoo → Shortcuts, then assign them in Raycast."
          )
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }.padding(.horizontal, 28).padding(.bottom, 24)
    }
  }

  private func step(_ number: Int, _ description: String) -> some View {
    HStack(alignment: .top, spacing: 10) {
      Text("\(number)").font(.callout.weight(.semibold)).foregroundStyle(Color.accentColor)
        .frame(width: 22, height: 22).background(Color.accentColor.opacity(0.12), in: Circle())
      Text(description).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
      Spacer(minLength: 0)
    }.padding(.vertical, 12)
  }
}
