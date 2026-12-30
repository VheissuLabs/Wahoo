import CoreGraphics
import Foundation

typealias ID = UInt32
let defaultGap: CGFloat = 8
let minimumTile = CGSize(width: 160, height: 96)

// WindowServer and the tiler use a top-left origin in points. Resolve pixel
// amounts once per screen, after converting AppKit's visible frame.
struct EdgePadding: Codable, Equatable {
  enum Unit: String, Codable {
    case points = "pt"
    case pixels = "px"
  }

  static let range = 0...80
  var top: Int
  var right: Int
  var bottom: Int
  var left: Int
  var unit: Unit

  static func uniform(_ points: Int) -> Self {
    Self(top: points, right: points, bottom: points, left: points, unit: .points)
  }

  var summary: String {
    "↑\(top)  →\(right)  ↓\(bottom)  ←\(left) \(unit.rawValue)"
  }

  func inset(_ rect: CGRect, pointsPerPixel: CGSize, magnification: CGFloat = 1) -> CGRect {
    let dx = magnification * (unit == .pixels ? pointsPerPixel.width : 1)
    let dy = magnification * (unit == .pixels ? pointsPerPixel.height : 1)
    return CGRect(
      x: rect.minX + CGFloat(left) * dx, y: rect.minY + CGFloat(top) * dy,
      width: max(0, rect.width - CGFloat(left + right) * dx),
      height: max(0, rect.height - CGFloat(top + bottom) * dy))
  }
}

enum Axis: Equatable {
  case x, y
  init(_ area: CGRect) { self = area.width >= area.height ? .x : .y }
  var opposite: Axis { self == .x ? .y : .x }
  var edge: CGRectEdge { self == .x ? .minXEdge : .minYEdge }
  func length(_ size: CGSize) -> CGFloat { self == .x ? size.width : size.height }
  func low(_ r: CGRect) -> CGFloat { self == .x ? r.minX : r.minY }
  func high(_ r: CGRect) -> CGFloat { self == .x ? r.maxX : r.maxY }
}

