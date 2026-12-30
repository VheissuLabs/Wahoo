import SwiftUI

struct AppearanceSettings: View {
  @ObservedObject var model: SettingsModel

  var body: some View {
    Form {
      SpacingSettings(model: model)
      OutlineSettings(model: model)
    }.formStyle(.grouped)
  }
}

private struct SpacingSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var lastEdges: EdgePadding?
  private var prefs: Preferences { model.preferences }

  private var individual: Binding<Bool> {
    Binding(
      get: { model.preferences.edgePadding != nil },
      set: { enabled in
        if enabled {
          model.preferences.edgePadding = lastEdges ?? .uniform(model.preferences.padding)
        } else {
          lastEdges = model.preferences.edgePadding
          model.preferences.edgePadding = nil
        }
      })
  }

  var body: some View {
    Section {
      if prefs.spacingEnabled {
        LabeledContent("Mode") {
          Picker("Spacing mode", selection: $model.preferences.spacingMode) {
            Text("Custom").tag(SpacingMode.custom)
            Text("Match macOS").tag(SpacingMode.macOS)
          }
          .labelsHidden().pickerStyle(.segmented).fixedSize()
        }
        if prefs.spacingMode == .custom {
          customControls
        } else {
          LabeledContent {
            Text("\(model.systemMargin) pt").monospacedDigit()
          } label: {
            Text("Between windows and at screen edges")
            Text("Follows “Tiled windows have margins” in System Settings → Desktop & Dock.")
          }
        }
      } else {
        Text("Windows meet at the edges. Your spacing settings are saved.")
          .font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    } header: {
      HStack(spacing: 12) {
        Text("Spacing")
        Spacer()
        if prefs.spacingEnabled && prefs.spacingMode == .custom {
          Button("Reset") {
            lastEdges = nil
            var next = prefs
            next.gap = Int(defaultGap)
            next.padding = Int(defaultGap)
            next.edgePadding = nil
            model.preferences = next
          }
          .controlSize(.small)
          .disabled(
            prefs.gap == Int(defaultGap) && prefs.padding == Int(defaultGap)
              && prefs.edgePadding == nil
          )
          .help("Restore the window gap and all four screen edges to 8 points")
          .accessibilityIdentifier("spacing.reset")
        }
        Toggle("Spacing", isOn: $model.preferences.spacingEnabled)
          .toggleStyle(.switch).labelsHidden()
          .accessibilityIdentifier("spacing.enabled")
          .help("Use spacing between windows and at screen edges")
      }.settingsTarget(.spacing)
    }.onChange(of: model.preferences.padding) { lastEdges = nil }
  }

  @ViewBuilder private var customControls: some View {
    LabeledContent("Between windows") {
      SpacingControls(name: "Between windows", points: $model.preferences.gap)
    }
    LabeledContent("Screen edges") {
      HStack(spacing: 12) {
        Picker("Screen edges", selection: individual) {
          Text("All").tag(false)
          Text("Per edge").tag(true)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 124)
          .help("Set all four margins together or adjust each edge separately.")
        if let edges = Binding($model.preferences.edgePadding) {
          Picker("Padding units", selection: edges.unit) {
            Text("Points").tag(EdgePadding.Unit.points)
            Text("Pixels").tag(EdgePadding.Unit.pixels)
          }.labelsHidden().pickerStyle(.segmented).frame(width: 136)
            .help("Keep the same numbers. Pixels use each display’s backing scale.")
        } else {
          SpacingControls(name: "Screen edges", points: $model.preferences.padding)
        }
      }
    }
    if let edges = Binding($model.preferences.edgePadding) {
      HStack(spacing: 6) {
        edge("Top", value: edges.top)
        Spacer(minLength: 2)
        edge("Right", value: edges.right)
        Spacer(minLength: 2)
        edge("Bottom", value: edges.bottom)
        Spacer(minLength: 2)
        edge("Left", value: edges.left)
      }
    }
  }

  private func edge(_ name: String, value: Binding<Int>) -> some View {
    let unit = prefs.screenPadding.unit.rawValue
    let label = "\(name) padding"
    let amount = Binding<Int>(
      get: { value.wrappedValue },
      set: { new in
        value.wrappedValue = min(
          EdgePadding.range.upperBound, max(EdgePadding.range.lowerBound, new))
      })
    return HStack(spacing: 4) {
      Text(name)
      TextField(label, value: amount, format: .number.grouping(.never))
        .labelsHidden().monospacedDigit().multilineTextAlignment(.trailing).frame(width: 39)
        .accessibilityLabel(label).accessibilityIdentifier("padding.\(name)")
      Stepper(label, value: amount, in: EdgePadding.range)
        .labelsHidden().controlSize(.small)
        .accessibilityIdentifier("padding.\(name).step")
    }.help("\(label) from 0 to \(EdgePadding.range.upperBound) \(unit)")
  }
}

