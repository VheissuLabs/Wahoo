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
    PaneHeader("Layout") {
      HStack(spacing: 8) {
        Text("Preview").foregroundStyle(.secondary)
        Slider(
          value: Binding(get: { Double(count) }, set: { count = Int($0.rounded()) }),
          in: 1...10, step: 1
        )
        .frame(width: 138)
        .accessibilityLabel("Preview windows")
        .accessibilityValue(count == 1 ? "1 window" : "\(count) windows")
        .help("Preview 1 to 10 windows without changing your desktop")
        Text("\(count)").monospacedDigit().frame(width: 18, alignment: .trailing)
          .accessibilityHidden(true)
      }.fixedSize()
      Button(
        prefs.desktopLayouts.isEmpty ? "Desktops…" : "Desktops (\(prefs.desktopLayouts.count))…"
      ) {
        model.checkDesktopKeys()
        showDesktops = true
      }.accessibilityLabel("Desktop layouts")
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 11) {
        choices(primary: false)
        if prefs.layout == .pinwheel {
          HStack {
            Text("Pinwheel direction").font(.callout.weight(.medium))
            Spacer()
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
          SectionLabel("Primary layouts")
          Spacer()
          Button("Adjust panes…") { showPanes = true }.buttonStyle(.link)
            .help("Set the size and position of the first window in each primary layout")
        }.padding(.top, 3)
        choices(primary: true)
        SpacingSettings(model: model)
        VStack(alignment: .leading, spacing: 7) {
          SectionLabel("Mouse")
          PreferenceBox {
            PreferenceRow("Drag a tiled window", optionHint) {
              Picker("Drag a tiled window", selection: $model.preferences.drag) {
                ForEach(DragBehavior.allCases, id: \.self) { mode in
                  Text(mode.rawValue).tag(mode)
                }
              }.labelsHidden().frame(width: 133)
            }
            Divider()
            PreferenceRow("Drag an inside edge to resize adjacent tiles") {
              Toggle("Resize tiles", isOn: $model.preferences.dragToResize)
                .labelsHidden().toggleStyle(.switch)
            }
          }
        }
        OutlineSettings(model: model)
      }.padding(.horizontal, 28).padding(.bottom, 18)
    }.sheet(isPresented: $showDesktops) {
      DesktopLayoutSettings(model: model) { showDesktops = false }
    }.sheet(isPresented: $showPanes) {
      PrimaryPaneSettings(model: model) { showPanes = false }
    }
  }

  private func choices(primary: Bool) -> some View {
    HStack(spacing: 12) {
      ForEach(TileLayout.allCases.filter { ($0.pane() != nil) == primary }, id: \.self) { layout in
        LayoutChoice(layout: layout, count: count, prefs: prefs) {
          model.preferences.layout = layout
        }
      }
    }
  }
}

struct DesktopLayoutSettings: View {
  @ObservedObject var model: SettingsModel
  let dismiss: () -> Void

  var body: some View {
    let saved = model.preferences.desktopLayouts
    let numbers = model.layoutDesktops.union(saved.keys).sorted()
    VStack(alignment: .leading, spacing: 14) {
      Text("Desktop layouts").font(.title3.weight(.semibold))
      Text(
        "Choose a layout by desktop number. Default follows your main layout, currently \(model.preferences.layout.rawValue)."
      )
      .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
      if numbers.isEmpty {
        Text("No ordinary desktops detected. Return to a desktop and try again.")
      } else {
        ScrollView {
          PreferenceBox {
            ForEach(numbers, id: \.self) { number in
              if number != numbers.first { Divider() }
              PreferenceRow(
                "Desktop \(number)", model.layoutDesktops.contains(number) ? nil : "Unavailable"
              ) {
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
                }.labelsHidden().pickerStyle(.segmented).frame(width: 394)
              }
            }
          }
        }.frame(height: min(285, CGFloat(numbers.count) * 52 + 4))
      }
      if let error = model.configError { Text(error).foregroundStyle(.orange) }
      HStack {
        Button("Use Default for All") { model.preferences.desktopLayouts = [:] }.disabled(
          saved.isEmpty)
        Spacer()
        Button("Done", action: dismiss).keyboardShortcut(.defaultAction)
      }
    }.frame(width: 564).padding(22)
  }
}

