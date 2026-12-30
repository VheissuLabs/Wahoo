import Cocoa
import SwiftUI

// Only create the window on demand. AppKit owns the title bar, sidebar
// material, splitter and window controls. The panes supply their content.
final class SettingsWindow: NSObject, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation {
  let window: NSWindow
  private let model: SettingsModel
  let navigation: SettingsNavigation
  let split: SettingsSplitView
  private let history = NSToolbarItemGroup(itemIdentifier: .init("Wahoo.history"))

  init(model: SettingsModel, page: SettingsPage = .layout, defaults: UserDefaults? = .standard) {
    self.model = model
    navigation = SettingsNavigation(model: model, page: page)
    let size = NSSize(width: 824, height: 664)
    let frame = NSRect(origin: .zero, size: size)
    split = SettingsSplitView(frame: frame)
    window = NSWindow(
      contentRect: frame,
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: true)
    super.init()
    let controller = SettingsSplitController()
    split.isVertical = true
    split.dividerStyle = .thin
    controller.splitView = split
    let menu = NSHostingController(rootView: SettingsSidebar(model: model, navigation: navigation))
    let content = NSHostingController(
      rootView: SettingsDetail(model: model, navigation: navigation))
    menu.sizingOptions = []
    content.sizingOptions = []
    let sidebar = NSSplitViewItem(sidebarWithViewController: menu)
    sidebar.minimumThickness = SettingsSplitView.widths.lowerBound
    sidebar.maximumThickness = SettingsSplitView.widths.upperBound
    sidebar.canCollapse = false
    sidebar.holdingPriority = .init(240)
    let detail = NSSplitViewItem(viewController: content)
    detail.minimumThickness = 528
    controller.addSplitViewItem(sidebar)
    controller.addSplitViewItem(detail)
    window.contentViewController = controller
    window.isReleasedWhenClosed = false
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.delegate = self

    history.isNavigational = true
    history.selectionMode = .momentary
    history.subitems = [
      direction("Back", "chevron.backward", #selector(previousPane(_:))),
      direction("Forward", "chevron.forward", #selector(nextPane(_:))),
    ]
    let toolbar = NSToolbar(identifier: "WahooSettings")
    toolbar.displayMode = .iconOnly
    toolbar.delegate = self
    window.toolbarStyle = .unified
    window.toolbar = toolbar
    navigation.didNavigate = { [weak self] in self?.updateToolbar() }
    updateToolbar()

    window.contentMinSize = NSSize(width: 760, height: 540)
    window.setContentSize(size)
    window.center()
    if defaults === UserDefaults.standard { window.setFrameAutosaveName("Wahoo Settings") }
    split.configure(sidebar: menu.view, defaults: defaults)
  }

  private func direction(_ title: String, _ symbol: String, _ action: Selector) -> NSToolbarItem {
    let item = NSToolbarItem(itemIdentifier: .init("Wahoo." + title))
    item.label = title
    item.toolTip = title
    item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
    item.autovalidates = false
    item.target = self
    item.action = action
    return item
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.sidebarTrackingSeparator, history.itemIdentifier, .flexibleSpace]
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarDefaultItemIdentifiers(toolbar)
  }

  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    id == history.itemIdentifier ? history : nil
  }

  private func updateToolbar() {
    window.title = navigation.searching ? "Search Results" : navigation.page.rawValue
    history.subitems[0].isEnabled = navigation.canGoBack
    history.subitems[1].isEnabled = navigation.canGoForward
  }

