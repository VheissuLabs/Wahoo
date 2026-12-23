import Cocoa
import SwiftUI

// Only create the window on demand. Wahoo remains an accessory app and its own
// preferences never participate in the user's tiling layout.
final class SettingsWindow: NSObject, NSWindowDelegate {
  let window: NSWindow
  private let model: SettingsModel
  let navigation: SettingsNavigation

  init(model: SettingsModel, page: SettingsPage = .layout, defaults: UserDefaults? = .standard) {
    self.model = model
    navigation = SettingsNavigation(model: model, page: page)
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
    window.contentView = SettingsSplitView(
      frame: NSRect(origin: .zero, size: size), model: model, navigation: navigation,
      defaults: defaults)
    window.center()
    if defaults === UserDefaults.standard { window.setFrameAutosaveName("Wahoo Settings") }
  }

  func show() {
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  func windowDidBecomeKey(_ notification: Notification) {
    model.checkDesktopKeys()
  }

  @objc func findSettings(_ sender: Any?) {
    guard window.isKeyWindow, window.attachedSheet == nil else { return }
    navigation.field.selectText(sender)
  }

  func windowWillClose(_ notification: Notification) {
    navigation.cancel()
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
    edit.addItem(.separator())
    edit.addItem(
      withTitle: "Find Settings…", action: #selector(findSettings(_:)), keyEquivalent: "f")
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
    case .layout: "rectangle.split.2x2"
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

// Keep both hosting views alive during a drag. AppKit handles tracking,
// cursor feedback and the accessible splitter without a global event monitor.
final class SettingsSplitView: NSSplitView, NSSplitViewDelegate {
  static let defaultWidth: CGFloat = 196
  static let widthKey = "SettingsSidebarWidth"
  private static let widths: ClosedRange<CGFloat> = 176...360
  private static let minimumDetail: CGFloat = 528
  private let defaults: UserDefaults?
  private var preferredWidth: CGFloat

  init(frame: NSRect, model: SettingsModel, navigation: SettingsNavigation, defaults: UserDefaults?)
  {
    self.defaults = defaults
    let saved = CGFloat(defaults?.double(forKey: Self.widthKey) ?? 0)
    preferredWidth = Self.widths.contains(saved) ? saved : Self.defaultWidth
    super.init(frame: frame)
    isVertical = true
    dividerStyle = .thin
    // Hosting views installed directly as window content can reset its
    // minimum size. AppKit owns both pane frames and the window minimum.
    let sidebar = NSHostingView(rootView: SettingsSidebar(model: model, navigation: navigation))
    let detail = NSHostingView(rootView: SettingsDetail(model: model, navigation: navigation))
    sidebar.sizingOptions = []
    detail.sizingOptions = []
    addArrangedSubview(sidebar)
    addArrangedSubview(detail)
    delegate = self
    layoutPanes()
  }

  required init?(coder: NSCoder) { nil }

  private var maximumWidth: CGFloat {
    max(
      Self.widths.lowerBound,
      min(Self.widths.upperBound, bounds.width - dividerThickness - Self.minimumDetail))
  }

  private func layoutPanes() {
    let width = min(preferredWidth, maximumWidth)
    let left = width + dividerThickness
    arrangedSubviews[0].frame = CGRect(x: 0, y: 0, width: width, height: bounds.height)
    arrangedSubviews[1].frame = CGRect(
      x: left, y: 0, width: max(0, bounds.width - left), height: bounds.height)
  }

  func splitView(_ splitView: NSSplitView, resizeSubviewsWithOldSize oldSize: NSSize) {
    layoutPanes()
  }

  func splitView(
    _ splitView: NSSplitView, constrainMinCoordinate proposed: CGFloat, ofSubviewAt index: Int
  ) -> CGFloat {
    max(proposed, Self.widths.lowerBound)
  }

  func splitView(
    _ splitView: NSSplitView, constrainMaxCoordinate proposed: CGFloat, ofSubviewAt index: Int
  ) -> CGFloat {
    min(proposed, maximumWidth)
  }

  func splitView(
    _ splitView: NSSplitView, effectiveRect proposed: NSRect, forDrawnRect drawn: NSRect,
    ofDividerAt index: Int
  ) -> NSRect {
    proposed.union(drawn.insetBy(dx: -5, dy: 0))
  }

  func splitViewDidResizeSubviews(_ notification: Notification) {
    // A narrower window can temporarily limit the sidebar. Keep the
    // user's chosen width so it returns when there is room again.
    guard let width = arrangedSubviews.first?.frame.width, Self.widths.contains(width),
      width != min(preferredWidth, maximumWidth)
    else { return }
    preferredWidth = width
    defaults?.set(width, forKey: Self.widthKey)
  }

  override func mouseDown(with event: NSEvent) {
    guard event.clickCount == 2 else { return super.mouseDown(with: event) }
    setPosition(Self.defaultWidth, ofDividerAt: 0)
    defaults?.removeObject(forKey: Self.widthKey)
  }
}

private struct SettingsDetail: View {
  @ObservedObject var model: SettingsModel
  @ObservedObject var navigation: SettingsNavigation

  var body: some View {
    ZStack(alignment: .top) {
      // Keep the current pane alive while searching. Escape restores the
      // same scroll position, preview count and expanded shortcut groups.
      ScrollViewReader { reader in
        detail
          .environment(\.settingsTarget, navigation.jump?.target)
          .task(id: navigation.jump) {
            guard let jump = navigation.jump else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            reader.scrollTo(jump.target, anchor: .center)
            do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
            if navigation.jump == jump { navigation.jump = nil }
          }
      }
      .opacity(navigation.searching ? 0 : 1)
      .allowsHitTesting(!navigation.searching)
      .disabled(navigation.searching)
      .accessibilityHidden(navigation.searching)
      if navigation.searching {
        SettingsResults(navigation: navigation, results: navigation.results)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(SettingsSurface.canvas)
    .ignoresSafeArea()
  }

  private var detail: some View {
    VStack(spacing: 0) {
      switch navigation.page {
      case .layout: LayoutSettings(model: model)
      case .rules: RuleSettings(model: model)
      case .keys: ShortcutSettings(model: model)
      case .raycast: RaycastSettings(model: model)
      case .general: GeneralSettings(model: model)
      case .setup:
        SetupSettings(model: model) { navigation.show($0) }
      }
    }
  }

}

private struct SettingsSidebar: View {
  @ObservedObject var model: SettingsModel
  @ObservedObject var navigation: SettingsNavigation
  @State private var hover: SettingsPage?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "square.grid.2x2.fill")
          .font(.system(size: 19, weight: .medium))
          .foregroundStyle(.white)
          .frame(width: 36, height: 36)
          .background(
            LinearGradient(
              colors: [
                Color(red: 0.14, green: 0.77, blue: 0.88),
                Color(red: 0.09, green: 0.32, blue: 0.9),
              ], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 9)
          )
          .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.23)))
          .shadow(color: .black.opacity(0.11), radius: 2, y: 1)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text("Wahoo").font(.system(size: 19, weight: .bold, design: .rounded))
          Text("Settings").font(.callout).foregroundStyle(.secondary)
        }
      }
      .padding(.leading, 8).padding(.bottom, 18)
      SettingsSearchField(field: navigation.field)
        .frame(height: 28).padding(.horizontal, 3)
      navigationGroup("Windows", [.layout, .rules, .keys])
      navigationGroup("App", [.general, .raycast, .setup])
      Spacer(minLength: 8)
      Divider().padding(.horizontal, 6).padding(.bottom, 10)
      if let issue = model.issue {
        IssueButton(issue: issue) { model.showingIssue = true }
          .popover(isPresented: $model.showingIssue, arrowEdge: .trailing) {
            IssueDetails(model: model)
          }
      } else {
        HStack(spacing: 9) {
          Circle().fill(model.paused ? Color.secondary : Color.green)
            .frame(width: 8, height: 8)
            .background(
              (model.paused ? Color.secondary : Color.green).opacity(0.12),
              in: Circle().inset(by: -4))
          Text(model.paused ? "Paused" : "Active")
            .font(.callout.weight(.medium))
          Spacer()
          Button {
            model.togglePause?()
          } label: {
            Image(systemName: model.paused ? "play.fill" : "pause.fill")
              .font(.caption).frame(width: 26, height: 26)
              .background(.primary.opacity(0.07), in: Circle())
          }
          .buttonStyle(.plain)
          .help(model.paused ? "Resume Wahoo" : "Pause Wahoo and release its shortcuts")
          .accessibilityLabel(model.paused ? "Resume Wahoo" : "Pause Wahoo")
        }
        .padding(.horizontal, 11).frame(height: 34)
      }
    }
    .padding(.horizontal, 12).padding(.top, 46).padding(.bottom, 13)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(SidebarMaterial())
    .ignoresSafeArea()
    .onChange(of: model.issue) {
      if model.issue == nil { model.showingIssue = false }
    }
  }

  private func navigationGroup(_ name: String, _ pages: [SettingsPage]) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        .padding(.leading, 10).padding(.bottom, 3).accessibilityAddTraits(.isHeader)
      ForEach(pages, id: \.self) { item in
        let selected = item == navigation.page && !navigation.searching
        Button {
          navigation.show(item)
        } label: {
          HStack(spacing: 10) {
            PageIcon(page: item, selected: selected)
            Text(item.rawValue).fontWeight(selected ? .semibold : .regular)
              .foregroundStyle(selected ? Color.white : Color.primary)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 9)
          .frame(height: 37)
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
    }.padding(.top, 20)
  }
}

