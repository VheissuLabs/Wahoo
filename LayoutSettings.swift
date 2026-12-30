import SwiftUI

struct LayoutSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var count = 4
  @State private var showDesktops = false
  @State private var showPanes = false
  private var prefs: Preferences { model.preferences }
  private var optionHint: String {
    let action = prefs.drag == .float ? "Hold ⌥ to swap." : "Hold ⌥ to float."
    return action + " ⌥-drag to the left or right edge to tile again."
  }

  var body: some View {
    Form {
      Section("Default Layout") {
        LabeledContent("Preview") {
          HStack {
            Slider(
              value: Binding(get: { Double(count) }, set: { count = Int($0.rounded()) }),
              in: 1...10, step: 1
            )
            .frame(width: 158)
            .accessibilityLabel("Preview windows")
            .accessibilityValue(count == 1 ? "1 window" : "\(count) windows")
            .help("Preview 1 to 10 windows without changing your desktop")
            Text(count == 1 ? "1 window" : "\(count) windows")
              .monospacedDigit().frame(width: 76, alignment: .trailing)
              .accessibilityHidden(true)
          }
        }
        VStack(spacing: 13) {
          choices([.pinwheel, .dwindle, .scroll])
          choices([.tall, .wide, .centered])
          Text(
            count == 1
              ? "One window fills the available desktop."
              : prefs.layout.hint(
                in: prefs.primaryPanes, direction: prefs.pinwheelDirection,
                scrollStyle: prefs.scrollStyle)
          )
          .font(.callout).foregroundStyle(.secondary)
          .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 7).padding(.bottom, 4)
        .settingsTarget(.layouts)
        if prefs.layout == .scroll || prefs.desktopLayouts.values.contains(.scroll) {
          LabeledContent("Scroll style") {
            Picker("Scroll style", selection: $model.preferences.scrollStyle) {
              ForEach(ScrollStyle.allCases, id: \.self) { style in
                Text(style.label).tag(style)
              }
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
            .help(
              "Applies to all Scroll desktops. Full Width keeps windows on their current desktop.")
          }
        }
        if prefs.layout == .pinwheel {
          LabeledContent("Pinwheel direction") {
            Picker("Pinwheel direction", selection: $model.preferences.pinwheelDirection) {
              ForEach(PinwheelDirection.allCases, id: \.self) { direction in
                Text(direction.label).tag(direction)
              }
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
            .help("Mirror left and right on every desktop using Pinwheel.")
          }
        }
        HStack {
          Button("Adjust panes…") { showPanes = true }
            .help("Set the size and position of the first window in Tall, Wide and Centered")
            .settingsTarget(.primary)
          Spacer()
          if !prefs.desktopLayouts.isEmpty {
            Text("\(prefs.desktopLayouts.count) custom").foregroundStyle(.secondary)
          }
          Button("Desktop Layouts…") {
            model.checkDesktopKeys()
            showDesktops = true
          }.accessibilityLabel("Desktop layouts").settingsTarget(.desktops)
        }
      }
      SpacingSettings(model: model)
      Section("Mouse") {
        Picker(selection: $model.preferences.drag) {
          ForEach(DragBehavior.allCases, id: \.self) { mode in
            Text(mode.rawValue).tag(mode)
          }
        } label: {
          Text("Drag a tiled window")
          Text(optionHint)
        }.settingsTarget(.mouse)
        Toggle(
          "Drag an inside edge to resize adjacent tiles", isOn: $model.preferences.dragToResize
        )
        .accessibilityLabel("Resize tiles")
        Toggle(isOn: $model.preferences.dragToMaximize) {
          Text("Drag to the top edge to maximize")
          Text("Release at the top to fill the desktop. Drag down and release to restore the tile.")
        }
        .accessibilityLabel("Drag to maximize")
        Toggle(isOn: $model.preferences.doubleClickToMaximize) {
          Text("Double-click a title bar to maximize or restore")
          Text(
            "Requires the title bar double-click action in System Settings → Desktop & Dock to be set to Do Nothing."
          )
        }
        .accessibilityLabel("Double-click to maximize")
      }
      OutlineSettings(model: model)
    }.formStyle(.grouped)
      .sheet(isPresented: $showDesktops) {
        DesktopLayoutSettings(model: model) { showDesktops = false }
      }.sheet(isPresented: $showPanes) {
        PrimaryPaneSettings(model: model) { showPanes = false }
      }
  }

  private func choices(_ layouts: [TileLayout]) -> some View {
    HStack(spacing: 14) {
      ForEach(layouts, id: \.self) { layout in
        let selected = prefs.layout == layout
        let hint = layout.hint(
          in: prefs.primaryPanes, direction: prefs.pinwheelDirection, scrollStyle: prefs.scrollStyle
        )
        Button {
          model.preferences.layout = layout
        } label: {
          VStack(spacing: 8) {
            LayoutThumbnail(
              layout: layout, count: count, prefs: prefs, spacing: model.spacing, selected: selected
            )
            .frame(height: LayoutPreview.height(layout, count: count))
            .overlay {
              if selected {
                RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor, lineWidth: 2)
                  .padding(-4)
              }
            }
            Text(layout.rawValue).lineLimit(1)
          }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(layout.rawValue)
        .accessibilityHint(hint).help(hint)
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }.padding(.horizontal, 4)
  }
}

struct DesktopLayoutSettings: View {
  @ObservedObject var model: SettingsModel
  let dismiss: () -> Void

  var body: some View {
    let saved = model.preferences.desktopLayouts
    let numbers = model.layoutDesktops.union(saved.keys).sorted()
    VStack(alignment: .leading, spacing: 14) {
      Text("Desktop Layouts").font(.headline)
      Text(
        "Default follows \(model.preferences.layout.rawValue). Choose Float to move and resize windows freely."
      )
      .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
      if numbers.isEmpty {
        Text("No ordinary desktops detected. Return to a desktop and try again.")
      } else {
        Form {
          ForEach(numbers, id: \.self) { number in
            LabeledContent {
              Picker(
                "Desktop \(number) layout",
                selection: Binding(
                  get: { model.preferences.desktopLayouts[number] },
                  set: { model.preferences.desktopLayouts[number] = $0 })
              ) {
                Text("Default").tag(TileLayout?.none)
                ForEach(TileLayout.allCases, id: \.self) { layout in
                  Text(layout.rawValue).tag(Optional(layout))
                }
              }
              .labelsHidden().pickerStyle(.menu).frame(width: 168, alignment: .trailing)
              .accessibilityLabel("Desktop \(number) layout")
              .accessibilityIdentifier("desktop.layout.\(number)")
            } label: {
              Text("Desktop \(number)")
              if !model.layoutDesktops.contains(number) { Text("Unavailable") }
            }
          }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden)
        .frame(height: min(310, CGFloat(numbers.count) * 44 + 20))
        .padding(.horizontal, -20).padding(.vertical, -13)
      }
      if let error = model.configError { Text(error).foregroundStyle(.orange) }
      HStack {
        Button("Use Default for All") { model.preferences.desktopLayouts = [:] }.disabled(
          saved.isEmpty)
        Spacer()
        Button("Done", action: dismiss).keyboardShortcut(.defaultAction)
      }
    }.frame(width: 420).padding(22)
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

// Use the tiler's real trees, with enough room for ten tiles even at maximum spacing.
enum LayoutPreview {
  static func height(_ layout: TileLayout, count: Int) -> CGFloat {
    if count <= 4 { return 64 }
    // Leave a full line for every number in Tall's single stack.
    return layout.pane() == nil ? 92 : max(76, 20 * CGFloat(count - 1))
  }

  static func frames(
    _ layout: TileLayout, count: Int, prefs: Preferences, spacing: WindowSpacing, size: CGSize,
    displayScale: CGFloat
  ) -> [ID: CGRect] {
    guard size.width > 0, size.height > 0 else { return [:] }
    let ids = (1...count).map { ID($0) }
    let screen = CGSize(width: 1600, height: 1000)
    let magnification: CGFloat = 2
    let gap = spacing.gap * magnification
    let pixel = 1 / max(1, displayScale)
    let rect = spacing.padding.inset(
      CGRect(origin: .zero, size: screen), pointsPerPixel: CGSize(width: pixel, height: pixel),
      magnification: magnification)
    if layout == .scroll {
      if prefs.scrollStyle == .fullWidth {
        return [
          1: rect.applying(.init(scaleX: size.width / screen.width, y: size.height / screen.height))
        ]
      }
      // Show the strip through a viewport, leaving part of its next column visible.
      let width = count == 1 ? rect.width : count == 2 ? (rect.width - gap) / 2 : rect.width * 0.42
      let step = width + min(gap, rect.width * 0.04)
      return Dictionary(
        uniqueKeysWithValues: ids.map { id in
          let x = rect.minX + CGFloat(id - 1) * (count == 2 ? width + gap : step)
          let frame = CGRect(x: x, y: rect.minY, width: width, height: rect.height)
          return (
            id,
            frame.applying(.init(scaleX: size.width / screen.width, y: size.height / screen.height))
          )
        })
    }
    if let pane = layout.pane(in: prefs.primaryPanes) {
      // Scale down preview gaps in dense stacks. A miniature isn't subject
      // to the minimum sizes of actual app windows.
      let extent = pane.axis.opposite.length(rect.size)
      let previewGap = min(gap, extent / CGFloat(max(1, count - 1)) * 0.18)
      let limits = Dictionary(uniqueKeysWithValues: ids.map { ($0, CGSize(width: 1, height: 1)) })
      let tree = pane.tree(ids, in: rect, gap: previewGap, limits: limits)
      return (tree?.frames(rect, limits: limits, gap: previewGap) ?? [:]).mapValues {
        $0.applying(.init(scaleX: size.width / screen.width, y: size.height / screen.height))
      }
    }
    let tree =
      layout == .pinwheel
      ? Tree.pinwheel(ids, direction: prefs.pinwheelDirection)
      : Tree.update(nil, windows: ids, focus: nil, in: rect, gap: gap)
    guard let tree else { return [:] }
    // Keep small Dwindle tiles legible at the smallest window size.
    let labelSize = CGSize(width: minimumTile.width, height: ceil(16 * screen.height / size.height))
    let limits = Dictionary(uniqueKeysWithValues: ids.map { ($0, labelSize) })
    let frames = tree.frames(
      rect, limits: tree.fits(rect, limits, gap: gap) ? limits : [:], gap: gap)
    return frames.mapValues {
      $0.applying(.init(scaleX: size.width / screen.width, y: size.height / screen.height))
    }
  }
}

struct LayoutThumbnail: View {
  let layout: TileLayout
  let count: Int
  let prefs: Preferences
  let spacing: WindowSpacing
  let selected: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.displayScale) private var displayScale
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    GeometryReader { geo in
      let frames = LayoutPreview.frames(
        layout, count: count, prefs: prefs, spacing: spacing, size: geo.size,
        displayScale: displayScale)
      ZStack(alignment: .topLeading) {
        RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.045))
        ForEach(1...count, id: \.self) { number in
          if let frame = frames[ID(number)] {
            RoundedRectangle(cornerRadius: 5)
              .fill(tileColor(number).gradient)
              .overlay(
                RoundedRectangle(cornerRadius: 5)
                  .strokeBorder(.white.opacity(selected ? 0.18 : 0.06))
              )
              .overlay(
                Text("\(number)").font(
                  .system(size: min(13, max(8, frame.height - 2)), weight: .bold, design: .rounded)
                )
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.76))
              )
              .frame(width: frame.width, height: frame.height)
              .offset(x: frame.minX, y: frame.minY)
          }
        }
      }
      .clipped()
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: count)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: prefs.pinwheelDirection)
    }
  }

  private func tileColor(_ number: Int) -> Color {
    let colors = [
      Color(red: 0.08, green: 0.34, blue: 0.82), Color(red: 0.06, green: 0.43, blue: 0.81),
      Color(red: 0.02, green: 0.49, blue: 0.65), Color(red: 0.01, green: 0.47, blue: 0.53),
    ]
    let primary = layout.pane() != nil
    let color = primary ? colors[number == 1 ? 0 : 3] : colors[(number - 1) % colors.count]
    if selected { return color }
    if scheme == .dark { return color.opacity(primary && number == 1 ? 0.40 : 0.24) }
    return color.opacity(primary && number == 1 ? 0.20 : 0.11)
  }

}
