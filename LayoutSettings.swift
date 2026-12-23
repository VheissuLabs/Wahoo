import SwiftUI

struct LayoutSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var count = 4
  @State private var showDesktops = false
  private var prefs: Preferences { model.preferences }
  private var optionHint: String {
    let action = prefs.drag == .float ? "Hold ⌥ to swap." : "Hold ⌥ to float."
    return action + " ⌥-drag to the left or right edge to tile again."
  }

  var body: some View {
    PaneHeader("Layout") {
      Text("Preview").foregroundStyle(.secondary)
      Picker("Preview windows", selection: $count) {
        ForEach(1...6, id: \.self) { number in
          Text("\(number)").tag(number)
        }
      }.labelsHidden().pickerStyle(.segmented).frame(width: 168)
        .help("Number of windows in the previews")
      Button(
        prefs.desktopLayouts.isEmpty ? "Desktops…" : "Desktops (\(prefs.desktopLayouts.count))…"
      ) {
        model.checkDesktopKeys()
        showDesktops = true
      }.accessibilityLabel("Desktop layouts")
    }
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack(spacing: 14) {
          ForEach(TileLayout.allCases, id: \.self) { layout in
            LayoutChoice(layout: layout, count: count, prefs: prefs) {
              model.preferences.layout = layout
            }
          }
        }
        VStack(alignment: .leading, spacing: 9) {
          HStack {
            SectionLabel("Spacing")
            Spacer()
            Button("Reset") {
              var next = prefs
              next.gap = Int(defaultGap)
              next.padding = Int(defaultGap)
              model.preferences = next
            }
            .buttonStyle(.link).controlSize(.small)
            .disabled(prefs.gap == Int(defaultGap) && prefs.padding == Int(defaultGap))
            .help("Restore both values to 8 points")
          }
          PreferenceBox {
            SpacingRow(name: "Between windows", points: $model.preferences.gap)
            Divider()
            SpacingRow(name: "Screen edges", points: $model.preferences.padding)
          }
        }
        VStack(alignment: .leading, spacing: 9) {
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
                }.labelsHidden().pickerStyle(.segmented).frame(width: 240)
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
    }.frame(width: 426).padding(22)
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

private struct SpacingRow: View {
  let name: String
  @Binding var points: Int
  var body: some View {
    PreferenceRow(name) {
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
}

private struct LayoutChoice: View {
  let layout: TileLayout
  let count: Int
  let prefs: Preferences
  let select: () -> Void
  @State private var hovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var selected: Bool { layout == prefs.layout }
  private var description: String {
    if layout == .dwindle { return "Split the focused tile." }
    if count == 3 { return "Drop high or low on the tall tile to stack." }
    return "Fill the corners clockwise."
  }

  var body: some View {
    Button(action: select) {
      VStack(alignment: .leading, spacing: 9) {
        GeometryReader { geo in
          let frames = preview(geo.size)
          ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.06))
            ForEach(1...count, id: \.self) { number in
              if let frame = frames[ID(number)] {
                RoundedRectangle(cornerRadius: 4)
                  .fill(tileColor(number))
                  .overlay(
                    Text("\(number)").font(.system(size: 13, weight: .bold, design: .rounded))
                      .foregroundStyle(selected ? Color.white : Color.secondary)
                  )
                  .frame(width: frame.width, height: frame.height)
                  .offset(x: frame.minX, y: frame.minY)
              }
            }
          }
          .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: count)
        }
        .frame(height: 92)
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
    .accessibilityHint(description)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func tileColor(_ number: Int) -> Color {
    let colors = [
      Color(red: 0.09, green: 0.37, blue: 0.83), Color(red: 0.11, green: 0.48, blue: 0.84),
      Color(red: 0.03, green: 0.55, blue: 0.70), Color(red: 0.04, green: 0.50, blue: 0.60),
    ]
    return selected ? colors[(number - 1) % colors.count] : Color.secondary.opacity(0.19)
  }

  // Draw the same trees as the tiler. Magnify the spacing for legibility.
  private func preview(_ size: CGSize) -> [ID: CGRect] {
    guard size.width > 0, size.height > 0 else { return [:] }
    let ids = (1...count).map { ID($0) }
    let screen = CGSize(width: 1600, height: 1000)
    let pad = CGFloat(prefs.padding) * 2.4
    let gap = CGFloat(prefs.gap) * 2.4
    let rect = CGRect(
      x: pad, y: pad, width: screen.width - 2 * pad, height: screen.height - 2 * pad)
    let tree =
      layout == .fib
      ? Tree.fib(ids) : Tree.update(nil, windows: ids, focus: nil, in: rect, gap: gap)
    return (tree?.frames(rect, gap: gap) ?? [:]).mapValues {
      $0.applying(.init(scaleX: size.width / screen.width, y: size.height / screen.height))
    }
  }
}
