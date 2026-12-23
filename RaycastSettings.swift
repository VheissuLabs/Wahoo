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
    PaneHeader("Raycast") {
      Text("\(RaycastAction.all.count) commands").monospacedDigit().foregroundStyle(.secondary)
    }
    SettingsScroll(spacing: 20) {
      PreferenceBox {
        PreferenceRow(
          "Enable Raycast commands",
          "Let local scripts control Wahoo while it’s running. Wahoo shortcuts stay active."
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
      }.settingsTarget(.raycast)
      VStack(alignment: .leading, spacing: 9) {
        SectionLabel("Connect Raycast")
        PreferenceBox {
          step(1, "In Raycast Settings, open Extensions and choose + → Add Script Directory.")
          Divider()
          step(
            2,
            "Copy the folder path. In the folder picker, press ⇧⌘G, paste the path and press Return. Select the folder."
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
            "In Raycast, try “Open Wahoo Settings” to check the connection."
          )
        }
      }.settingsTarget(.scripts)
      VStack(alignment: .leading, spacing: 9) {
        SectionLabel("Available actions")
        PreferenceBox {
          ForEach(CommandGroup.allCases, id: \.self) { group in
            if group != .move { Divider() }
            commands(in: group)
          }
        }
        Text(
          "To use Raycast hotkeys, turn off the same keys in Wahoo → Shortcuts first."
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.settingsTarget(.actions)
    }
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

  // Display exactly the titles in the bundled directory. Browsing this
  // list works with the integration switched off and never runs a script.
  @ViewBuilder private func commands(in group: CommandGroup) -> some View {
    let actions = group.actions
    let open = expanded.contains(group)
    Button {
      if open { expanded.remove(group) } else { expanded.insert(group) }
    } label: {
      HStack(spacing: 9) {
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
          .rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
          .frame(width: 10)
        Image(systemName: group.symbol).foregroundStyle(Color.accentColor).frame(width: 20)
        Text(group.rawValue).fontWeight(.medium)
        Spacer()
        Text("\(actions.count)").monospacedDigit().foregroundStyle(.secondary)
      }.frame(height: 42).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityIdentifier("raycast." + group.rawValue)
      .accessibilityValue(open ? "Expanded" : "Collapsed")
      .help("Show or hide the exact command names in Raycast")
      .settingsTarget(.commands(group))
    if open {
      VStack(alignment: .leading, spacing: 7) {
        ForEach(actions, id: \.id) { action in
          Text(action.title).textSelection(.enabled).settingsTarget(.command(action.id))
        }
      }.font(.callout).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 48).padding(.bottom, 14)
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

// Kept in step with RaycastAction by the exhaustive switch below.
enum CommandGroup: String, CaseIterable {
  case move = "Desktops and displays"
  case arrange = "Arrange windows"
  case layouts = "Layouts and Settings"

  init(_ action: RaycastAction) {
    switch action.operation {
    case .command(.desktop), .command(.layout(.display)): self = .move
    case .command(.layout): self = .arrange
    case .command(.select), .settings: self = .layouts
    }
  }
  var actions: [RaycastAction] { RaycastAction.all.filter { CommandGroup($0) == self } }

  var symbol: String {
    switch self {
    case .move: "display.2"
    case .arrange: "macwindow.on.rectangle"
    case .layouts: "rectangle.split.2x2"
    }
  }
}