private struct OutlineSettings: View {
  @ObservedObject var model: SettingsModel
  private var prefs: Preferences { model.preferences }

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      SectionLabel("Outlines")
      PreferenceBox {
        HStack(spacing: 16) {
          Toggle("Focused window", isOn: $model.preferences.showFocusOutline)
            .accessibilityLabel("Show focused window outline")
            .help("Follow the focused window, tiled or floating")
          Divider().frame(height: 22)
          Toggle("Drop target", isOn: $model.preferences.showDropOutline)
            .accessibilityLabel("Show drop target outline")
            .help("Preview swaps, stacking and edge drops")
          Spacer(minLength: 0)
          if prefs.outlineRGB != nil {
            Button("Reset Color") { model.preferences.resetOutlineColor() }
              .buttonStyle(.link).controlSize(.small)
              .help("Use the macOS accent color")
          }
          ColorPicker(
            "Outline color",
            selection: Binding(
              get: { Color(nsColor: model.preferences.outlineColor) },
              set: { model.preferences.outlineColor = NSColor($0) }
            ), supportsOpacity: false
          )
          .labelsHidden().fixedSize().help("Choose the color for both outlines")
          .accessibilityLabel("Outline color")
        }
        .toggleStyle(.switch).frame(minHeight: 46)
        Divider()
        HStack(spacing: 10) {
          Toggle("Hide when alone", isOn: $model.preferences.hideFocusWhenAlone)
            .toggleStyle(.switch)
            .disabled(!prefs.showFocusOutline)
            .accessibilityLabel("Hide focus outline for a single window")
            .help(
              "Hide the focus outline when only one window is visible on this desktop. Floating windows count too."
            )
          Spacer(minLength: 6)
          Text("Opacity")
          Slider(
            value: Binding(
              get: { Double(prefs.outlineOpacity) },
              set: { model.preferences.outlineOpacity = Int($0.rounded()) }
            ),
            in: 0...100
          )
          .frame(width: 138)
          .accessibilityLabel("Outline opacity")
          .accessibilityValue("\(prefs.outlineOpacity) percent")
          .help("Adjust both the focused window and drop target outlines")
          Text("\(prefs.outlineOpacity)%").monospacedDigit().frame(width: 40, alignment: .trailing)
        }
        .frame(minHeight: 46)
      }
    }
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
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        SectionLabel("Spacing")
        Spacer()
        Button("Reset") {
          lastEdges = nil
          var next = prefs
          next.gap = Int(defaultGap)
          next.padding = Int(defaultGap)
          next.edgePadding = nil
          model.preferences = next
        }
        .buttonStyle(.link).controlSize(.small)
        .disabled(
          prefs.gap == Int(defaultGap) && prefs.padding == Int(defaultGap)
            && prefs.edgePadding == nil
        )
        .help("Restore the window gap and all four screen edges to 8 points")
        .accessibilityIdentifier("spacing.reset")
      }
      PreferenceBox {
        PreferenceRow("Between windows") {
          SpacingControls(name: "Between windows", points: $model.preferences.gap)
        }
        Divider()
        HStack(spacing: 12) {
          Text("Screen edges")
          Picker("Screen edges", selection: individual) {
            Text("All").tag(false)
            Text("Per edge").tag(true)
          }.labelsHidden().pickerStyle(.segmented).frame(width: 132)
            .help("All uses your shared spacing. Per edge gives each side its own value.")
          Spacer(minLength: 4)
          if let edges = Binding($model.preferences.edgePadding) {
            Picker("Padding units", selection: edges.unit) {
              Text("Points").tag(EdgePadding.Unit.points)
              Text("Pixels").tag(EdgePadding.Unit.pixels)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 140)
              .help("Keep the same numbers. Pixels use each display’s backing scale.")
          } else {
            SpacingControls(name: "Screen edges", points: $model.preferences.padding)
          }
        }.frame(minHeight: 42)
        if let edges = Binding($model.preferences.edgePadding) {
          HStack(spacing: 6) {
            edge("Top", value: edges.top)
            Spacer(minLength: 2)
            edge("Right", value: edges.right)
            Spacer(minLength: 2)
            edge("Bottom", value: edges.bottom)
            Spacer(minLength: 2)
            edge("Left", value: edges.left)
          }.padding(.bottom, 10)
        }
      }
    }.onChange(of: model.preferences.padding) { lastEdges = nil }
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
      .frame(width: 156).accessibilityLabel(name).accessibilityValue("\(points) points")
      Text("\(points) pt").monospacedDigit().frame(width: 38, alignment: .trailing)
      Stepper(name, value: $points, in: Preferences.spacing).labelsHidden().controlSize(.small)
    }
  }
}

// Use the tiler's real trees, with enough room for ten tiles even at maximum spacing.
enum LayoutPreview {
  static func height(_ layout: TileLayout, count: Int) -> CGFloat {
    // Leave a full line for every number in Tall's single stack.
    layout.pane() == nil ? 92 : max(76, 20 * CGFloat(count - 1))
  }

