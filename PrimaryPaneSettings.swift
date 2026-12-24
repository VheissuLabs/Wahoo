import SwiftUI

// Edit all three layouts without switching the active desktop. Apply writes
// one coherent change even if the slider moved through many values.
struct PrimaryPaneSettings: View {
  @ObservedObject var model: SettingsModel
  let dismiss: () -> Void
  @State private var draft: [TileLayout: PrimaryPane]
  @State private var original: [TileLayout: PrimaryPane]

  init(model: SettingsModel, dismiss: @escaping () -> Void) {
    self.model = model
    self.dismiss = dismiss
    _draft = State(initialValue: model.preferences.primaryPanes)
    _original = State(initialValue: model.preferences.primaryPanes)
  }

  private var preview: Preferences {
    var prefs = model.preferences
    prefs.primaryPanes = draft
    return prefs
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Primary Panes").font(.headline)
      Text(
        "The first tile is primary. To swap it, focus another tile and choose Arrange window → Make primary. Settings apply across desktops for each layout."
      )
      .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
      GroupBox {
        VStack(spacing: 0) {
          ForEach(TileLayout.allCases, id: \.self) { layout in
            if let defaults = layout.pane() {
              if layout != .tall { Divider() }
              row(
                layout,
                pane: Binding(
                  get: { draft[layout] ?? defaults },
                  set: { draft[layout] = $0 == defaults ? nil : $0 }))
            }
          }
        }.padding(.horizontal, 6)
      }
      if let error = model.configError { Text(error).foregroundStyle(.orange) }
      if model.preferences.primaryPanes != original {
        Text("Pane settings changed elsewhere. Cancel and reopen to review the new settings.")
          .fixedSize(horizontal: false, vertical: true).foregroundStyle(.orange)
      }
      HStack {
        Button("Reset to Defaults") { draft = [:] }
          .disabled(draft.isEmpty).accessibilityIdentifier("panes.reset")
        Spacer()
        Button("Cancel", action: dismiss).keyboardShortcut(.cancelAction)
        Button("Apply") {
          guard model.preferences.primaryPanes == original else { return }
          model.preferences.primaryPanes = draft
          if model.configError == nil { dismiss() }
        }.keyboardShortcut(.defaultAction)
          .disabled(
            draft == original || model.preferences.primaryPanes != original
              || model.configError != nil
          )
          .accessibilityIdentifier("panes.apply")
      }
    }.frame(width: 520).padding(22)
  }

  private func row(_ layout: TileLayout, pane: Binding<PrimaryPane>) -> some View {
    let dimension = layout == .wide ? "Height" : "Width"
    let label = "\(layout.rawValue) primary \(dimension.lowercased())"
    return HStack(spacing: 20) {
      LayoutThumbnail(
        layout: layout, count: 5, prefs: preview, spacing: model.spacing, selected: true
      )
      .frame(width: 146, height: 82).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(layout.rawValue).fontWeight(.semibold)
          Spacer()
          if layout.positions.count > 1 {
            Picker("\(layout.rawValue) primary position", selection: pane.position) {
              ForEach(layout.positions, id: \.self) { side in
                Text(side.rawValue.capitalized).tag(side)
              }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 148)
          } else {
            Text("Center with 3+ windows").font(.callout).foregroundStyle(.secondary)
          }
        }
        HStack {
          Text(dimension)
          Slider(
            value: Binding(
              get: { Double(pane.wrappedValue.percent) },
              set: { pane.wrappedValue.percent = Int($0.rounded()) }),
            in: Double(PrimaryPane.range.lowerBound)...Double(PrimaryPane.range.upperBound), step: 1
          )
          .accessibilityLabel(label)
          .accessibilityValue("\(pane.wrappedValue.percent) percent")
          Text("\(pane.wrappedValue.percent)%").monospacedDigit().frame(
            width: 38, alignment: .trailing)
        }
      }
    }.padding(.vertical, 9)
  }
}
