import SwiftUI

struct RaycastSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var copied = false
  @Environment(\.settingsTarget) private var target
  @State private var expanded = Set<CommandGroup>()
  private var folder: URL? {
    Bundle.main.resourceURL?.appendingPathComponent("Raycast", isDirectory: true)
  }

  var body: some View {
    Form {
      Section {
        Toggle(isOn: $model.preferences.raycastCommands) {
          Text("Enable Raycast commands")
          Text(
            "Allow local scripts to control Wahoo while it’s running. Add the folder in Raycast once to make the commands searchable."
          )
        }.accessibilityLabel("Enable Raycast commands").settingsTarget(.raycast)
        if let error = model.raycastError { SettingsWarning(error) }
      }
      Section {
        LabeledContent {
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
          }
        } label: {
          Text("1. Copy Wahoo’s script folder path")
        }.settingsTarget(.scripts)
        instruction(
          "2. Enable Script Commands in Raycast",
          "In Raycast, press ⌘, to open Settings. Search for “Script Commands” with ⌘F, select it in the sidebar and turn on the top-right switch."
        )
        instruction(
          "3. Add the folder under Script Folders",
          "Click + beside Script Folders. Press ⇧⌘G, paste the path with ⌘V and press Return. Select the Raycast folder and click Add."
        )
        instruction(
          "4. Test the connection",
          "Run “Open Wahoo Settings” from Raycast’s main search. This window should come forward."
        )
      } header: {
        Text("Connect Raycast")
      } footer: {
        Text(
          "Missing a command? Run “Reload Script Commands” in Raycast and check the box beside the command in Script Commands."
        )
      }
      Section {
        ForEach(CommandGroup.allCases, id: \.self) { group in
          commands(in: group)
        }
      } header: {
        Text("Available Actions").settingsTarget(.actions)
      } footer: {
        Text(
          "To use a Raycast hotkey, turn off the same key combination in Wahoo’s Shortcuts pane.")
      }
    }
    .formStyle(.grouped)
    .onChange(of: target, initial: true) {
      switch target {
      case .commands(let group):
        expanded.insert(group)
      case .command(let id):
        if let action = RaycastAction.named(id) { expanded.insert(CommandGroup(action)) }
      default: break
      }
    }
  }

  private func instruction(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
      Text(detail).font(.callout).foregroundStyle(.secondary)
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  // Browsing works with the integration switched off and never runs a script.
  @ViewBuilder private func commands(in group: CommandGroup) -> some View {
    let actions = group.actions
    let open = Binding(
      get: { expanded.contains(group) },
      set: { show in
        if show { expanded.insert(group) } else { expanded.remove(group) }
      })
    DisclosureGroup(isExpanded: open) {
      EmptyView()
    } label: {
      HStack {
        Text(group.rawValue)
        Spacer()
        Text("\(actions.count)").monospacedDigit().foregroundStyle(.secondary)
      }
    }
    .accessibilityAction { open.wrappedValue.toggle() }
    .accessibilityIdentifier("raycast." + group.rawValue)
    .help("Show or hide the exact command names in Raycast")
    .settingsTarget(.commands(group))

    // Keep commands as individual form rows so search can scroll to one
    // name and VoiceOver can select it separately from the disclosure.
    if open.wrappedValue {
      ForEach(actions, id: \.id) { action in
        Text(action.title)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.leading, 20)
          .settingsTarget(.command(action.id))
      }
    }
  }
}

// Kept in step with RaycastAction by the exhaustive switch below.
enum CommandGroup: String, CaseIterable {
  case move = "Desktops and displays"
  case arrange = "Arrange windows"
  case current = "Current desktop layout"
  case rules = "Window rules"
  case layouts = "Layouts and Settings"

  init(_ action: RaycastAction) {
    switch action.operation {
    case .shortcut(.desktop), .shortcut(.layout(.display)): self = .move
    case .shortcut(.layout): self = .arrange
    case .shortcut(.select), .shortcut(.settings), .togglePause: self = .layouts
    case .desktopLayout: self = .current
    case .titleRule: self = .rules
    }
  }
  var actions: [RaycastAction] { RaycastAction.all.filter { CommandGroup($0) == self } }
}
