import CoreGraphics
import Foundation

struct Strip: Equatable {
  enum Width: Int, CaseIterable, Codable {
    case third, half, wide, full
    var label: String { ["⅓", "½", "⅔", "1"][rawValue] }

    func points(_ viewport: CGFloat, gap: CGFloat) -> CGFloat {
      let share: CGFloat = [1 / 3, 1 / 2, 2 / 3, 1][rawValue]
      return floor((viewport + gap) * share) - gap
    }
  }

  struct Column: Identifiable, Equatable {
    let id: Int
    var width: Width
  }

  private(set) var columns: [Column] = []
  private(set) var index = 0
  private(set) var offset: CGFloat = 0
  private var nextID = 1
  var gap: CGFloat = 12

  var focused: Int? { columns.isEmpty ? nil : columns[index].id }

  // Preserve widths and ordering across focus changes. New windows enter
  // immediately after focus, regardless of WindowServer stacking order.
  mutating func reconcile(_ ids: [Int], focused: Int?) {
    let live = Set(ids)
    let previous = self.focused
    columns.removeAll { !live.contains($0.id) }
    index = min(index, max(0, columns.count - 1))
    if let previous { select(previous) }
    let known = Set(columns.map(\.id))
    for id in ids where !known.contains(id) {
      if !columns.isEmpty { index += 1 }
      columns.insert(Column(id: id, width: .half), at: index)
    }
    if let focused { select(focused) }
    if focused == nil, let previous { select(previous) }
  }

  mutating func restore(_ ids: [Int], widths: [Width], offset: CGFloat) {
    columns = zip(ids, widths).map { Column(id: $0, width: $1) }
    index = 0
    self.offset = offset
  }

  mutating func swap(_ a: Int, _ b: Int) {
    guard let i = columns.firstIndex(where: { $0.id == a }),
      let j = columns.firstIndex(where: { $0.id == b })
    else { return }
    let selected = focused
    columns.swapAt(i, j)
    if let selected { select(selected) }
  }

  mutating func placeAtEdge(_ id: Int, left: Bool) {
    guard let i = columns.firstIndex(where: { $0.id == id }) else { return }
    let column = columns.remove(at: i)
    index = left ? 0 : columns.count
    columns.insert(column, at: index)
    offset = left ? 0 : .greatestFiniteMagnitude
  }

  mutating func insert(_ width: Width = .half) {
    if !columns.isEmpty { index += 1 }
    columns.insert(Column(id: nextID, width: width), at: index)
    nextID += 1
  }

  mutating func remove() {
    guard !columns.isEmpty else { return }
    columns.remove(at: index)
    index = max(0, min(index, columns.count - 1))
  }

  mutating func select(_ id: Int) {
    if let found = columns.firstIndex(where: { $0.id == id }) { index = found }
  }

  mutating func move(_ step: Int, swap: Bool) {
    let destination = index + step
    guard columns.indices.contains(destination) else { return }
    if swap { columns.swapAt(index, destination) }
    index = destination
  }

  mutating func resize(_ width: Width) {
    guard !columns.isEmpty else { return }
    columns[index].width = width
  }

  // Keep identity and widths independent of the viewport. Move only as far
  // as needed to reveal focus, then eliminate empty space at either end.
  mutating func layout(in viewport: CGRect, minimums: [Int: CGFloat] = [:]) -> [CGRect] {
    guard !columns.isEmpty else {
      offset = 0
      return []
    }
    var x: CGFloat = 0
    let frames = columns.map { column -> CGRect in
      let width = min(
        viewport.width, max(minimums[column.id] ?? 0, column.width.points(viewport.width, gap: gap))
      )
      defer { x += width + gap }
      return CGRect(x: x, y: viewport.minY, width: width, height: viewport.height)
    }
    let active = frames[index]
    offset = min(active.minX, max(offset, active.maxX - viewport.width))
    offset = max(0, min(offset, x - gap - viewport.width))
    return frames.map { $0.offsetBy(dx: viewport.minX - offset, dy: 0) }
  }
}

extension Strip {
  mutating func frames(in area: CGRect, display: CGRect, limits: [UInt32: CGSize]) -> [UInt32:
    CGRect]
  {
    guard !columns.isEmpty else { return [:] }
    if columns.count == 1 { return [UInt32(columns[0].id): area] }
    // macOS keeps about 40 points of offscreen windows visible. Reserve
    // space for these edges only when the strip overflows the work area.
    let minimums = Dictionary(
      uniqueKeysWithValues: columns.map {
        ($0.id, limits[UInt32($0.id)]?.width ?? 0)
      })
    let total = columns.reduce(-gap) {
      $0 + gap + max(minimums[$1.id] ?? 0, $1.width.points(area.width, gap: gap))
    }
    let rail = min(48, display.width / 10)
    var viewport = area
    if total > area.width {
      let inner = display.insetBy(dx: rail + gap, dy: 0)
      if inner.width > 3 * gap, area.intersects(inner) { viewport = area.intersection(inner) }
    }
    var rects = layout(in: viewport, minimums: minimums)
    if columns.count == 2 && columns.allSatisfy({ $0.width == .half }) && total <= area.width {
      rects[1].size.width = area.maxX - rects[1].minX
    }
    return Dictionary(
      uniqueKeysWithValues: zip(columns, rects).map { column, frame in
        var result = frame
        result.origin.x = max(
          display.minX + rail - frame.width, min(display.maxX - rail, frame.minX))
        return (UInt32(column.id), result)
      })
  }
}
