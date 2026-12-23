import CoreGraphics
import Foundation

extension TileLayout {
  var positions: [PrimaryPane.Position] {
    switch self {
    case .tall: [.left, .right]
    case .wide: [.top, .bottom]
    case .centered: [.center]
    case .dwindle, .pinwheel: []
    }
  }

  func pane(in choices: [Self: PrimaryPane] = [:]) -> PrimaryPane? {
    guard let position = positions.first else { return nil }
    return choices[self] ?? PrimaryPane(position: position, percent: self == .centered ? 50 : 60)
  }

  var actionID: String { "layout." + rawValue.lowercased() }

  func hint(in choices: [Self: PrimaryPane]) -> String {
    let side = pane(in: choices)?.position.rawValue ?? ""
    switch self {
    case .pinwheel: return "Fill the corners clockwise, then repeat inside each corner."
    case .dwindle: return "Split the focused tile along its long edge."
    case .tall: return "Keep the first window on the \(side) and stack the others beside it."
    case .wide: return "Keep the first window at the \(side) and line up the others in a row."
    case .centered:
      return "Center the first window and alternate the others between the left and right columns."
    }
  }
}

// All three primary layouts use the same split tree as the tiler. Position
// controls the outer split. The other windows divide the perpendicular axis.
struct PrimaryPane: Codable, Equatable {
  enum Position: String, Codable {
    case left, right, top, bottom, center
  }
  static let range = 30...70
  var position: Position
  var percent: Int
  var axis: Axis { position == .top || position == .bottom ? .y : .x }
  private var reversed: Bool { position == .right || position == .bottom }

  func tree(_ order: [ID], in area: CGRect, gap: CGFloat, limits: [ID: CGSize] = [:]) -> Tree? {
    guard let first = order.first else { return nil }
    let main = Tree.tile(first)
    guard order.count > 1 else { return main }
    let length = axis.length(area.size)
    let cross = axis.opposite
    let share = CGFloat(percent) / 100

    // Split a run in balanced halves. Subtract every gap before sharing
    // space, so e.g. three rows differ by at most a point.
    func run(_ ids: ArraySlice<ID>, _ extent: CGFloat) -> Tree {
      if ids.count == 1 { return .tile(ids[ids.startIndex]) }
      let count = ids.count / 2
      let unit = (extent + gap) / CGFloat(ids.count)
      let split = (unit * CGFloat(count)).rounded() - gap
      let available = extent - gap
      return .split(
        cross, (split + 0.001) / max(1, available),
        run(ids.prefix(count), split), run(ids.dropFirst(count), available - split))
    }
    let span = cross.length(area.size)
    // Wrap a crowded column (or row) before falling back to general splits.
    // Keep the primary intact on smaller displays and respect app minimums.
    func stack(_ ids: ArraySlice<ID>) -> Tree {
      let minimum = ids.reduce(-gap) { $0 + gap + cross.length(limits[$1] ?? minimumTile) }
      guard ids.count > 1, minimum > span else { return run(ids, span) }
      let mid = ids.count / 2
      return .split(axis, 0.5, stack(ids.prefix(mid)), stack(ids.dropFirst(mid)))
    }
    if position == .center, order.count >= 3 {
      // 2, 4, 6… on the left and 3, 5, 7… on the right. A pair uses the
      // ordinary left split, so there is never an empty column.
      let left = stack(stride(from: 1, to: order.count, by: 2).map { order[$0] }[...])
      let right = stack(stride(from: 2, to: order.count, by: 2).map { order[$0] }[...])
      let usable = length - 2 * gap
      let minLeft = left.minimum(limits, gap: gap).width
      let minRight = right.minimum(limits, gap: gap).width
      let minMain = main.minimum(limits, gap: gap).width
      let width = max(minMain, min(usable - minLeft - minRight, (usable * share).rounded()))
      let spare = usable - width
      let side = max(minLeft, min(spare - minRight, floor(spare / 2)))
      let rest = Tree.split(
        .x, (width + 0.001) / max(1, usable - side), main, right)
      return .split(.x, (side + 0.001) / max(1, length - gap), left, rest)
    }
    let others = stack(order.dropFirst())
    let available = max(1, length - gap)
    let primary = (available * share).rounded()
    let split = reversed ? available - primary : primary
    return .split(
      axis, (split + 0.001) / available,
      reversed ? others : main, reversed ? main : others)
  }

  // Recover arrival order from a clean desktop after a relaunch. The BSP
  // cut found by Tree.recover can group adjacent rows in a different order.
  func recover(_ frames: [ID: CGRect], in area: CGRect, gap: CGFloat) -> (order: [ID], tree: Tree)?
  {
    let sorted = frames.keys.sorted {
      let a = frames[$0]!
      let b = frames[$1]!
      if axis.low(a) == axis.low(b) { return axis.opposite.low(a) < axis.opposite.low(b) }
      return axis.low(a) < axis.low(b)
    }
    guard sorted.count >= 2 else { return nil }
    var order = sorted
    if position == .center, sorted.count >= 3 {
      let mid = sorted.count / 2
      order = [sorted[mid]]
      for i in 0..<mid {
        order.append(sorted[i])
        if mid + 1 + i < sorted.count { order.append(sorted[mid + 1 + i]) }
      }
    } else if reversed {
      order.insert(order.removeLast(), at: 0)
    }
    guard let plan = tree(order, in: area, gap: gap) else { return nil }
    // Keep a manually resized divider only when all its children still
    // occupy the expected slots. A different layout starts with fresh ratios.
    func measure(_ node: Tree) -> (Tree, CGRect) {
      switch node {
      case .tile(let id): return (node, frames[id]!)
      case .split(let axis, _, let first, let second):
        let (a, left) = measure(first)
        let (b, right) = measure(second)
        let bounds = left.union(right)
        let ratio = (axis.length(left.size) + 0.001) / max(1, axis.length(bounds.size) - gap)
        return (.split(axis, ratio, a, b), bounds)
      }
    }
    let result = measure(plan).0
    let placed = result.frames(area, gap: gap)
    guard frames.allSatisfy({ placed[$0.key]?.near($0.value, tolerance: 2) == true })
    else { return nil }
    return (order, result)
  }
}

extension Tree {
  // A fallback split can have exactly the same IDs as the requested layout.
  // Preserve dividers only if both the axes and the slots still agree.
  private func sameSlots(as old: Tree) -> Bool {
    switch (self, old) {
    case (.tile(let a), .tile(let b)): a == b
    case (.split(let x, _, let a, let b), .split(let y, _, let c, let d)):
      x == y && a.sameSlots(as: c) && b.sameSlots(as: d)
    default: false
    }
  }

  func preservingPane(from previous: Tree?, sameTiles: Bool, centered: Bool) -> Tree {
    guard let previous else { return self }
    if sameTiles { return sameSlots(as: previous) ? previous : self }
    guard case .split(let axis, _, let a, let b) = self,
      case .split(let oldAxis, let ratio, let left, let right) = previous,
      axis == oldAxis
    else { return self }
    if centered {
      // Only three-column layouts have a pair of outer dividers.
      guard case .split(.x, _, .tile(let main), let stack) = b,
        case .split(.x, let inner, .tile(let oldMain), _) = right, main == oldMain
      else { return self }
      return .split(.x, ratio, a, .split(.x, inner, .tile(main), stack))
    }
    // Adding a stack member should not reset a resized Tall or Wide pane.
    if case .tile = a, a == left { return .split(axis, ratio, a, b) }
    if case .tile = b, b == right { return .split(axis, ratio, a, b) }
    return self
  }
}
