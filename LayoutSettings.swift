import SwiftUI

struct LayoutSettings: View {
  @ObservedObject var model: SettingsModel
  @State private var count = 4
  @State private var showPanes = false
  private var prefs: Preferences { model.preferences }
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
        Button("Adjust panes…") { showPanes = true }
          .help("Set the size and position of the first window in Tall, Wide and Centered")
          .settingsTarget(.primary)
      }
      DesktopLayoutSettings(model: model)
    }.formStyle(.grouped)
      .sheet(isPresented: $showPanes) {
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

  var body: some View {
    let saved = model.preferences.desktopLayouts
    let numbers = model.layoutDesktops.union(saved.keys).sorted()
    Section {
      if numbers.isEmpty {
        Text("No ordinary desktops detected.").foregroundStyle(.secondary)
      }
      ForEach(numbers, id: \.self) { number in
        LabeledContent {
          Picker(
            "Desktop \(number) layout",
            selection: Binding(
              get: { model.preferences.desktopLayouts[number] },
              set: { model.preferences.desktopLayouts[number] = $0 })
          ) {
            Text("Default (\(model.preferences.layout.rawValue))").tag(TileLayout?.none)
            ForEach(TileLayout.allCases, id: \.self) { layout in
              Text(layout.rawValue).tag(Optional(layout))
            }
          }
          .labelsHidden().pickerStyle(.menu)
          .accessibilityLabel("Desktop \(number) layout")
          .accessibilityIdentifier("desktop.layout.\(number)")
        } label: {
          Text("Desktop \(number)")
          if !model.layoutDesktops.contains(number) { Text("Unavailable") }
        }
      }
    } header: {
      HStack {
        Text("Desktop Layouts").settingsTarget(.desktops)
        Spacer()
        Button("Use Default for All") { model.preferences.desktopLayouts = [:] }
          .controlSize(.small).disabled(saved.isEmpty)
          .accessibilityIdentifier("desktops.reset")
      }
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
