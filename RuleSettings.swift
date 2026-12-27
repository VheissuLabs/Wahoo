import SwiftUI
import UniformTypeIdentifiers

private struct RuleTarget: Identifiable, Hashable {
  let name: String
  let key: String
  var id: String { key }
}

struct RuleSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var query = ""
  @State private var adding: RuleTarget?
  @State private var running = [RuleTarget]()
  @State private var pickerError: String?

  private var builtIns: [PlacementRule] {
    FloatingApp.defaults.map { app in
      let name = WindowName(app: app.name, bundle: app.bundle, title: "")
      return model.rules.rule(for: name, byTitle: false)
        ?? PlacementRule(app: app.name, key: app.bundle, title: nil, placement: .float)
    }.filter(matches)
  }

  private var custom: [PlacementRule] {
    let defaults = Set(FloatingApp.defaults.map(\.bundle))
    return model.rules.entries.filter {
      ($0.label != nil || !defaults.contains($0.key)) && matches($0)
    }.sorted {
      ($0.app, $0.label ?? "") < ($1.app, $1.label ?? "")
    }
  }

  private func matches(_ rule: PlacementRule) -> Bool {
    query.isEmpty || rule.app.localizedCaseInsensitiveContains(query)
      || rule.key.localizedCaseInsensitiveContains(query)
      || (rule.label?.localizedCaseInsensitiveContains(query) ?? false)
  }

  var body: some View {
    Form {
      Section {
        HStack(spacing: 12) {
          RuleFilter(text: $query)
          Menu {
            Button("Choose Application…") { chooseApp() }
            if !running.isEmpty {
              Divider()
              ForEach(running) { app in
                Button(app.name) { adding = app }
              }
            }
          } label: {
            Label("Add Rule", systemImage: "plus")
          }.fixedSize().disabled(!model.rulesReadable)
            .help("Choose a running app or browse for another application")
        }.settingsTarget(.rules)
        if let error = model.ruleError ?? pickerError { SettingsWarning(error) }
      } footer: {
        Text("Exact titles take priority over wildcards. Wildcards take priority over app rules.")
      }
      if !custom.isEmpty { rows("Your Rules", custom, builtIn: false) }
      if !builtIns.isEmpty { rows("Floats by Default", builtIns, builtIn: true) }
      if custom.isEmpty && builtIns.isEmpty {
        ContentUnavailableView {
          Label("No matching rules", systemImage: "magnifyingglass")
        } description: {
          Text("Filter by app name, bundle ID or window title.")
        } actions: {
          Button("Clear Filter") { query = "" }
        }
      }
    }.formStyle(.grouped)
      .onAppear { updateApps() }
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
        _ in
        updateApps()
      }
      .sheet(item: $adding) { target in
        AddRuleSheet(target: target, rules: model.rules) { rule in
          query = ""
          model.setRule?(rule, false)
        }
      }
  }

  private func rows(_ header: String, _ list: [PlacementRule], builtIn: Bool) -> some View {
    Section {
      ForEach(list, id: \.identity) { rule in
        RuleRow(
          rule: rule, builtIn: builtIn, saved: model.rules.entries.contains(rule),
          edit: { rule, remove in model.setRule?(rule, remove) })
      }.disabled(!model.rulesReadable)
    } header: {
      Text(header)
    } footer: {
      if builtIn && query.isEmpty {
        Text(
          "Settings and Preferences windows usually float. Fixed-size windows stay outside the layout."
        )
      }
    }
  }

  private func updateApps() {
    var seen = Set<String>()
    running = NSWorkspace.shared.runningApplications.compactMap { app -> RuleTarget? in
      guard app.activationPolicy == .regular, !app.isTerminated, let name = app.localizedName,
        let key = app.bundleIdentifier, seen.insert(key).inserted
      else { return nil }
      return RuleTarget(name: name, key: key)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  private func chooseApp() {
    guard let window = NSApp.keyWindow else { return }
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.application]
    picker.allowsMultipleSelection = false
    picker.directoryURL = URL(fileURLWithPath: "/Applications")
    picker.prompt = "Choose"
    pickerError = nil
    picker.beginSheetModal(for: window) { response in
      guard response == .OK, let url = picker.url else { return }
      guard let key = Bundle(url: url)?.bundleIdentifier, key != Bundle.main.bundleIdentifier else {
        pickerError = "Choose an application with windows Wahoo can manage."
        return
      }
      adding = RuleTarget(name: url.deletingPathExtension().lastPathComponent, key: key)
    }
  }
}

// Filter this pane independently of the sidebar's settings search.
private struct RuleFilter: NSViewRepresentable {
  @Binding var text: String

