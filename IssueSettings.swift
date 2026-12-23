import SwiftUI

struct IssueButton: View {
  let issue: SettingsModel.Issue
  let action: () -> Void
  @State private var hover = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        Text(issue.label).font(.callout.weight(.semibold))
        Spacer(minLength: 1)
        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
      }
      .padding(.horizontal, 9).frame(height: 34)
      .background(Color.orange.opacity(hover ? 0.24 : 0.13), in: RoundedRectangle(cornerRadius: 9))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hover = $0 }
    .help(issue.title + ". Click for details and next steps.")
    .accessibilityIdentifier("status.issue")
    .accessibilityLabel(issue.title)
    .accessibilityHint("Show the problem and how to fix it")
  }
}

struct IssueDetails: View {
  @ObservedObject var model: SettingsModel
  var appURL = Bundle.main.bundleURL
  var fileURL = ConfigurationFile.location

  var body: some View {
    if let issue = model.issue {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 9) {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
          Text(issue.title).font(.headline)
          Spacer()
          Button {
            model.showingIssue = false
          } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
          }.buttonStyle(.plain).accessibilityLabel("Close details")
        }
        if issue == .accessibility {
          Text(
            "Wahoo needs permission to read, move and resize windows. In Privacy & Security → Accessibility, turn on Wahoo."
          )
          Text("If another copy is listed, use + to add this app.")
          location(appURL)
          Text("Wahoo checks for approval automatically.")
            .font(.callout).foregroundStyle(.secondary)
          HStack {
            Button("Show App") {
              NSWorkspace.shared.activateFileViewerSelecting([appURL])
            }
            Spacer()
            Button("Open Accessibility Settings…") {
              model.showingIssue = false
              model.requestAccess?()
            }.buttonStyle(.borderedProminent).accessibilityIdentifier("issue.access")
          }
        } else if issue == .layout {
          VStack(alignment: .leading, spacing: 4) {
            ForEach(model.waitingDesktops, id: \.number) { desktop in
              Text(verbatim: desktop.label).fontWeight(.medium)
                .lineLimit(2).help(desktop.label)
            }
          }
          Text(
            "macOS lists a window that Wahoo can’t inspect yet. To avoid overlapping windows, Wahoo is leaving this layout in place."
          )
          Text(
            "Bring the affected app forward or dismiss any open dialog. Wahoo retries automatically."
          )
          .font(.callout).foregroundStyle(.secondary)
          HStack {
            if model.layoutCheck == .waiting {
              Text("Still waiting for macOS").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button(model.layoutCheck == .checking ? "Checking…" : "Check Again") {
              model.checkLayout?()
            }
            .buttonStyle(.borderedProminent).accessibilityIdentifier("issue.checkLayout")
            .disabled(model.layoutCheck == .checking)
          }
        } else {
          Text(model.configError ?? "Wahoo could not read your settings file.")
            .textSelection(.enabled)
          location(fileURL)
          Text(
            model.rulesReadable
              ? "Wahoo is keeping your last working settings. Correct the file and save it to retry."
              : "Tiling will start once the file loads. Restore or correct the file, then reload."
          )
          .font(.callout).foregroundStyle(.secondary)
          HStack {
            Button("Show File") {
              let target =
                FileManager.default.fileExists(atPath: fileURL.path)
                ? fileURL : fileURL.deletingLastPathComponent()
              NSWorkspace.shared.activateFileViewerSelecting([target])
            }
            Spacer()
            Button("Reload") { model.reloadConfig?() }
              .buttonStyle(.borderedProminent).accessibilityIdentifier("issue.reload")
          }
        }
      }
      .frame(width: 338, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
      .padding(18)
    }
  }

  private func location(_ url: URL) -> some View {
    Text(verbatim: (url.path as NSString).abbreviatingWithTildeInPath)
      .font(.system(.callout, design: .monospaced))
      .textSelection(.enabled)
      .padding(9).frame(maxWidth: .infinity, alignment: .leading)
      .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
  }
}