struct PageIcon: View {
  let page: SettingsPage
  var selected = false
  private var color: Color {
    switch page {
    case .layout: .blue
    case .rules: Color(red: 0.02, green: 0.58, blue: 0.62)
    case .keys: .indigo
    case .raycast: .pink
    case .general: .gray
    case .setup: Color(red: 0.10, green: 0.62, blue: 0.46)
    }
  }

  var body: some View {
    Image(systemName: page.symbol)
      .font(.system(size: 13, weight: .semibold))
      .foregroundStyle(.white).frame(width: 23, height: 23)
      .background(
        (selected ? Color.white.opacity(0.18) : color).gradient,
        in: RoundedRectangle(cornerRadius: 6)
      )
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.14)))
      .accessibilityHidden(true)
  }
}

// Use native colors in sheets too, where AppKit can supply a different
// appearance from the main window.
enum SettingsSurface {
  static let canvas = Color(
    nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor(srgbRed: 0.102, green: 0.105, blue: 0.116, alpha: 1)
        : NSColor(srgbRed: 0.963, green: 0.968, blue: 0.978, alpha: 1)
    })
  static let panel = Color(
    nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor(srgbRed: 0.151, green: 0.157, blue: 0.170, alpha: 1) : .white
    })
  static let border = Color.primary.opacity(0.10)
  static let inset: CGFloat = 24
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
      Text(title).font(.system(size: 22, weight: .bold)).accessibilityAddTraits(.isHeader)
        .fixedSize()
      Spacer(minLength: 0)
      accessory()
    }
    .frame(height: 32).padding(.top, 30).padding(.horizontal, SettingsSurface.inset).padding(
      .bottom, 14
    )
    .overlay(alignment: .bottom) { Divider() }
  }
}

