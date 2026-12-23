import Cocoa
import SwiftUI

// Only create the window on demand. Wahoo remains an accessory app and its own
// preferences never participate in the user's tiling layout.
final class SettingsWindow: NSObject, NSWindowDelegate {
  let window: NSWindow
  private let model: SettingsModel

  init(model: SettingsModel, page: SettingsPage = .layout, rememberFrame: Bool = true) {
    self.model = model
    let size = NSSize(width: 824, height: 664)
    window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: true)
    super.init()
    window.title = "Wahoo Settings"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.titlebarSeparatorStyle = .none
    window.isMovableByWindowBackground = true
    window.isReleasedWhenClosed = false
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.delegate = self
    window.minSize = NSSize(width: 760, height: 540)
    let view = NSHostingView(rootView: SettingsRoot(model: model, page: page))
    view.sizingOptions = []
    window.contentView = view
    window.center()
    if rememberFrame { window.setFrameAutosaveName("Wahoo Settings") }
  }

  func show() {
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  func windowDidBecomeKey(_ notification: Notification) {
    model.checkDesktopKeys()
  }

  // Accessory applications have no default main menu. Provide the standard
  // close, settings and text-editing commands while our window has focus.
  static func installMainMenu(target: AnyObject, action: Selector) {
    let bar = NSMenu()
    func submenu(_ name: String) -> NSMenu {
      let entry = bar.addItem(withTitle: name, action: nil, keyEquivalent: "")
      let sub = NSMenu(title: name)
      entry.submenu = sub
      return sub
    }
    let wahoo = submenu("Wahoo")
    wahoo.addItem(withTitle: "Settings…", action: action, keyEquivalent: ",").target = target
    wahoo.addItem(.separator())
    wahoo.addItem(
      withTitle: "Hide Wahoo", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    wahoo.addItem(
      withTitle: "Quit Wahoo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    submenu("File").addItem(
      withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    let edit = submenu("Edit")
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(
      withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    NSApp.mainMenu = bar
  }
}

enum SettingsPage: String, CaseIterable {
  case layout = "Layout"
  case rules = "Window Rules"
  case keys = "Shortcuts"
  case raycast = "Raycast"
  case general = "General"
  case setup = "Setup"

  var symbol: String {
    switch self {
    case .layout: "square.grid.2x2"
    case .rules: "macwindow.on.rectangle"
    case .keys: "keyboard"
    case .raycast: "command"
    case .general: "gearshape"
    case .setup: "checklist"
    }
  }
}

private struct SidebarMaterial: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let v = NSVisualEffectView()
    v.material = .sidebar
    v.blendingMode = .behindWindow
    v.state = .followsWindowActiveState
    return v
  }
  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct SettingsRoot: View {
  @ObservedObject var model: SettingsModel
  @State var page: SettingsPage
  @State private var hover: SettingsPage?

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      Divider()
      VStack(spacing: 0) {
        switch page {
        case .layout: LayoutSettings(model: model)
        case .rules: RuleSettings(model: model)
        case .keys: ShortcutSettings(model: model)
        case .raycast: RaycastSettings(model: model)
        case .general: GeneralSettings(model: model)
        case .setup:
          SetupSettings(model: model) { page = $0 }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background(Color(nsColor: .windowBackgroundColor))
    }
    .ignoresSafeArea()
    .onChange(of: model.issue) {
      if model.issue == nil { model.showingIssue = false }
    }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 9) {
        Image(systemName: "square.grid.2x2.fill")
          .font(.system(size: 18, weight: .medium))
          .foregroundStyle(.white)
          .frame(width: 33, height: 33)
          .background(
            LinearGradient(
              colors: [
                Color(red: 0.14, green: 0.76, blue: 0.87),
                Color(red: 0.09, green: 0.34, blue: 0.89),
              ], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 9)
          )
          .accessibilityHidden(true)
        Text("Wahoo").font(.system(size: 20, weight: .bold, design: .rounded))
      }
      .padding(.leading, 8).padding(.bottom, 22)
      ForEach(SettingsPage.allCases, id: \.self) { item in
        let selected = item == page
        Button {
          page = item
        } label: {
          HStack(spacing: 9) {
            Image(systemName: item.symbol)
              .font(.system(size: 15, weight: .medium))
              .foregroundStyle(selected ? Color.white : Color.accentColor)
              .frame(width: 21)
            Text(item.rawValue).fontWeight(selected ? .semibold : .regular)
              .foregroundStyle(selected ? Color.white : Color.primary)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 10)
          .frame(height: 34)
          .contentShape(Rectangle())
          .background(
            selected ? Color.accentColor : Color.primary.opacity(hover == item ? 0.065 : 0),
            in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? item : nil }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("page." + item.rawValue)
      }
      Spacer()
      Divider().padding(.horizontal, 6)
      if let issue = model.issue {
        IssueButton(issue: issue) { model.showingIssue = true }
          .popover(isPresented: $model.showingIssue, arrowEdge: .trailing) {
            IssueDetails(model: model)
          }
      } else {
        HStack(spacing: 8) {
          Circle().fill(model.paused ? Color.secondary : Color.green)
            .frame(width: 8, height: 8)
          Text(model.paused ? "Paused" : "Active")
            .font(.callout.weight(.medium)).foregroundStyle(.secondary)
          Spacer()
          Button {
            model.togglePause?()
          } label: {
            Image(systemName: model.paused ? "play.fill" : "pause.fill")
              .font(.caption).frame(width: 24, height: 24)
              .background(.primary.opacity(0.08), in: Circle())
          }
          .buttonStyle(.plain)
          .help(model.paused ? "Resume Wahoo" : "Pause Wahoo and release its shortcuts")
          .accessibilityLabel(model.paused ? "Resume Wahoo" : "Pause Wahoo")
        }
        .padding(.horizontal, 9).padding(.top, 9)
      }
    }
    .padding(.horizontal, 12).padding(.top, 50).padding(.bottom, 18)
    .frame(width: 184)
    .background(SidebarMaterial())
  }
}

struct PaneHeader<Accessory: View>: View {
  let title: String
  @ViewBuilder let accessory: () -> Accessory
  init(_ title: String, @ViewBuilder accessory: @escaping () -> Accessory) {
    self.title = title
    self.accessory = accessory
  }
  var body: some View {
    HStack(spacing: 12) {
      Text(title).font(.system(size: 23, weight: .bold)).accessibilityAddTraits(.isHeader)
      Spacer()
      accessory()
    }
    .frame(height: 32).padding(.top, 32).padding(.horizontal, 28).padding(.bottom, 18)
  }
}

struct PreferenceBox<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    VStack(spacing: 0) { content() }
      .padding(.horizontal, 15)
      .frame(maxWidth: .infinity)
      .background(
        Color(nsColor: .controlBackgroundColor).opacity(0.72),
        in: RoundedRectangle(cornerRadius: 13)
      )
      .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.09)))
  }
}

struct PreferenceRow<Control: View>: View {
  let title: String
  let detail: String?
  @ViewBuilder let control: () -> Control
  init(_ title: String, _ detail: String? = nil, @ViewBuilder control: @escaping () -> Control) {
    self.title = title
    self.detail = detail
    self.control = control
  }
  var body: some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
        if let detail {
          Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(
            horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 6)
      control()
    }
    .padding(.vertical, 10).frame(minHeight: 46)
  }
}

struct SectionLabel: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
  }
}
