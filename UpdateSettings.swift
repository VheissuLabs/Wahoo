import SwiftUI

enum Installation: String {
  case development, homebrew, direct

  static let current: Installation = {
    let bundle = Bundle.main
    let local =
      bundle.object(forInfoDictionaryKey: "WahooDevelopmentBuild") as? Bool == true
      || bundle.bundleIdentifier != "com.vheissulabs.wahoo"
    var roots = ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"]
    let env = ProcessInfo.processInfo.environment
    if let prefix = env["HOMEBREW_PREFIX"], prefix.hasPrefix("/") {
      roots.append(prefix + "/Caskroom")
    }
    if let room = env["HOMEBREW_CASKROOM"], room.hasPrefix("/") {
      roots.append(room)
    }
    return detect(
      app: bundle.bundleURL, local: local, roots: Set(roots).map { URL(fileURLWithPath: $0) })
  }()

  // Match the actual app target. A tap or a different copy of the cask on
  // disk alone says nothing about which manager owns this installation.
  static func detect(app: URL, local: Bool, roots: [URL]) -> Installation {
    if local { return .development }
    let files = FileManager.default
    let target = app.resolvingSymlinksInPath().standardizedFileURL.path
    for root in roots {
      let cask = root.appendingPathComponent("wahoo", isDirectory: true)
      guard
        let versions = try? files.contentsOfDirectory(
          at: cask,
          includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
      else { continue }
      for version in versions {
        let link = version.appendingPathComponent("Wahoo.app")
        if files.fileExists(atPath: link.path),
          link.resolvingSymlinksInPath().standardizedFileURL.path == target
        {
          return .homebrew
        }
      }
    }
    return .direct
  }
}

struct UpdateSettings: View {
  var installation = Installation.current
  @State private var copied = false
  private let command = "brew upgrade --cask wahoo"

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      SectionLabel("Updates", symbol: "arrow.down.circle")
      PreferenceBox {
        switch installation {
        case .homebrew:
          PreferenceRow("Managed by Homebrew", command) {
            Button(copied ? "Copied" : "Copy Command") {
              let board = NSPasteboard.general
              board.clearContents()
              copied = board.setString(command, forType: .string)
              DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
            }.help("Copy the upgrade command to run in Terminal")
          }
        case .development:
          PreferenceRow("Development build", "Rebuild from source to test local changes.") {
            Image(systemName: "hammer").foregroundStyle(.secondary)
          }
        case .direct:
          PreferenceRow(
            "Direct download", "Open the latest Wahoo release on GitHub in your browser."
          ) {
            Link(
              "View Latest Release",
              destination: URL(string: "https://github.com/VheissuLabs/Wahoo/releases/latest")!)
          }
        }
      }
    }
  }
}