  final class Coordinator: NSObject, NSSearchFieldDelegate {
    let query: Binding<String>
    init(_ query: Binding<String>) { self.query = query }
    func controlTextDidChange(_ notification: Notification) {
      if let field = notification.object as? NSSearchField {
        query.wrappedValue = field.stringValue
      }
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator($text) }
  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField()
    field.placeholderString = "Filter apps or titles"
    field.setAccessibilityLabel("Filter apps or titles")
    field.delegate = context.coordinator
    field.maximumRecents = 0
    return field
  }
  func updateNSView(_ view: NSSearchField, context: Context) {
    if view.stringValue != text { view.stringValue = text }
  }
}

extension PlacementRule {
  fileprivate var identity: [String] { [key, title ?? "", titlePattern ?? ""] }
}

private struct RuleRow: View {
  let rule: PlacementRule
  let builtIn: Bool
  let saved: Bool
  let edit: (PlacementRule, Bool) -> Void
  var body: some View {
    HStack(spacing: 11) {
      ApplicationIcon(bundle: rule.key)
      VStack(alignment: .leading, spacing: 2) {
        Text(rule.app).lineLimit(1)
        if let title = rule.label {
          Text(title).lineLimit(1).truncationMode(.middle).font(.callout).foregroundStyle(
            .secondary
          ).help(title)
        }
      }.help(rule.key)
      Spacer(minLength: 4)
      if saved {
        Button {
          edit(rule, true)
        } label: {
          Image(systemName: builtIn ? "arrow.counterclockwise" : "minus.circle")
            .frame(width: 19, height: 20)
        }
        .buttonStyle(.borderless)
        .help(builtIn ? "Restore default" : "Remove rule")
        .accessibilityLabel((builtIn ? "Restore default for " : "Remove rule for ") + rule.app)

      }
      Picker(
        "Placement for " + rule.app,
        selection: Binding(
          get: { rule.placement },
          set: { value in
            var updated = rule
            updated.placement = value
            edit(updated, builtIn && value == .float)
          })
      ) {
        Text("Float").tag(Placement.float)
        Text("Tile").tag(Placement.tile)
      }
      .labelsHidden().pickerStyle(.segmented).frame(width: 120)
    }

  }
}

private struct ApplicationIcon: View {
  let bundle: String
  @State private var icon: NSImage?
  var body: some View {
    Group {
      if let icon {
        Image(nsImage: icon).resizable()
      } else {
        Image(systemName: "macwindow").font(.title3).foregroundStyle(.secondary)
      }
    }.frame(width: 23, height: 23).accessibilityHidden(true)
      .task(id: bundle) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else {
          return
        }
        icon = NSWorkspace.shared.icon(forFile: url.path)
      }
  }
}

private struct AddRuleSheet: View {
  let target: RuleTarget
  let rules: Rules
  let save: (PlacementRule) -> Void
  @Environment(\.dismiss) private var dismiss
  private enum Match { case app, exact, wildcard }
  @State private var match = Match.app
  @State private var title = ""
  @State private var placement = Placement.float
  @FocusState private var editingTitle: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 10) {
        ApplicationIcon(bundle: target.key)
        Text(target.name).font(.headline).lineLimit(1)
      }
      Form {
        Picker("Match", selection: $match) {
          Text("All windows").tag(Match.app)
          Text("Exact title").tag(Match.exact)
          Text("Wildcard title").tag(Match.wildcard)
        }.pickerStyle(.segmented)
        if match != .app {
          TextField("Window title", text: $title)
            .textFieldStyle(.roundedBorder)
            .focused($editingTitle)
          LabeledContent("") {
            Text(
              match == .wildcard
                ? "In Settings - *, the * matches any text, even an empty string. Match capitalization and spaces."
                : "Wahoo stores this title locally. Match capitalization and spacing exactly."
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(
              horizontal: false, vertical: true)
          }
        }
        Picker("Placement", selection: $placement) {
          Text("Float").tag(Placement.float)
          Text("Tile").tag(Placement.tile)
        }.pickerStyle(.segmented)
      }.formStyle(.columns)
        .onChange(of: match) { editingTitle = match != .app }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save Rule") {
          save(
            PlacementRule(
              app: target.name, key: target.key, title: match == .exact ? title : nil,
              placement: placement, titlePattern: match == .wildcard ? title : nil))
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          match == .exact && title.isEmpty
            || match == .wildcard && !PlacementRule.validPattern(title))
      }
    }
    .frame(width: 440).padding(20)
    .onAppear {
      let name = WindowName(app: target.name, bundle: target.key, title: "")
      placement =
        rules.rule(for: name, byTitle: false)?.placement
        ?? (name.defaultPlacement == .float ? .tile : .float)
    }
  }
}