struct SettingsScroll<Content: View>: View {
  var spacing: CGFloat = 0
  @ViewBuilder let content: () -> Content

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: spacing) { content() }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SettingsSurface.inset)
        .padding(.top, 18).padding(.bottom, 24)
    }
  }
}

struct PreferenceBox<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    VStack(spacing: 0) { content() }
      .padding(.horizontal, 15)
      .frame(maxWidth: .infinity)
      .background(SettingsSurface.panel, in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(SettingsSurface.border))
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
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title).fontWeight(.medium)
        if let detail {
          Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(
            horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 4)
      control().fixedSize()
    }
    .padding(.vertical, 11).frame(minHeight: 46)
  }
}

struct SectionLabel: View {
  let text: String
  let symbol: String?
  init(_ text: String, symbol: String? = nil) {
    self.text = text
    self.symbol = symbol
  }
  var body: some View {
    HStack(spacing: 6) {
      if let symbol {
        Image(systemName: symbol).foregroundStyle(Color.accentColor)
          .frame(width: 17).accessibilityHidden(true)
      }
      Text(text).font(.headline).accessibilityAddTraits(.isHeader)
    }
  }
}

struct SettingLabelStyle: LabelStyle {
  func makeBody(configuration: LabelStyleConfiguration) -> some View {
    HStack(spacing: 7) {
      configuration.icon.foregroundStyle(Color.accentColor)
      configuration.title
    }
  }
}
