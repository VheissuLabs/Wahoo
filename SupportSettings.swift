import SwiftUI

// Build a new, small report from known fields. In particular, do not read
// the log, raw config, error text, window titles or app names. Freeze the
// text when the user opens the sheet so Copy matches the review exactly.
struct SupportSummary: Identifiable {
  let id = UUID()
  let text: String

  @MainActor init(
    model: SettingsModel, installation: Installation = .current,
    version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
      as? String ?? "local",
    system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion,
    displays: Int = NSScreen.screens.count, separate: Bool = NSScreen.screensHaveSeparateSpaces
  ) {
    #if arch(arm64)
      let arch = "arm64"
    #elseif arch(x86_64)
      let arch = "x86_64"
    #else
      let arch = "other"
    #endif
    let source: String
    switch installation {
    case .development: source = "Development"
    case .direct: source = "Direct download"
    case .homebrew: source = "Homebrew"
    }
    let settings = model.preferences
    let enabled = settings.assignedKeys.filter { !settings.disabledKeys.contains($0.id) }.count
    let config =
      !model.rulesReadable
      ? "unavailable" : (model.configError == nil ? "loaded" : "using last valid settings")
    let tiling =
      model.paused ? "paused" : (model.needsAccess || !model.rulesReadable ? "idle" : "active")
    text = [
      "Wahoo \(version) · \(source) · \(arch)",
      "macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
      "Displays \(displays) · separate Spaces \(separate ? "on" : "off")",
      "Tiling \(tiling) · Accessibility \(model.needsAccess ? "required" : "allowed")",
      "Configuration \(config)",
      "Default layout \(settings.layout.rawValue) · desktop overrides \(settings.desktopLayouts.count)",
      "Pinwheel direction \(settings.pinwheelDirection.rawValue)",
      "Shortcuts \(model.activeKeys) of \(enabled) active · conflicts \(model.conflicts.count)",
      "Desktops waiting for window details \(model.waitingDesktops.count)",
    ].joined(separator: "\n")
  }

  func copy(to board: NSPasteboard) -> Bool {
    board.clearContents()
    return board.setString(text, forType: .string)
  }
}

struct SupportReview: View {
  let summary: SupportSummary
  var board: NSPasteboard = .general
  let dismiss: () -> Void
  @State private var copied: Bool?

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text("Support summary").font(.title3.weight(.semibold))
      Text(
        "Review the text before copying it into a bug report. Wahoo sends nothing automatically."
      )
      .fixedSize(horizontal: false, vertical: true)
      Text(verbatim: summary.text)
        .font(.system(.callout, design: .monospaced))
        .lineSpacing(4).textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
      HStack {
        Button("Copy Summary") { copied = summary.copy(to: board) }
          .accessibilityIdentifier("diagnostics.copy")
        if let copied {
          Text(copied ? "Copied" : "Couldn’t copy").foregroundStyle(.secondary)
        }
        Spacer()
        Button("Done", action: dismiss).keyboardShortcut(.cancelAction)
      }
    }
    .padding(22).frame(width: 450)
  }
}
