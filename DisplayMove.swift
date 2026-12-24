import Foundation

enum DisplayStep: String, CaseIterable {
  case previous, next
}

// One AX move to the active ordinary desktop on another screen. The
// WindowServer inventory must confirm both display and Space before reflow.
struct DisplayMove: Equatable {
  let window: WindowRef
  let source: BoardKey
  let destination: BoardKey
  let frame: CGRect

  enum Problem: String, Error {
    case single = "Connect a second display first"
    case unavailable = "Choose an ordinary desktop on the other display"
    case missing = "Waiting for complete desktop information"
    case changed = "Focused window changed"
    case fixed = "Window has a fixed size"
    case pinned = "App assigned in Dock"
    case fit = "Tiles do not fit on the other display"
  }

  static func translate(_ frame: CGRect, from source: CGRect, to target: CGRect) -> CGRect {
    // Preserve the distance along each available travel range. A window
    // against the right edge stays there, including on a smaller monitor.
    func offset(_ position: CGFloat, _ oldLength: CGFloat, _ newLength: CGFloat) -> CGFloat {
      let fraction = oldLength > 0 ? max(0, min(1, position / oldLength)) : 0.5
      return (fraction * max(0, newLength)).rounded()
    }
    let w = min(frame.width, target.width)
    let h = min(frame.height, target.height)
    return CGRect(
      x: target.minX
        + offset(frame.minX - source.minX, source.width - frame.width, target.width - w),
      y: target.minY
        + offset(frame.minY - source.minY, source.height - frame.height, target.height - h),
      width: w, height: h)
  }

  static func plan(
    _ step: DisplayStep, window w: TileWindow, in scene: TileSnapshot,
    engine: TileEngine, pinned: Bool
  ) throws -> DisplayMove {
    guard w.visible, scene.focused == w.id, scene.byID[w.id]?.ref == w.ref,
      scene.owners[w.id] == w.pid, scene.active.contains(w.board),
      let source = scene.areas[w.board], !source.isEmpty
    else { throw Problem.changed }
    guard !pinned else { throw Problem.pinned }
    guard w.resizable else { throw Problem.fixed }
    let order = scene.displays.sorted { a, b in
      if a.value.minX != b.value.minX { return a.value.minX < b.value.minX }
      if a.value.minY != b.value.minY { return a.value.minY < b.value.minY }
      return a.key < b.key
    }.map(\.key)
    guard order.count > 1, let index = order.firstIndex(of: w.board.display) else {
      throw Problem.single
    }
    let other = order[(index + (step == .next ? 1 : order.count - 1)) % order.count]
    let destinations = scene.active.filter { $0.display == other }
    guard destinations.count == 1, let key = destinations.first else { throw Problem.unavailable }
    return try projection(to: key, window: w, in: scene, engine: engine)
  }

  // Both explicit and remembered transfers check that the destination
  // still has room for all its tiles before touching a real window.
  static func projection(
    to key: BoardKey, window w: TileWindow, in scene: TileSnapshot, engine: TileEngine
  ) throws -> DisplayMove {
    guard let source = scene.areas[w.board], !source.isEmpty,
      let area = scene.areas[key], !area.isEmpty
    else { throw Problem.unavailable }
    guard scene.incomplete.isDisjoint(with: [key, w.board]) else { throw Problem.missing }
    var frame = translate(w.frame, from: source, to: area)
    if engine.placement(w) == .tile {
      // Build the prospective layout without changing any existing window.
      var preview = engine
      var projected = scene
      guard let i = projected.windows.firstIndex(where: { $0.ref == w.ref }) else {
        throw Problem.changed
      }
      projected.windows[i].board = key
      projected.windows[i].frame = frame
      _ = preview.arrange(projected)
      guard let tile = preview.targets[w.id],
        scene.windows.filter({ $0.board == key && engine.targets[$0.id] != nil })
          .allSatisfy({ preview.targets[$0.id] != nil })
      else { throw Problem.fit }
      frame = tile
    }
    return DisplayMove(window: w.ref, source: w.board, destination: key, frame: frame)
  }
}