  @objc func previousPane(_ sender: Any?) { navigation.back() }
  @objc func nextPane(_ sender: Any?) { navigation.forward() }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    guard window.isKeyWindow, window.attachedSheet == nil else { return false }
    switch menuItem.action {
    case #selector(previousPane(_:)): return navigation.canGoBack
    case #selector(nextPane(_:)): return navigation.canGoForward
    default: return true
    }
  }

  func show() {
    if NSApp.isHidden { NSApp.unhide(nil) }
    if window.isMiniaturized { window.deminiaturize(nil) }
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    // Activation can still be pending when another app owns the menu bar.
    if !NSApp.isActive { window.orderFrontRegardless() }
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
      withTitle: Installation.current.quitTitle, action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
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
    let view = submenu("View")
    view.addItem(withTitle: "Back", action: #selector(previousPane(_:)), keyEquivalent: "[")
    view.addItem(withTitle: "Forward", action: #selector(nextPane(_:)), keyEquivalent: "]")
    NSApp.mainMenu = bar
  }
}

enum SettingsPage: String, CaseIterable {
  case layout = "Layout"
  case appearance = "Appearance"
  case rules = "Window Rules"
  case keys = "Shortcuts"
  case raycast = "Raycast"
  case general = "General"
  case setup = "Setup"

  var symbol: String {
    switch self {
    case .layout: "rectangle.split.2x2"
    case .appearance: "paintpalette"
    case .rules: "macwindow.on.rectangle"
    case .keys: "keyboard"
    case .raycast: "command"
    case .general: "gearshape"
    case .setup: "checklist"
    }
  }
}

// Let the pointer catch either side of the thin divider without
// changing the sidebar's appearance or replacing AppKit's drag behavior.
private final class SettingsSplitController: NSSplitViewController {
  override func splitView(
    _ splitView: NSSplitView, effectiveRect proposed: NSRect, forDrawnRect drawn: NSRect,
    ofDividerAt index: Int
  ) -> NSRect {
    let normal = super.splitView(
      splitView, effectiveRect: proposed, forDrawnRect: drawn, ofDividerAt: index)
    return normal.union(drawn.insetBy(dx: -5, dy: 0))
  }
}

// Remember a width separately from the window's frame. The preference
// yields to AppKit's drag and minimum sizes, then returns when space permits.
final class SettingsSplitView: NSSplitView {
  static let defaultWidth: CGFloat = 196
  static let widthKey = "SettingsSidebarWidth"
  static let widths: ClosedRange<CGFloat> = 176...360
  private var defaults: UserDefaults?
  private var preferred: NSLayoutConstraint?

  func configure(sidebar: NSView, defaults: UserDefaults?) {
    self.defaults = defaults
    let saved = CGFloat(defaults?.double(forKey: Self.widthKey) ?? 0)
    let width = Self.widths.contains(saved) ? saved : Self.defaultWidth
    let constraint = sidebar.widthAnchor.constraint(equalToConstant: width)
    constraint.priority = .init(480)
    constraint.isActive = true
    preferred = constraint
    window?.contentView?.layoutSubtreeIfNeeded()
  }

  private func rememberWidth() {
    guard let width = arrangedSubviews.first?.frame.width, Self.widths.contains(width),
      width != preferred?.constant
    else { return }
    preferred?.constant = width
    defaults?.set(width, forKey: Self.widthKey)
  }

  override func setPosition(_ position: CGFloat, ofDividerAt index: Int) {
    super.setPosition(position, ofDividerAt: index)
    rememberWidth()
  }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 {
      preferred?.constant = Self.defaultWidth
      defaults?.removeObject(forKey: Self.widthKey)
      return
    }
    let start = arrangedSubviews.first?.frame.width
    super.mouseDown(with: event)
    if start != arrangedSubviews.first?.frame.width { rememberWidth() }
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
  }

  private var detail: some View {
    Group {
      switch navigation.page {
      case .layout: LayoutSettings(model: model)
      case .appearance: AppearanceSettings(model: model)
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

  private var selection: Binding<SettingsPage?> {
    Binding(
      get: { navigation.searching ? nil : navigation.page },
      set: { page in
        if let page { navigation.show(page) }
      })
  }

  var body: some View {
    VStack(spacing: 0) {
      SettingsSearchField(field: navigation.field)
        .padding(.horizontal, 11).padding(.top, 4).padding(.bottom, 9)
      List(selection: selection) {
        Section { pages([.general, .layout, .appearance, .rules, .keys]) }
        Section { pages([.raycast, .setup]) }
      }.listStyle(.sidebar)
      Divider().padding(.horizontal, 12)
      if let issue = model.issue {
        IssueButton(issue: issue) { model.showingIssue = true }
          .padding(12)
          .popover(isPresented: $model.showingIssue, arrowEdge: .trailing) {
            IssueDetails(model: model)
          }
      } else {
        HStack {
          Label(model.paused ? "Paused" : "Active", systemImage: "square.grid.2x2.fill")
            .foregroundStyle(.secondary)
          Spacer()
          Button {
            model.togglePause?()
          } label: {
            Label(
              model.paused ? "Resume Wahoo" : "Pause Wahoo",
              systemImage: model.paused ? "play.fill" : "pause.fill")
          }
          .labelStyle(.iconOnly).buttonStyle(.borderless)
          .help(model.paused ? "Resume Wahoo" : "Pause Wahoo and release its shortcuts")
        }.padding(.horizontal, 18).padding(.vertical, 14)
      }
    }
    .onChange(of: model.issue) {
      if model.issue == nil { model.showingIssue = false }
    }
  }

  private func pages(_ pages: [SettingsPage]) -> some View {
    ForEach(pages, id: \.self) { item in
      Label {
        Text(item.rawValue)
      } icon: {
        PageIcon(page: item)
      }
      .tag(item)
      .accessibilityIdentifier("page." + item.rawValue)
    }
  }
}

struct PageIcon: View {
  let page: SettingsPage
  private var color: Color {
    switch page {
    case .layout: .blue
    case .appearance: .orange
    case .rules: .teal
    case .keys: .indigo
    case .raycast: .pink
    case .general: .gray
    case .setup: .green
    }
  }

  var body: some View {
    Image(systemName: page.symbol)
      .font(.system(size: 13, weight: .medium))
      .foregroundStyle(.white).frame(width: 20, height: 20)
      .background(color.gradient, in: RoundedRectangle(cornerRadius: 5))
      .accessibilityHidden(true)
  }
}

struct SettingsWarning: View {
  let message: String
  init(_ message: String) { self.message = message }

  var body: some View {
    Label {
      Text(message).fixedSize(horizontal: false, vertical: true)
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
    }
  }
}