// A split belongs to a particular branch. Removing a leaf collapses just its
// immediate parent, leaving every other split and user-adjusted ratio intact.
indirect enum Tree: Equatable {
  case tile(ID)
  case split(Axis, CGFloat, Tree, Tree)

  var ids: [ID] {
    switch self {
    case .tile(let id): return [id]
    case .split(_, _, let a, let b): return a.ids + b.ids
    }
  }

  func prune(_ keep: Set<ID>) -> Tree? {
    switch self {
    case .tile(let id): return keep.contains(id) ? self : nil
    case .split(let axis, let ratio, let a, let b):
      let left = a.prune(keep)
      let right = b.prune(keep)
      if let left, let right { return .split(axis, ratio, left, right) }
      return left ?? right
    }
  }

  func map(_ transform: (ID) -> Tree) -> Tree {
    switch self {
    case .tile(let id): return transform(id)
    case .split(let axis, let ratio, let a, let b):
      return .split(axis, ratio, a.map(transform), b.map(transform))
    }
  }

  func swapped(_ a: ID, _ b: ID) -> Tree {
    map { .tile($0 == a ? b : ($0 == b ? a : $0)) }
  }

  func minimum(_ limits: [ID: CGSize], gap: CGFloat = defaultGap) -> CGSize {
    switch self {
    case .tile(let id): return limits[id] ?? minimumTile
    case .split(let axis, _, let a, let b):
      let left = a.minimum(limits, gap: gap)
      let right = b.minimum(limits, gap: gap)
      if axis == .x {
        return CGSize(width: left.width + gap + right.width, height: max(left.height, right.height))
      }
      return CGSize(width: max(left.width, right.width), height: left.height + gap + right.height)
    }
  }

  func fits(_ area: CGRect, _ limits: [ID: CGSize], gap: CGFloat = defaultGap) -> Bool {
    let size = minimum(limits, gap: gap)
    return area.width >= size.width && area.height >= size.height
  }

  private func partition(_ area: CGRect, _ limits: [ID: CGSize], gap: CGFloat) -> (CGRect, CGRect)?
  {
    guard case .split(let axis, let ratio, let a, let b) = self else { return nil }
    let available = axis.length(area.size) - gap
    let low = axis.length(a.minimum(limits, gap: gap))
    let high = available - axis.length(b.minimum(limits, gap: gap))
    guard low <= high else { return nil }
    let position = min(high, max(low, floor(available * ratio)))
    let (first, rest) = area.divided(atDistance: position, from: axis.edge)
    return (first, rest.divided(atDistance: gap, from: axis.edge).remainder)
  }

  func frames(_ area: CGRect, limits: [ID: CGSize] = [:], gap: CGFloat = defaultGap) -> [ID: CGRect]
  {
    guard fits(area, limits, gap: gap) else { return [:] }
    switch self {
    case .tile(let id): return [id: area]
    case .split(_, _, let a, let b):
      guard let (left, right) = partition(area, limits, gap: gap) else { return [:] }
      return a.frames(left, limits: limits, gap: gap).merging(
        b.frames(right, limits: limits, gap: gap)
      ) { first, _ in
        first
      }
    }
  }

  // Split the focused tile on its long edge. If the app won't fit, use
  // the other axis or the largest remaining tile instead of overlapping.
  func inserting(
    _ id: ID, near focus: ID?, in area: CGRect, limits: [ID: CGSize], gap: CGFloat = defaultGap
  ) -> Tree? {
    let current = frames(area, limits: limits, gap: gap)
    let candidates = ids.sorted { a, b in
      if a == b { return false }
      if focus == a || focus == b { return focus == a }
      let x = current[a] ?? .zero
      let y = current[b] ?? .zero
      return x.width * x.height > y.width * y.height
    }
    for target in candidates {
      guard let rect = current[target] else { continue }
      let axis = Axis(rect)
      for direction in [axis, axis.opposite] {
        let proposal = map { leaf in
          leaf == target ? .split(direction, 0.5, .tile(leaf), .tile(id)) : .tile(leaf)
        }
        if proposal.fits(area, limits, gap: gap) { return proposal }
      }
    }
    return nil
  }

  // Rebuild only if the previous topology no longer fits a different screen
  // or an application has imposed a new minimum size.
  static func update(
    _ old: Tree?, windows: [ID], focus: ID?, in area: CGRect,
    limits: [ID: CGSize] = [:], gap: CGFloat = defaultGap
  ) -> Tree? {
    var root = old?.prune(Set(windows))
    if root?.fits(area, limits, gap: gap) == false { root = nil }
    var seen = Set(root?.ids ?? [])
    var target = focus.flatMap { seen.contains($0) ? $0 : nil } ?? root?.ids.last
    for id in windows where seen.insert(id).inserted {
      if let current = root {
        guard let next = current.inserting(id, near: target, in: area, limits: limits, gap: gap)
        else {
          continue
        }
        root = next
      } else if Tree.tile(id).fits(area, limits, gap: gap) {
        root = .tile(id)
      } else {
        continue
      }
      target = id
    }
    return root
  }

  // Convert a dragged inside edge to a ratio at the corresponding divider.
  // Edges on the outside of the desktop remain fixed at the configured gap.
  func resized(
    _ id: ID, from previous: CGRect, to actual: CGRect, in area: CGRect,
    limits: [ID: CGSize], gap: CGFloat = defaultGap
  ) -> Tree {
    guard case .split(let axis, let ratio, let first, let second) = self,
      let (a, b) = partition(area, limits, gap: gap)
    else { return self }
    let inFirst = first.ids.contains(id)
    let edge = inFirst ? axis.high : axis.low
    let boundary = edge(inFirst ? a : b)
    var updated = ratio
    if abs(edge(previous) - boundary) < 2 && abs(edge(actual) - boundary) > 2 {
      let available = axis.length(area.size) - gap
      let newLength = edge(actual) - axis.low(area) - (inFirst ? 0 : gap)
      let clamped = max(
        axis.length(first.minimum(limits, gap: gap)),
        min(available - axis.length(second.minimum(limits, gap: gap)), newLength))
      updated = (clamped.rounded() + 0.001) / available
    }
    if inFirst {
      return .split(
        axis, updated,
        first.resized(id, from: previous, to: actual, in: a, limits: limits, gap: gap), second)
    }
    return .split(
      axis, updated, first,
      second.resized(id, from: previous, to: actual, in: b, limits: limits, gap: gap))
  }
}

enum Direction: Int, CaseIterable {
  case left, down, up, right
  // Prefer a window directly across the shared edge to a diagonal one.
  func neighbour(of source: CGRect, in candidates: [ID: CGRect]) -> ID? {
    let vertical = self == .up || self == .down
    let axis: Axis = vertical ? .y : .x
    let cross = axis.opposite
    let positive = self == .right || self == .down
    var selected: ID?
    var best = CGFloat.infinity
    for (id, rect) in candidates.sorted(by: { $0.key < $1.key }) {
      let x = rect.midX - source.midX
      let y = rect.midY - source.midY
      let along = (vertical ? y : x) * (positive ? 1 : -1)
      guard along > 1 else { continue }
      let perpendicular = abs(vertical ? x : y)
      let overlap =
        min(cross.high(rect), cross.high(source)) - max(cross.low(rect), cross.low(source))
      let edgeGap =
        positive ? axis.low(rect) - axis.high(source) : axis.low(source) - axis.high(rect)
      let cost =
        (overlap > 0 ? 0 : 1_000_000) + max(0, edgeGap) + perpendicular * 0.5 + along * 0.01
      if cost < best {
        selected = id
        best = cost
      }
    }
    return selected
  }
}

