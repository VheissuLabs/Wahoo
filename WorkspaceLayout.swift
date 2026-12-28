import CoreGraphics
import Foundation

// These references are only valid for the current inspection. Nothing in
// this type, including window and process numbers, is written to disk.
struct WorkspaceRestore {
  struct Tiles {
    let tree: Tree?
    var widths: [Strip.Width]? = nil
    var offset: CGFloat = 0
    let order: [ID]
    let stackOnLeft: Bool?
  }
  var boards = [BoardKey: Tiles]()
  var floats = [WindowRef: CGRect]()
}

struct WorkspaceDesktop: Codable, Hashable {
  let display: String
  let space: UUID
}

// Use the same display set across changes in resolution, menu bar location
// and screen order. Separate Spaces and a shared Space have different homes.
struct WorkspaceSetup: Codable, Hashable {
  let displays: [String]
  let shared: Bool

  init?(_ scene: TileSnapshot) {
    displays = scene.displays.keys.sorted()
    guard !displays.isEmpty, displays.count <= 16,
      displays.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 128 }),
      !scene.areas.isEmpty, Set(displays) == Set(scene.areas.keys.map(\.display))
    else { return nil }
    shared = Set(scene.areas.keys.map(\.space)).count < scene.areas.count
  }
}

// Store normalized coordinates, never the display's global origin. A
// floating window stays on screen even if the Dock has changed sides.
struct WorkspaceFrame: Codable, Equatable {
  let x, y, width, height: CGFloat

  init?(_ rect: CGRect, in area: CGRect) {
    guard !area.isEmpty, !rect.isEmpty, area.intersects(rect) else { return nil }
    let frame = rect.clamped(to: area)
    x = (frame.minX - area.minX) / area.width
    y = (frame.minY - area.minY) / area.height
    width = frame.width / area.width
    height = frame.height / area.height
    if !valid { return nil }
  }

  var valid: Bool {
    x >= 0 && y >= 0 && width > 0 && height > 0
      && x + width <= 1.000001 && y + height <= 1.000001
  }

  func frame(in area: CGRect) -> CGRect {
    CGRect(
      x: area.minX + (area.width * x).rounded(), y: area.minY + (area.height * y).rounded(),
      width: max(100, (area.width * width).rounded()),
      height: max(60, (area.height * height).rounded())
    ).clamped(to: area)
  }
}

// The flat, bounded postorder encoding has no recursive decoder. Leaves
// index an array of unique bundle IDs in the board's actual arrival order.
struct WorkspaceLayout: Codable, Equatable {
  private enum Node: Codable, Equatable {
    case slot(Int)
    case columns(CGFloat)
    case rows(CGFloat)
  }
  static let maxTiles = 32
  let desktop: WorkspaceDesktop
  let layout: TileLayout
  let pane: PrimaryPane?
  let direction: PinwheelDirection?
  let stackOnLeft: Bool?
  let apps: [String]
  private var widths: [Strip.Width]?
  private var offset: CGFloat?
  private var nodes = [Node]()

  init?(
    board: Board, desktop: WorkspaceDesktop, direction: PinwheelDirection, names: [ID: String]
  ) {
    guard let layout = board.selectedLayout,
      (2...Self.maxTiles).contains(names.count)
    else { return nil }
    let order = board.tileOrder
    guard order.count == names.count, Set(order) == Set(names.keys)
    else { return nil }
    self.desktop = desktop
    self.layout = layout
    self.pane = board.selectedPane
    self.direction = layout == .pinwheel ? direction : nil
    self.stackOnLeft = layout == .pinwheel ? board.stackOnLeft : nil
    self.apps = order.compactMap { names[$0] }
    if layout == .scroll {
      offset = board.strip.offset
      widths = board.strip.columns.map(\.width)
      guard valid else { return nil }
      return
    }
    guard let tree = board.tree, Set(tree.ids) == Set(order), tree.ids.count == order.count else {
      return nil
    }
    func visit(_ tree: Tree) {
      switch tree {
      case .tile(let id):
        if let index = order.firstIndex(of: id) { nodes.append(.slot(index)) }
      case .split(let axis, let ratio, let first, let second):
        visit(first)
        visit(second)
        nodes.append(axis == .x ? .columns(ratio) : .rows(ratio))
      }
    }
    visit(tree)
    guard valid else { return nil }
  }

  func matches(_ other: Self) -> Bool {
    desktop == other.desktop && layout == other.layout && direction == other.direction
      && pane == other.pane && Set(apps) == Set(other.apps)
  }

  var valid: Bool {
    guard (2...Self.maxTiles).contains(apps.count), Set(apps).count == apps.count,
      apps.allSatisfy(validWorkspaceApp),
      (layout == .pinwheel) == (direction != nil),
      stackOnLeft == nil || layout == .pinwheel,
      (pane != nil) == (layout.pane() != nil)
    else { return false }
    if let pane,
      !layout.positions.contains(pane.position) || !PrimaryPane.range.contains(pane.percent)
    {
      return false
    }
    if layout == .scroll {
      return nodes.isEmpty && widths?.count == apps.count && offset?.isFinite == true
        && (offset ?? -1) >= 0
    }
    return widths == nil && offset == nil && tree(for: apps.indices.map { ID($0) }) != nil
  }

  private func tree(for order: [ID]) -> Tree? {
    guard (2...Self.maxTiles).contains(order.count), nodes.count == order.count * 2 - 1 else {
      return nil
    }
    var seen = Set<ID>()
    var stack = [Tree]()
    for node in nodes {
      switch node {
      case .slot(let index):
        guard order.indices.contains(index), seen.insert(order[index]).inserted else { return nil }
        stack.append(.tile(order[index]))
      case .columns(let ratio), .rows(let ratio):
        guard ratio > 0, ratio < 1, let second = stack.popLast(), let first = stack.popLast()
        else { return nil }
        let axis: Axis = if case .columns = node { .x } else { .y }
        stack.append(.split(axis, ratio, first, second))
      }
    }
    guard stack.count == 1, seen.count == order.count else { return nil }
    return stack.first
  }

  func resolve(
    _ ids: [String: ID], layout: TileLayout, engine: TileEngine
  ) -> WorkspaceRestore.Tiles? {
    guard self.layout == layout, pane == layout.pane(in: engine.primaryPanes),
      direction == nil || direction == engine.pinwheelDirection,
      ids.count == apps.count
    else { return nil }
    let order = apps.compactMap { ids[$0] }
    guard order.count == apps.count else { return nil }
    if layout == .scroll, valid {
      return .init(tree: nil, widths: widths, offset: offset ?? 0, order: order, stackOnLeft: nil)
    }
    guard let tree = tree(for: order) else { return nil }
    return .init(tree: tree, order: order, stackOnLeft: stackOnLeft)
  }
}

func validWorkspaceApp(_ bundle: String) -> Bool {
  !bundle.isEmpty && bundle.utf8.count <= 255
    && bundle.utf8.allSatisfy { byte in
      (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
        || byte == 45 || byte == 46 || byte == 95
    }
}