  static func frames(
    _ layout: TileLayout, count: Int, prefs: Preferences, size: CGSize, displayScale: CGFloat
  ) -> [ID: CGRect] {
    guard size.width > 0, size.height > 0 else { return [:] }
    let ids = (1...count).map { ID($0) }
    let screen = CGSize(width: 1600, height: 1000)
    let magnification: CGFloat = 2
    let gap = CGFloat(prefs.gap) * magnification
    let pixel = 1 / max(1, displayScale)
    let rect = prefs.screenPadding.inset(
      CGRect(origin: .zero, size: screen), pointsPerPixel: CGSize(width: pixel, height: pixel),
      magnification: magnification)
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

private struct LayoutChoice: View {
  let layout: TileLayout
  let count: Int
  let prefs: Preferences
  let select: () -> Void
  @State private var hovering = false
  private var selected: Bool { layout == prefs.layout }
  private var description: String {
    if let pane = layout.pane(in: prefs.primaryPanes) {
      if count == 1 { return "Use the whole desktop." }
      if layout == .centered && count == 2 { return "Left · \(pane.percent)% width" }
      let dimension = layout == .wide ? "height" : "width"
      return "\(pane.position.rawValue.capitalized) · \(pane.percent)% \(dimension)"
    }
    if layout == .dwindle { return "Split the focused tile." }
    if count == 1 { return "Use the whole desktop." }
    if count == 2 {
      return prefs.pinwheelDirection == .clockwise
        ? "Start on the left." : "Start on the right."
    }
    if count == 3 {
      return prefs.pinwheelDirection == .clockwise
        ? "Stack on the right." : "Stack on the left."
    }
    if count > 4 { return "Repeat inside each corner." }
    return prefs.pinwheelDirection == .clockwise
      ? "Start at top left and go right." : "Start at top right and go left."
  }

  var body: some View {
    Button(action: select) {
      VStack(alignment: .leading, spacing: 9) {
        LayoutThumbnail(layout: layout, count: count, prefs: prefs, selected: selected)
          .frame(height: LayoutPreview.height(layout, count: count))
        VStack(alignment: .leading, spacing: 3) {
          HStack {
            Text(layout.rawValue).font(.system(size: 14, weight: .semibold))
            Spacer()
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
              .font(.system(size: 15, weight: .medium))
              .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.55))
          }
          Text(description).font(.callout).foregroundStyle(.secondary)
        }.padding(.horizontal, 3)
      }
      .padding(11).background(
        Color(nsColor: .controlBackgroundColor).opacity(0.72),
        in: RoundedRectangle(cornerRadius: 14)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 14)
          .strokeBorder(
            selected ? Color.accentColor : Color.primary.opacity(hovering ? 0.28 : 0.12),
            lineWidth: selected ? 2 : 1)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityLabel(layout.rawValue)
    .help(layout.hint(in: prefs.primaryPanes, direction: prefs.pinwheelDirection))
    .accessibilityValue(description)
    .accessibilityHint(layout.hint(in: prefs.primaryPanes, direction: prefs.pinwheelDirection))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

}

struct LayoutThumbnail: View {
  let layout: TileLayout
  let count: Int
  let prefs: Preferences
  let selected: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.displayScale) private var displayScale

  var body: some View {
    GeometryReader { geo in
      let frames = LayoutPreview.frames(
        layout, count: count, prefs: prefs, size: geo.size, displayScale: displayScale)
      ZStack(alignment: .topLeading) {
        RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.06))
        ForEach(1...count, id: \.self) { number in
          if let frame = frames[ID(number)] {
            RoundedRectangle(cornerRadius: 4)
              .fill(tileColor(number))
              .overlay(
                Text("\(number)").font(
                  .system(size: min(13, max(8, frame.height - 2)), weight: .bold, design: .rounded)
                )
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(selected ? Color.white : Color.secondary)
              )
              .frame(width: frame.width, height: frame.height)
              .offset(x: frame.minX, y: frame.minY)
          }
        }
      }
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: count)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: prefs.pinwheelDirection)
    }
  }

  private func tileColor(_ number: Int) -> Color {
    let colors = [
      Color(red: 0.09, green: 0.37, blue: 0.83), Color(red: 0.11, green: 0.48, blue: 0.84),
      Color(red: 0.03, green: 0.55, blue: 0.70), Color(red: 0.04, green: 0.50, blue: 0.60),
    ]
    if !selected {
      return Color.secondary.opacity(number == 1 && layout.pane() != nil ? 0.30 : 0.19)
    }
    if layout.pane() != nil { return number == 1 ? colors[0] : colors[3] }
    return colors[(number - 1) % colors.count]
  }

}