enum TileResize: String, CaseIterable {
  case wider, narrower, taller, shorter
  var axis: Axis { self == .wider || self == .narrower ? .x : .y }
  var growing: Bool { self == .wider || self == .taller }
}

extension Tree {
  // Prefer the nearest shared divider on the requested axis. An outer
  // divider is a fallback when the inner split has reached a minimum.
  func adjusting(
    _ id: ID, by change: TileResize, step: CGFloat, in area: CGRect,
    limits: [ID: CGSize], gap: CGFloat
  ) -> Tree? {
    guard case .split(let axis, let ratio, let a, let b) = self,
      let (left, right) = partition(area, limits, gap: gap)
    else { return nil }
    let first = a.ids.contains(id)
    guard first || b.ids.contains(id) else { return nil }
    if let child = (first ? a : b).adjusting(
      id, by: change, step: step,
      in: first ? left : right, limits: limits, gap: gap)
    {
      return .split(axis, ratio, first ? child : a, first ? b : child)
    }
    guard axis == change.axis else { return nil }
    let available = axis.length(area.size) - gap
    let low = axis.length(a.minimum(limits, gap: gap))
    let high = available - axis.length(b.minimum(limits, gap: gap))
    let current = axis.length(left.size)
    let value = min(high, max(low, current + (first == change.growing ? step : -step)))
    guard abs(current - value) >= 1 else { return nil }
    return .split(axis, (value + 0.001) / available, a, b)
  }
}

// Reconstruct only unambiguous, non-overlapping BSP cuts from a live layout.
// Keep the positions of existing tiles across restarts.
extension Tree {
  static func recover(_ frames: [ID: CGRect], gap: CGFloat = defaultGap) -> Tree? {
    guard let first = frames.first else { return nil }
    if frames.count == 1 { return .tile(first.key) }
    let area = frames.values.reduce(CGRect.null) { $0.union($1) }
    let preferred = Axis(area)
    for axis in [preferred, preferred.opposite] {
      let edges = Set(frames.values.map { axis.high($0) }).sorted {
        abs($0 - axis.low(area) - axis.length(area.size) / 2)
          < abs($1 - axis.low(area) - axis.length(area.size) / 2)
      }
      for edge in edges {
        let left = frames.filter { axis.high($0.value) <= edge }
        let right = frames.filter { axis.low($0.value) >= edge }
        guard !right.isEmpty, left.count + right.count == frames.count else { continue }
        let a = left.values.reduce(CGRect.null) { $0.union($1) }
        let b = right.values.reduce(CGRect.null) { $0.union($1) }
        guard abs(axis.low(b) - edge - gap) <= 1,
          abs(axis.opposite.low(a) - axis.opposite.low(b)) <= 1,
          abs(axis.opposite.high(a) - axis.opposite.high(b)) <= 1,
          let l = recover(left, gap: gap), let r = recover(right, gap: gap)
        else { continue }
        return .split(axis, (axis.length(a.size) + 0.001) / (axis.length(area.size) - gap), l, r)
      }
    }
    return nil
  }
}

enum TileLayout: String, CaseIterable, Codable {
  case pinwheel = "Pinwheel"
  case dwindle = "Dwindle"
  case tall = "Tall"
  case wide = "Wide"
  case centered = "Centered"
  case scroll = "Scroll"
  case float = "Float"

  // Float is a desktop override, never a global layout or shortcut.
  static let tilingLayouts = allCases.filter { $0 != .float }

  // Older dotfiles, desktop overrides and UserDefaults used the original name.
  init?(savedName: String) {
    self.init(rawValue: savedName == "Fib" ? Self.pinwheel.rawValue : savedName)
  }
}

enum ScrollStyle: String, CaseIterable, Codable {
  case columns, fullWidth
  var label: String { self == .columns ? "Columns" : "Full Width" }
}

enum PinwheelDirection: String, CaseIterable, Codable {
  case clockwise, mirrored

  var label: String { rawValue.capitalized }

  // A hand-placed stack changes which side gets the third tile. The first
  // two slots stay in the top row, in the chosen left-to-right order.
  func order(for trio: Tree.Trio) -> [ID] {
    var slots = trio.order
    if self == .mirrored { slots.swapAt(0, 1) }
    return slots
  }
}