private struct SpacingControls: View {
  let name: String
  @Binding var points: Int
  var body: some View {
    HStack(spacing: 9) {
      Slider(
        value: Binding(get: { Double(points) }, set: { points = Int($0.rounded()) }),
        in: Double(Preferences.spacing.lowerBound)...Double(Preferences.spacing.upperBound)
      )
      .frame(minWidth: 104, idealWidth: 156, maxWidth: 156).accessibilityLabel(name)
      .accessibilityValue("\(points) points")
      Text("\(points) pt").monospacedDigit().frame(width: 38, alignment: .trailing)
      Stepper(name, value: $points, in: Preferences.spacing).labelsHidden().controlSize(.small)
    }
  }
}

private struct OutlineSettings: View {
  @ObservedObject var model: SettingsModel
  private var prefs: Preferences { model.preferences }

  var body: some View {
    Section("Outlines") {
      Toggle("Focused window", isOn: $model.preferences.showFocusOutline)
        .accessibilityLabel("Show focused window outline")
        .help("Follow the focused window, tiled or floating")
        .settingsTarget(.outlines)
      Toggle("Hide when alone", isOn: $model.preferences.hideFocusWhenAlone)
        .accessibilityLabel("Hide focus outline for a single window")
        .disabled(!prefs.showFocusOutline)
        .help("Hide the outline when only one window is visible. Floating windows count too.")
      Toggle("Drop target", isOn: $model.preferences.showDropOutline)
        .accessibilityLabel("Show drop target outline")
        .help("Preview swaps, stacking and edge drops")
      HStack(spacing: 20) {
        OutlineSample(prefs: prefs)
        VStack(spacing: 12) {
          LabeledContent("Color") {
            HStack {
              if prefs.outlineRGB != nil {
                Button("Reset Color") { model.preferences.resetOutlineColor() }
                  .help("Use the macOS accent color")
              }
              ColorPicker(
                "Outline color",
                selection: Binding(
                  get: { Color(nsColor: prefs.outlineColor) },
                  set: { model.preferences.outlineColor = NSColor($0) }
                ), supportsOpacity: false
              )
              .labelsHidden().fixedSize().help("Choose the color for both outlines")
              .accessibilityLabel("Outline color")
            }
          }
          LabeledContent("Opacity") {
            HStack(spacing: 8) {
              Slider(
                value: Binding(
                  get: { Double(prefs.outlineOpacity) },
                  set: { model.preferences.outlineOpacity = Int($0.rounded()) }
                ), in: 0...100
              )
              .frame(minWidth: 90, idealWidth: 156, maxWidth: 156)
              .accessibilityLabel("Outline opacity")
              .accessibilityValue("\(prefs.outlineOpacity) percent")
              .help("Adjust both the focused window and drop target outlines")
              Text("\(prefs.outlineOpacity)%").monospacedDigit().frame(
                width: 40, alignment: .trailing)
            }
          }
        }
      }.padding(.vertical, 4)
    }
  }
}

private struct OutlineSample: View {
  let prefs: Preferences

  var body: some View {
    ZStack {
      LinearGradient(
        colors: [
          Color(red: 0.11, green: 0.29, blue: 0.66),
          Color(red: 0.24, green: 0.67, blue: 0.85),
          Color(red: 0.38, green: 0.79, blue: 0.73),
        ], startPoint: .bottomLeading, endPoint: .topTrailing)
      exampleWindow.opacity(0.72).offset(x: 21, y: -9)
      exampleWindow.overlay {
        if prefs.showFocusOutline || prefs.showDropOutline {
          Image(nsImage: ring)
            .opacity(Double(prefs.outlineOpacity) / 100)
        }
      }.offset(x: -13, y: 7)
      if !prefs.showFocusOutline && prefs.showDropOutline {
        Image(systemName: "cursorarrow").font(.title.bold())
          .foregroundStyle(.white).shadow(radius: 2).offset(x: 35, y: 22)
      }
    }
    .frame(width: 176, height: 108)
    .clipShape(RoundedRectangle(cornerRadius: 9))
    .accessibilityHidden(true)
  }

  // Keep the preview local to this view. No panel or live window capture.
  private var ring: NSImage {
    let color = prefs.outlineColor
    return NSImage(size: CGSize(width: 115, height: 78), flipped: false) { rect in
      OutlineView.drawRing(in: rect, color: color)
      return true
    }
  }

  private var exampleWindow: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 3) {
        ForEach([Color.red, .yellow, .green], id: \.self) { color in
          Circle().fill(color).frame(width: 5, height: 5)
        }
      }
      Divider()
      HStack(spacing: 6) {
        RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(0.1)).frame(width: 25)
        VStack(alignment: .leading, spacing: 5) {
          Capsule().fill(.primary.opacity(0.13)).frame(height: 4)
          Capsule().fill(.primary.opacity(0.1)).frame(width: 38, height: 4)
          Capsule().fill(.primary.opacity(0.1)).frame(width: 44, height: 4)
        }
      }
    }
    .padding(10).frame(width: 105, height: 68)
    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 15))
    .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
  }
}
