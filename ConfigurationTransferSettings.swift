import SwiftUI
import UniformTypeIdentifiers

struct ConfigurationTransfer: View {
  @ObservedObject var model: SettingsModel
  @State private var review: ConfigurationFile.Review?
  @State private var error: String?
  @State private var exported: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Button("Import…") {
          let panel = NSOpenPanel()
          panel.allowedContentTypes = [.json]
          panel.canChooseDirectories = false
          panel.allowsMultipleSelection = false
          panel.prompt = "Review"
          guard let window = NSApp.keyWindow else { return }
          panel.beginSheetModal(for: window) { response in
            guard response == .OK, let source = panel.url else { return }
            prepare(from: source)
          }
        }.disabled(!model.rulesReadable || model.configError != nil)
        Button("Export…") { export() }.disabled(!model.rulesReadable)
        Spacer()
        Button("Reset…") { prepare(from: nil) }
          .disabled(!model.rulesReadable || model.configError != nil)
      }
      if let error {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
          .font(.callout).fixedSize(horizontal: false, vertical: true)
      } else if let exported {
        Label("Exported \(exported)", systemImage: "checkmark.circle").font(.callout)
          .foregroundStyle(.secondary)
      }
    }.sheet(item: $review) { value in
      ConfigurationReview(review: value, save: { try model.applyReview?($0) }) { review = nil }
    }
  }

  private func prepare(from url: URL?) {
    error = nil
    exported = nil
    do { review = try model.reviewConfig?(url) } catch { self.error = error.localizedDescription }
  }

  private func export() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "Wahoo.json"
    panel.prompt = "Export"
    panel.message =
      "The copy includes your last saved settings and rules. Titles and wildcard patterns may contain private names."
    guard let window = NSApp.keyWindow else { return }
    panel.beginSheetModal(for: window) { response in
      guard response == .OK, let destination = panel.url else { return }
      error = nil
      exported = nil
      do {
        try model.exportConfig?(destination)
        exported = destination.lastPathComponent
      } catch { self.error = error.localizedDescription }
    }
  }
}

struct ConfigurationReview: View {
  let review: ConfigurationFile.Review
  let save: (ConfigurationFile.Review) throws -> Void
  let dismiss: () -> Void
  @State private var error: String?

  var body: some View {
    let settings = review.proposed.preferences
    let rules = review.proposed.rules.entries
    let resetting = review.source == nil
    VStack(alignment: .leading, spacing: 14) {
      Text(resetting ? "Reset Wahoo to defaults?" : "Import Wahoo settings?")
        .font(.headline)
      if let name = review.source?.lastPathComponent {
        Text(name).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
      }
      Text(
        "This replaces all saved settings and window rules, including linked dotfiles. Export first if you want to keep a copy."
      )
      .fixedSize(horizontal: false, vertical: true)
      GroupBox {
        VStack(spacing: 0) {
          if !settings.spacingEnabled || settings.followsSystemMargins {
            row("Layout", settings.layout.rawValue)
            row("Spacing", settings.spacingEnabled ? "Match macOS" : "Off")
          } else if let edges = settings.edgePadding {
            row("Layout", "\(settings.layout.rawValue) · gap \(settings.gap) pt")
            row("Screen edges", edges.summary)
          } else {
            row(
              "Layout",
              "\(settings.layout.rawValue) · gap \(settings.gap) · padding \(settings.padding)")
          }
          row("Pinwheel direction", settings.pinwheelDirection.label)
          if settings.scrollStyle != .columns || settings.layout == .scroll
            || settings.desktopLayouts.values.contains(.scroll)
          {
            row("Scroll style", settings.scrollStyle.label)
          }
          Divider()
          row(
            "Shortcuts",
            "\(settings.shortcuts.count) custom · \(settings.disabledKeys.count) disabled")
          row(
            "Window rules",
            "\(rules.count) total · \(rules.filter { $0.title != nil }.count) exact titles · \(rules.filter { $0.titlePattern != nil }.count) wildcards"
          )
          Divider()
          if !settings.desktopLayouts.isEmpty {
            row("Desktop overrides", String(settings.desktopLayouts.count))
          }
          if !settings.primaryPanes.isEmpty {
            let names = TileLayout.allCases.filter { settings.primaryPanes[$0] != nil }
            row("Custom primary panes", names.map(\.rawValue).joined(separator: ", "))
          }
          row("Open at login", settings.openAtLogin ? "On" : "Off")
          row("Refresh Dock on connect", settings.refreshDock ? "On" : "Off")
          row("Workspace Memory", settings.workspaceMemory.label)
          row("Accept local Raycast commands", settings.raycastCommands ? "On" : "Off")
        }.padding(.horizontal, 4)
      }
      if let error {
        Text(error).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Spacer()
        Button("Cancel", action: dismiss).keyboardShortcut(.cancelAction)
        Button(resetting ? "Reset Settings" : "Import Settings", role: .destructive) {
          do {
            try save(review)
            dismiss()
          } catch { self.error = error.localizedDescription }
        }.accessibilityIdentifier("config.confirm")
      }
    }.frame(width: 400).padding(22)
  }

  private func row(_ title: String, _ value: String) -> some View {
    LabeledContent(title, value: value).padding(.vertical, 6)
  }
}