extension Tree {
  // A pair always uses both columns. Mirrored Pinwheel starts on the right
  // and reflects the same pattern inside every corner. Only the outer grid
  // inherits a hand-placed stack. Each smaller grid starts a new turn.
  static func pinwheel(
    _ order: [ID], preserving previous: Tree? = nil, stackOnLeft: Bool? = nil,
    direction: PinwheelDirection = .clockwise
  ) -> Tree? {
    guard let first = order.first else { return nil }
    guard order.count > 1 else { return .tile(first) }
    var corners = [[ID]](repeating: [], count: 4)
    for (slot, id) in order.enumerated() { corners[slot % 4].append(id) }
    // Map to physical corners in clockwise order (TL, TR, BR, BL).
    let left = stackOnLeft ?? (direction == .mirrored)
    if direction == .mirrored { corners.swapAt(0, 1) }
    if left { corners.swapAt(2, 3) }
    func column(_ top: Int, _ bottom: Int) -> Tree? {
      guard let upper = pinwheel(corners[top], direction: direction) else { return nil }
      guard let lower = pinwheel(corners[bottom], direction: direction) else { return upper }
      return .split(.y, 0.5, upper, lower)
    }
    guard let lhs = column(0, 3), let rhs = column(1, 2) else { return nil }
    let grid = Tree.split(.x, 0.5, lhs, rhs)
    return grid.keepingDividers(from: previous)
  }

  // Move custom widths and row heights with their windows when flipping.
  // Use the actual split instead of subtracting the ratio from one. Ratios
  // include a small rounding allowance, which would cost a point per flip.
  func mirroringColumns(in area: CGRect, limits: [ID: CGSize], gap: CGFloat) -> Tree {
    guard case .split(let axis, let ratio, let a, let b) = self,
      let (first, second) = partition(area, limits, gap: gap)
    else { return self }
    let left = a.mirroringColumns(in: first, limits: limits, gap: gap)
    let right = b.mirroringColumns(in: second, limits: limits, gap: gap)
    if axis == .y { return .split(.y, ratio, left, right) }
    let reversed = ratio == 0.5 ? ratio : (second.width + 0.001) / (area.width - gap)
    return .split(.x, reversed, right, left)
  }

  // A three-window Pinwheel board has one full-height tile. Carry the divider
  // ratios with the stack when dragging it from one side to the other.
  struct Trio {
    let tall: ID
    let top: ID
    let bottom: ID
    let stackOnLeft: Bool
    let columns: CGFloat
    let rows: CGFloat

    var order: [ID] { stackOnLeft ? [top, tall, bottom] : [tall, top, bottom] }

    func moving(_ id: ID, below: Bool) -> Tree {
      let single = Tree.tile(id == top ? bottom : top)
      let stacked = Tree.split(.y, rows, .tile(below ? tall : id), .tile(below ? id : tall))
      return .split(.x, columns, stackOnLeft ? single : stacked, stackOnLeft ? stacked : single)
    }
  }

  var trio: Trio? {
    switch self {
    case .split(.x, let x, .tile(let a), .split(.y, let y, .tile(let b), .tile(let c))):
      return Trio(tall: a, top: b, bottom: c, stackOnLeft: false, columns: x, rows: y)
    case .split(.x, let x, .split(.y, let y, .tile(let a), .tile(let c)), .tile(let b)):
      return Trio(tall: b, top: a, bottom: c, stackOnLeft: true, columns: x, rows: y)
    default: return nil
    }
  }

  // At launch a Space can already have a useful arrangement. Its existing
  // columns convey more information than the window IDs of two different apps.
  var clockwiseOrder: [ID]? {
    if let trio { return trio.order }
    switch self {
    case .tile(let id): return [id]
    case .split(.x, _, .tile(let a), .tile(let b)): return [a, b]
    case .split(
      .x, _, .split(.y, _, .tile(let a), .tile(let d)), .split(.y, _, .tile(let b), .tile(let c))):
      return [a, b, c, d]
    case .split(
      .y, _, .split(.x, _, .tile(let a), .tile(let b)), .split(.x, _, .tile(let d), .tile(let c))):
      return [a, b, c, d]
    default: return nil
    }
  }

  private func keepingDividers(from old: Tree?) -> Tree {
    guard case .split(let axis, _, let a, let b) = self,
      case .split(let former, let ratio, let left, let right) = old,
      axis == former
    else { return self }
    return .split(axis, ratio, a.keepingDividers(from: left), b.keepingDividers(from: right))
  }
}
