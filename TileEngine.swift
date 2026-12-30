import CoreGraphics
import Foundation

struct WindowRef: Hashable {
  let id: ID
  let pid: Int32
}

struct BoardKey: Hashable {
  let display: String
  let space: UInt64
}

enum LayoutAction: Equatable {
  case focus(Direction)
  case swap(Direction)
  case stack(left: Bool)
  case toggle
  case makePrimary
  case resize(TileResize)
  case maximize
  case undo
  case display(DisplayStep)
}

struct TileWindow: Equatable {
  let id: ID
  let pid: Int32
  var ref: WindowRef { WindowRef(id: id, pid: pid) }
  let name: WindowName
  var board: BoardKey
  var frame: CGRect
  let resizable: Bool
  var visible: Bool
}

struct TileSnapshot {
  var areas: [BoardKey: CGRect]
  var windows: [TileWindow]
  var owners: [ID: Int32]
  var focused: ID?
  var incomplete: Set<BoardKey> = []
  var displays: [String: CGRect] = [:]
  var numbers: [UInt64: Int] = [:]
  var active: Set<BoardKey> = []
  var spaceUUIDs: [UInt64: UUID] = [:]
  var ambiguousApps: Set<String> = []
  var byID: [ID: TileWindow] { Dictionary(uniqueKeysWithValues: windows.map { ($0.id, $0) }) }

  // Count visible standard windows before placement rules filter out floaters.
  // Other Spaces and minimized windows never make this desktop look busy.
  var windowsWithNeighbors: Set<WindowRef> {
    let desktops = Dictionary(grouping: windows.filter(\.visible), by: \.board.space)
    return Set(desktops.values.filter { $0.count > 1 }.flatMap { $0.map(\.ref) })
  }
}

extension CGRect {
  func near(_ other: CGRect, tolerance: CGFloat = 1) -> Bool {
    abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
      && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
  }
  func clamped(to area: CGRect) -> CGRect {
    let w = min(width, area.width)
    let h = min(height, area.height)
    return CGRect(
      x: max(area.minX, min(minX, area.maxX - w)), y: max(area.minY, min(minY, area.maxY - h)),
      width: w, height: h)
  }
}

extension Tree {
  // A grid can have several valid BSP cuts. Follow the chosen layout's cuts
  // to recover each slot and its divider, even after swaps or nested splits.
  fileprivate func matching(
    _ frames: [ID: CGRect], order: [ID], in area: CGRect, gap: CGFloat
  ) -> (order: [ID], tree: Tree)? {
    var occupants = [ID: ID]()
    typealias Window = Dictionary<ID, CGRect>.Element
    func measure(_ node: Tree, _ windows: ArraySlice<Window>) -> (Tree, CGRect)? {
      switch node {
      case .tile(let slot):
        guard windows.count == 1, let window = windows.first else { return nil }
        occupants[slot] = window.key
        return (.tile(window.key), window.value)
      case .split(let axis, _, let first, let second):
        let sorted = windows.sorted { axis.low($0.value) < axis.low($1.value) }
        let count = first.ids.count
        guard let (a, left) = measure(first, sorted.prefix(count)),
          let (b, right) = measure(second, sorted.dropFirst(count))
        else { return nil }
        let bounds = left.union(right)
        let ratio = (axis.length(left.size) + 0.001) / max(1, axis.length(bounds.size) - gap)
        return (.split(axis, ratio, a, b), bounds)
      }
    }
    guard let (tree, _) = measure(self, Array(frames)[...]) else { return nil }
    let placed = tree.frames(area, gap: gap)
    // Reject gaps, overlaps and unrelated arrangements instead of guessing.
    let recovered = order.compactMap { occupants[$0] }
    guard recovered.count == frames.count,
      frames.allSatisfy({ placed[$0.key]?.near($0.value, tolerance: 2) == true })
    else { return nil }
    return (recovered, tree)
  }
}

// Each native Space owns its own focus and topology. Keep recent layouts
// while minimized or temporarily floating leaves are absent.
struct Board {
  var strip = Strip()
  var fullWidth = false
  var tree: Tree?
  var focus: ID?
  var area: CGRect = .zero
  private(set) var selectedLayout: TileLayout?
  private(set) var selectedPane: PrimaryPane?
  private var direction: PinwheelDirection = .clockwise
  private(set) var primaryID: ID?
  private var history: [Tree] = []
  // Arrival order keeps corner positions and primary panes stable across
  // focus changes, minimize, floating, and moves.
  private var arrivals: [ID] = []
  private(set) var stackOnLeft: Bool?
  private var gap = defaultGap

  // A swap changes the arrival order too. Tree traversal alone cannot
  // identify the primary pane or the next corner of a mirrored Pinwheel.
  var tileOrder: [ID] {
    if selectedLayout == .scroll { return strip.columns.map { ID($0.id) } }
    let current = Set(tree?.ids ?? [])
    return arrivals.filter(current.contains)
  }

  func matches(_ layout: TileLayout, pane: PrimaryPane?, direction: PinwheelDirection) -> Bool {
    selectedLayout == layout && selectedPane == pane
      && (layout != .pinwheel || self.direction == direction)
  }

  mutating func recover(_ previous: Tree, stackOnLeft: Bool? = nil) {
    tree = previous
    self.stackOnLeft = stackOnLeft
  }

  mutating func resetSplits() {
    strip = Strip()
    stackOnLeft = nil
    primaryID = nil
    tree = nil
    history.removeAll()
  }

  mutating func update(
    _ ids: [ID], in rect: CGRect, existing: Set<ID>, limits: [ID: CGSize], layout: TileLayout,
    gap: CGFloat = defaultGap, primaryPanes: [TileLayout: PrimaryPane] = [:],
    pinwheelDirection: PinwheelDirection = .clockwise
  ) {
    let pane = layout.pane(in: primaryPanes)
    if let selectedLayout, selectedLayout != layout || selectedPane != pane { resetSplits() }
    if selectedLayout == .pinwheel, layout == .pinwheel, direction != pinwheelDirection {
      stackOnLeft = stackOnLeft.map { !$0 }
      tree = tree?.mirroringColumns(in: area, limits: limits, gap: self.gap)
      history.removeAll()
    }
    direction = pinwheelDirection
    let sameSize = selectedLayout == nil || (rect.size == area.size && gap == self.gap)
    selectedLayout = layout
    selectedPane = pane
    self.gap = gap
    let active = Set(ids)
    if !arrivals.prefix(3).allSatisfy(existing.contains) { stackOnLeft = nil }
    arrivals.removeAll { !existing.contains($0) }
    var seen = Set(arrivals)
    arrivals += ids.filter { seen.insert($0).inserted }
    let ordered = arrivals.filter(active.contains)
    if layout == .scroll {
      area = rect
      strip.gap = gap
      let retained = strip.columns.map(\.id).filter { existing.contains(ID($0)) }
      strip.reconcile(retained, focused: nil)
      strip.reconcile(
        ordered.map(Int.init),
        focused: focus.map(Int.init) ?? strip.focused ?? ordered.first.map(Int.init))
      focus = strip.focused.map(ID.init)
      return
    }
    history.removeAll { !Set($0.ids).isSubset(of: existing) }
    let old = tree?.prune(existing)
    let rotated = !area.isEmpty && Axis(area) != Axis(rect)
    if rotated || (pane != nil && !sameSize) { history.removeAll() }
    var base = rotated ? nil : old
    var sameTiles = Set(tree?.ids ?? []) == active
    if let old, !rotated, Set(old.ids) != active {
      history.removeAll { Set($0.ids) == Set(old.ids) }
      history.insert(old, at: 0)
      if history.count > 12 { history.removeLast() }
    }
    if Set(base?.ids ?? []) != active,
      let previous = history.first(where: { Set($0.ids) == active })
    {
      base = previous
      sameTiles = true
    }
    primaryID = nil
    if layout == .pinwheel,
      let grid = Tree.pinwheel(
        ordered, preserving: base, stackOnLeft: stackOnLeft, direction: direction),
      grid.fits(rect, limits, gap: gap)
    {
      tree = grid
    } else if let pane,
      let plan = pane.tree(ordered, in: rect, gap: gap, limits: limits),
      plan.fits(rect, limits, gap: gap)
    {
      // A pruned Centered tree can mistake an old side column for the
      // new primary. Compare the intact layout when membership changes.
      let previous = sameTiles ? base : tree
      tree = plan.preservingPane(
        from: sameSize ? previous : nil, sameTiles: sameTiles,
        centered: layout == .centered)
      primaryID = ordered.first
    } else {
      let order =
        (old?.ids.filter(active.contains) ?? [])
        + ordered.filter { !(old?.ids.contains($0) ?? false) }
      tree = Tree.update(base, windows: order, focus: focus, in: rect, limits: limits, gap: gap)
    }
    area = rect
    if let focus, !existing.contains(focus) { self.focus = nil }
  }

  mutating func frames(display: CGRect, limits: [ID: CGSize]) -> [ID: CGRect] {
    if fullWidth {
      // Stack in place. AXRaise reveals the next tile without moving other windows.
      return Dictionary(uniqueKeysWithValues: tileOrder.map { ($0, area) })
    }
    if selectedLayout == .scroll { return strip.frames(in: area, display: display, limits: limits) }
    return tree?.frames(area, limits: limits, gap: gap) ?? [:]
  }

  mutating func moveToStack(_ id: ID, below: Bool, limits: [ID: CGSize]) -> CGRect? {
    guard let trio = tree?.trio, id == trio.top || id == trio.bottom else { return nil }
    let next = trio.moving(id, below: below)
    guard let moved = next.trio, let frame = next.frames(area, limits: limits, gap: gap)[id]
    else { return nil }
    let slots = arrivals.indices.filter { trio.order.contains(arrivals[$0]) }
    guard slots.count == 3 else { return nil }
    for (slot, window) in zip(slots, direction.order(for: moved)) {
      arrivals[slot] = window
    }
    tree = next
    stackOnLeft = moved.stackOnLeft
    history.removeAll()
    return frame
  }

  mutating func swap(_ id: ID, _ other: ID, limits: [ID: CGSize]) {
    if selectedLayout == .scroll {
      strip.swap(Int(id), Int(other))
      return
    }
    guard let next = tree?.swapped(id, other), next.fits(area, limits, gap: gap) else { return }
    tree = next
    if let a = arrivals.firstIndex(of: id), let b = arrivals.firstIndex(of: other) {
      arrivals.swapAt(a, b)
      if primaryID == id { primaryID = other } else if primaryID == other { primaryID = id }
    }
    history.removeAll()
  }
  mutating func resize(_ id: ID, from old: CGRect, to rect: CGRect, limits: [ID: CGSize]) {
    if selectedLayout == .scroll {
      strip.select(Int(id))
      let nearest = Strip.Width.allCases.min {
        abs($0.points(area.width, gap: gap) - rect.width)
          < abs($1.points(area.width, gap: gap) - rect.width)
      }
      if let nearest { strip.resize(nearest) }
      return
    }
    tree = tree?.resized(id, from: old, to: rect, in: area, limits: limits, gap: gap)
    history.removeAll()
  }

  mutating func adjust(_ id: ID, by change: TileResize, limits: [ID: CGSize]) -> Bool {
    if selectedLayout == .scroll {
      guard !fullWidth, change.axis == .x, tileOrder.contains(id), strip.columns.count > 1 else {
        return false
      }
      strip.select(Int(id))
      let value = strip.columns[strip.index].width.rawValue + (change.growing ? 1 : -1)
      guard let width = Strip.Width(rawValue: value) else { return false }
      strip.resize(width)
      return true
    }
    let step = max(1, (change.axis.length(area.size) * 0.05).rounded())
    guard let tree,
      let next = tree.adjusting(id, by: change, step: step, in: area, limits: limits, gap: gap),
      let before = tree.frames(area, limits: limits, gap: gap)[id],
      let after = next.frames(area, limits: limits, gap: gap)[id],
      before.size != after.size
    else { return false }
    self.tree = next
    history.removeAll()
    return true
  }
}

struct TileEngine {
  private(set) var layout: TileLayout
  private(set) var desktopLayouts: [Int: TileLayout]
  private(set) var primaryPanes: [TileLayout: PrimaryPane]
  private(set) var scrollStyle: ScrollStyle
  private(set) var pinwheelDirection: PinwheelDirection
  private let recoverPaneSizes: Bool
  var rules = Rules()

  var gap: CGFloat
  init(
    layout: TileLayout = .dwindle, gap: CGFloat = defaultGap,
    desktopLayouts: [Int: TileLayout] = [:], primaryPanes: [TileLayout: PrimaryPane] = [:],
    pinwheelDirection: PinwheelDirection = .clockwise, scrollStyle: ScrollStyle = .columns,
    recoverPaneSizes: Bool = true
  ) {
    self.layout = layout
    self.recoverPaneSizes = recoverPaneSizes
    self.gap = gap
    self.desktopLayouts = desktopLayouts
    self.primaryPanes = primaryPanes
    self.scrollStyle = scrollStyle
    self.pinwheelDirection = pinwheelDirection
  }

  mutating func select(
    _ layout: TileLayout, desktopLayouts: [Int: TileLayout]? = nil,
    primaryPanes: [TileLayout: PrimaryPane]? = nil, pinwheelDirection: PinwheelDirection? = nil,
    scrollStyle: ScrollStyle? = nil
  ) {
    self.layout = layout
    if let desktopLayouts { self.desktopLayouts = desktopLayouts }
    if let primaryPanes { self.primaryPanes = primaryPanes }
    if let scrollStyle { self.scrollStyle = scrollStyle }
    if let pinwheelDirection { self.pinwheelDirection = pinwheelDirection }
  }

  func layout(for key: BoardKey, in snapshot: TileSnapshot) -> TileLayout {
    let chosen = snapshot.numbers[key.space].flatMap { desktopLayouts[$0] } ?? layout
    if chosen == .scroll && scrollStyle == .columns
      && (snapshot.displays.count != 1 || snapshot.displays[key.display] == nil)
    {
      return .dwindle
    }
    return chosen
  }
  private(set) var boards = [BoardKey: Board]()
  private(set) var targets = [ID: CGRect]()
  private(set) var limits = [ID: CGSize]()
  private var owners = [ID: Int32]()
  private var manual = [ID: Placement]()
  private var restore = [ID: CGRect]()
  private var returning = [ID: CGRect]()
  private(set) var maximized = [BoardKey: WindowRef]()
  private var undo = [BoardKey: SavedLayout]()

  // Each desktop has a single undo step. Save no names or titles. Only the
  // exact windows that were on this display and Space can receive the edit.
  private struct SavedLayout {
    let board: Board
    let refs: Set<WindowRef>
    let manual: [ID: Placement]
    let restore: [ID: CGRect]
    let floats: [ID: CGRect]
    let maximized: WindowRef?
  }

  private func savedLayout(_ key: BoardKey, in snapshot: TileSnapshot) -> SavedLayout? {
    guard let board = boards[key], !snapshot.incomplete.contains(key) else { return nil }
    let windows = snapshot.windows.filter { $0.board == key }
    let ids = Set(windows.map(\.id))
    return SavedLayout(
      board: board, refs: Set(windows.map(\.ref)),
      manual: manual.filter { ids.contains($0.key) },
      restore: restore.filter { ids.contains($0.key) },
      floats: Dictionary(
        uniqueKeysWithValues: windows.filter { placement($0) == .float }.map { ($0.id, $0.frame) }),
      maximized: maximized[key])
  }

  func canUndo(_ key: BoardKey) -> Bool { undo[key] != nil }

  mutating func resetTransientLayouts() {
    undo.removeAll()
    maximized.removeAll()
  }

  mutating func finishedMove(_ transfer: DisplayMove, in scene: TileSnapshot) {
    for key in [transfer.source, transfer.destination] {
      undo[key] = nil
      maximized[key] = nil
    }
    let id = transfer.window.id
    returning[id] = nil
    if let original = restore[id], let from = scene.areas[transfer.source],
      let to = scene.areas[transfer.destination]
    {
      restore[id] = DisplayMove.translate(original, from: from, to: to)
    }
  }

  mutating func finishedRestoring(_ id: ID) { returning[id] = nil }

  // Memory and display moves can inspect a new desktop before arrange updates its board.
  func placement(_ w: TileWindow, in scene: TileSnapshot? = nil) -> Placement {
    let mode = scene.map { layout(for: w.board, in: $0) } ?? boards[w.board]?.selectedLayout
    if mode == .float { return .float }
    return windowPlacement(w)
  }

  private func windowPlacement(_ w: TileWindow) -> Placement {
    w.resizable ? (manual[w.id] ?? rules.placement(for: w.name)) : .float
  }

  mutating func toggle(_ w: TileWindow) {
    guard w.resizable else { return }
    manual[w.id] = placement(w) == .float ? .tile : .float
  }

  mutating func setRules(_ new: Rules, windows: [TileWindow], affected: PlacementRule) {
    rules = new
    for w in windows where affected.matches(w.name) {
      manual.removeValue(forKey: w.id)
      undo[w.board] = nil
      maximized[w.board] = nil
    }
  }

  mutating func learnMinimum(
    _ id: ID, actual: CGRect, requested: CGRect, in area: CGRect? = nil,
    backgroundSize: CGSize? = nil
  ) {
    // Apps may enforce size from their trailing edge, leaving the origin
    // shifted left or up. Ignore unrelated moves and transient stale frames.
    func anchored(_ axis: Axis) -> Bool {
      if abs(axis.low(actual) - axis.low(requested)) <= 1 { return true }
      guard let area, abs(axis.high(requested) - axis.high(area)) <= 1,
        axis.length(actual.size) > axis.length(requested.size) + 2
      else { return false }
      return abs(axis.high(actual) - axis.high(requested)) <= 1
    }
    guard !actual.isEmpty, !requested.isEmpty, anchored(.x), anchored(.y) else { return }
    var size = limits[id] ?? minimumTile
    // Some apps retain an old outer edge after padding changes. An inferred
    // minimum larger than the whole work area would evict even a lone tile.
    // On a hidden Space only a dimension the app actually changed can
    // distinguish a real constraint from a stale WindowServer frame.
    if actual.width > requested.width + 2, actual.width <= (area?.width ?? .infinity),
      backgroundSize?.width != actual.width
    {
      size.width = max(size.width, actual.width)
    }
    if actual.height > requested.height + 2, actual.height <= (area?.height ?? .infinity),
      backgroundSize?.height != actual.height
    {
      size.height = max(size.height, actual.height)
    }
    if size != minimumTile { limits[id] = size }
  }

  mutating func resize(_ w: TileWindow) {
    guard let old = targets[w.id], old.size != w.frame.size else { return }
    // A manual resize is positive evidence that the app's old minimum
    // loosened, for example after hiding a sidebar.
    if let known = limits[w.id] {
      let smaller = CGSize(
        width: max(minimumTile.width, min(known.width, w.frame.width)),
        height: max(minimumTile.height, min(known.height, w.frame.height)))
      limits[w.id] = smaller == minimumTile ? nil : smaller
    }
    boards[w.board]?.resize(w.id, from: old, to: w.frame, limits: limits)
  }

  func neighbour(_ w: TileWindow, direction: Direction, windows: [TileWindow], swap: Bool) -> ID? {
    let tiled = targets[w.id] != nil
    if swap && !tiled { return nil }
    if tiled, let board = boards[w.board], board.selectedLayout == .scroll,
      let index = board.tileOrder.firstIndex(of: w.id)
    {
      guard direction == .left || direction == .right else { return nil }
      let next = index + (direction == .left ? -1 : 1)
      let order = board.tileOrder
      guard order.indices.contains(next),
        windows.contains(where: { $0.id == order[next] && $0.visible })
      else { return nil }
      return order[next]
    }
    var managed = [ID: CGRect]()
    var all = [ID: CGRect]()
    for other in windows where other.visible && other.id != w.id {
      if swap && other.board != w.board { continue }
      all[other.id] = other.frame
      if let rect = targets[other.id] { managed[other.id] = rect }
    }
    if tiled, let best = direction.neighbour(of: w.frame, in: managed) { return best }
    return swap ? nil : direction.neighbour(of: w.frame, in: all)
  }

  mutating func swap(_ w: TileWindow, with id: ID) {
    guard let order = boards[w.board]?.tileOrder, order.contains(w.id), order.contains(id) else {
      return
    }
    boards[w.board]?.swap(w.id, id, limits: limits)
  }

  // Call after arrange has accounted for any external changes. The caller
  // arranges once more to turn a successful edit into a window placement plan.
  mutating func edit(_ action: LayoutAction, on w: TileWindow, in snapshot: TileSnapshot) -> String?
  {
    let key = w.board
    if layout(for: key, in: snapshot) == .float {
      return "Choose a tiling layout for this desktop in Desktop Layouts."
    }
    guard w.visible, snapshot.byID[w.id]?.ref == w.ref,
      let previous = savedLayout(key, in: snapshot)
    else { return "Window layout changed" }
    switch action {
    case .undo:
      guard let saved = undo[key], saved.refs == previous.refs else {
        return "No layout change to undo"
      }
      for ref in saved.refs {
        if let frame = saved.floats[ref.id], previous.floats[ref.id] == nil {
          returning[ref.id] = frame
        } else {
          returning[ref.id] = nil
        }
        manual[ref.id] = saved.manual[ref.id]
        restore[ref.id] = saved.restore[ref.id]
      }
      boards[key] = saved.board
      maximized[key] = saved.maximized
      undo[key] = nil
      return nil
    case .toggle:
      guard w.resizable else { return "Window has a fixed size" }
      toggle(w)
    case .stack(let left):
      guard stack(w, left: left) else { return "Stacking needs three Pinwheel tiles that fit" }
      guard boards[key]?.tree != previous.board.tree else { return nil }
    case .makePrimary:
      guard let primary = previous.board.primaryID, targets[w.id] != nil else {
        return "Make primary needs a tile in Tall, Wide, or Centered"
      }
      guard primary != w.id else { return nil }
      swap(w, with: primary)
      guard boards[key]?.tileOrder != previous.board.tileOrder else { return "Tiles do not fit" }
    case .swap(let direction):
      guard let other = neighbour(w, direction: direction, windows: snapshot.windows, swap: true)
      else { return "No tile in that direction" }
      swap(w, with: other)
      guard boards[key]?.tileOrder != previous.board.tileOrder else { return "Tiles do not fit" }
    case .resize(let change):
      guard boards[key]?.adjust(w.id, by: change, limits: limits) == true else {
        return "No room to adjust that divider"
      }
    case .maximize:
      if previous.board.fullWidth { return "Scroll already fills the work area" }
      guard targets[w.id] != nil, previous.board.tileOrder.count > 1 else {
        return "Maximize needs a tile with a neighbor"
      }
      maximized[key] = maximized[key] == w.ref ? nil : w.ref
    case .focus, .display: return "This command needs a live desktop"
    }
    if action != .maximize { maximized[key] = nil }
    undo[key] = previous
    return nil
  }

  // Put the focused tile in the requested lower corner. If that column is
  // tall, reuse the same split as a mouse drop. Otherwise exchange its slots.
  @discardableResult
  mutating func stack(_ w: TileWindow, left: Bool) -> Bool {
    guard boards[w.board]?.selectedLayout == .pinwheel, w.visible, placement(w) == .tile,
      targets[w.id] != nil,
      var board = boards[w.board], let trio = board.tree?.trio, trio.order.contains(w.id)
    else { return false }
    if trio.stackOnLeft == left {
      if w.id == trio.bottom { return true }
      board.swap(w.id, trio.bottom, limits: limits)
    } else {
      let tall = w.id == trio.tall
      guard board.moveToStack(tall ? trio.bottom : w.id, below: !tall, limits: limits) != nil
      else { return false }
    }
    guard let next = board.tree?.trio, next.bottom == w.id, next.stackOnLeft == left else {
      return false
    }
    boards[w.board] = board
    return true
  }

  // Compute every known desktop in one pass, including the source of a
  // just-completed move. Never guess at a layout for a partial AX snapshot.
  mutating func arrange(_ snapshot: TileSnapshot, restoring memory: WorkspaceRestore = .init())
    -> [ID: CGRect]
  {
    let live = Set(
      snapshot.owners.compactMap { id, pid in owners[id] == nil || owners[id] == pid ? id : nil })
    for id in Set(owners.keys).subtracting(live) {
      manual[id] = nil
      restore[id] = nil
      returning[id] = nil
      limits[id] = nil
      targets[id] = nil
    }
    owners = snapshot.owners
    let groups = Dictionary(grouping: snapshot.windows, by: \.board)
    var next = [ID: CGRect]()
    var changes = [ID: CGRect]()
    for (key, area) in snapshot.areas {
      let windows = groups[key] ?? []
      let layout = layout(for: key, in: snapshot)
      let pane = layout.pane(in: primaryPanes)
      if snapshot.incomplete.contains(key) {
        for w in windows where live.contains(w.id) { next[w.id] = targets[w.id] }
        continue
      }
      let tiles = layout == .float ? [] : windows.filter { windowPlacement($0) == .tile }
      // A limit learned on a larger display may be impossible here. Give
      // the app a fresh chance to fit, preserving the other axis.
      for tile in tiles {
        guard var size = limits[tile.id] else { continue }
        if size.width > area.width { size.width = minimumTile.width }
        if size.height > area.height { size.height = minimumTile.height }
        limits[tile.id] = size == minimumTile ? nil : size
      }
      var board = boards[key] ?? Board()
      let fullWidth = layout == .scroll && scrollStyle == .fullWidth
      if board.fullWidth != fullWidth {
        maximized[key] = nil
        undo[key] = nil
      }
      if let saved = undo[key],
        saved.refs != Set(windows.map(\.ref)) || saved.board.area != area
          || !saved.board.matches(layout, pane: pane, direction: pinwheelDirection)
      {
        undo[key] = nil
      }
      if board.area != area || !board.matches(layout, pane: pane, direction: pinwheelDirection)
        || Set(board.tileOrder) != Set(tiles.map(\.id))
      {
        maximized[key] = nil
      }
      // Retain a clean BSP layout on launch. Otherwise use a stable
      // order independent of the current window stacking order.
      var order = tiles.map(\.id).sorted()
      if let saved = memory.boards[key], Set(saved.order) == Set(order),
        layout == .scroll ? saved.widths != nil : saved.tree?.fits(area, limits, gap: gap) == true
      {
        board = Board()
        order = saved.order
        if let widths = saved.widths {
          board.strip.restore(order.map(Int.init), widths: widths, offset: saved.offset)
        } else if let tree = saved.tree {
          board.recover(tree, stackOnLeft: saved.stackOnLeft)
        }
        undo[key] = nil
        maximized[key] = nil
      } else if boards[key] == nil && tiles.count > 1 {
        let initial = Dictionary(uniqueKeysWithValues: tiles.map { ($0.id, $0.frame) })
        let bounds = initial.values.reduce(CGRect.null) { $0.union($1) }
        if let pane, let plan = pane.tree(order, in: area, gap: gap),
          let recovered = plan.matching(initial, order: order, in: area, gap: gap)
        {
          order = recovered.order
          // An explicit --tall, --wide or --centered launch should honor
          // its pane size even when an old layout has the same shape.
          if recoverPaneSizes { board.recover(recovered.tree) }
        } else if layout == .pinwheel, bounds.near(area, tolerance: 2) {
          // A manually flipped three-tile stack may have grown into a
          // larger grid. Try the configured direction first when both fit.
          let left = pinwheelDirection == .mirrored
          for side in [left, !left] {
            guard let plan = Tree.pinwheel(order, stackOnLeft: side, direction: pinwheelDirection),
              let recovered = plan.matching(initial, order: order, in: area, gap: gap)
            else { continue }
            order = recovered.order
            board.recover(recovered.tree, stackOnLeft: side == left ? nil : side)
            break
          }
        } else if layout == .dwindle, bounds.near(area, tolerance: 2),
          let recovered = Tree.recover(initial, gap: gap)
        {
          if let existing = recovered.clockwiseOrder { order = existing }
          board.recover(recovered)
        }
      }
      board.fullWidth = fullWidth
      board.update(
        order, in: area, existing: live, limits: limits, layout: layout, gap: gap,
        primaryPanes: primaryPanes, pinwheelDirection: pinwheelDirection)
      if let id = snapshot.focused, board.tileOrder.contains(id) {
        board.focus = id
        if layout == .scroll { board.strip.select(Int(id)) }
      }
      var frames = board.frames(display: snapshot.displays[key.display] ?? area, limits: limits)
      boards[key] = board
      if let enlarged = maximized[key] {
        if frames.count > 1 && tiles.contains(where: { $0.ref == enlarged })
          && !tiles.contains(where: { $0.id == snapshot.focused && $0.ref != enlarged })
        {
          frames[enlarged.id] = area
        } else {
          maximized[key] = nil
        }
      }
      for w in windows {
        if let frame = frames[w.id] {
          returning[w.id] = nil
          if restore[w.id] == nil { restore[w.id] = w.frame }
          next[w.id] = frame
          // Apply even a one-pixel adjustment when the requested layout
          // changes. Once attempted, tolerate apps rounding to whole points.
          if !frame.near(w.frame) || (targets[w.id] != frame && frame != w.frame) {
            changes[w.id] = frame
          }
        } else if w.resizable && placement(w) == .float {
          if let frame = memory.floats[w.ref] {
            restore[w.id] = nil
            returning[w.id] = nil
            // Only one request. An immediate drag or an app rejecting the
            // size must never turn a remembered float into a stuck window.
            let proposed = frame.clamped(to: area)
            if !proposed.near(w.frame) { changes[w.id] = proposed }
          } else if let original = restore.removeValue(forKey: w.id) {
            var restored = original.clamped(to: area)
            if restored.near(w.frame) && restored.near(area, tolerance: 3) {
              restored = area.insetBy(dx: floor(area.width * 0.15), dy: floor(area.height * 0.15))
            }
            returning[w.id] = restored
          }
          if let destination = returning[w.id] {
            if destination.near(w.frame) {
              returning[w.id] = nil
            } else {
              changes[w.id] = destination
            }
          }
        }
      }
    }
    boards = boards.filter { snapshot.areas[$0.key] != nil }
    undo = undo.filter { snapshot.areas[$0.key] != nil }
    maximized = maximized.filter { snapshot.areas[$0.key] != nil }
    targets = next
    return changes
  }
}

enum DragBehavior: String, CaseIterable {
  case swap = "Swap tiles"
  case float = "Float window"
  case snapBack = "Snap back"

  func withOption(_ option: Bool) -> Self {
    guard option else { return self }
    return self == .float ? .swap : .float
  }
}

// Mouse points and WindowServer frames share a top-left origin. Compare a real
// frame change with the last plan so dragging text and files is harmless.
struct WindowDrag {
  let start: CGPoint
  let end: CGPoint
  let behavior: DragBehavior
  let resize: Bool
  var option = false
  var dragToMaximize = false

  // A terminal may stop a character cell short of the requested tile. Only
  // accept that mismatch when a real edge follows the pointer. Keep the
  // other edges at their targets so rounding cannot move another divider.
  func roundedResize(tile: CGRect, prior: CGRect, actual: CGRect) -> CGRect? {
    let cell: CGFloat = 24
    guard resize, prior.near(tile, tolerance: cell),
      prior.insetBy(dx: -8, dy: -8).contains(start)
    else { return nil }
    func follows(_ edge: CGFloat, _ moved: CGFloat, _ down: CGFloat, _ up: CGFloat) -> Bool {
      let shift = moved - edge
      let travel = up - down
      return abs(edge - down) <= 8 && abs(shift) > 2 && shift * travel > 0
        && abs(shift - travel) <= cell
    }
    var result = tile
    if abs(actual.width - prior.width) > 2 {
      if follows(prior.minX, actual.minX, start.x, end.x) {
        result.origin.x = actual.minX
        result.size.width = tile.maxX - actual.minX
      } else if follows(prior.maxX, actual.maxX, start.x, end.x) {
        result.size.width = actual.maxX - tile.minX
      }
    }
    if abs(actual.height - prior.height) > 2 {
      if follows(prior.minY, actual.minY, start.y, end.y) {
        result.origin.y = actual.minY
        result.size.height = tile.maxY - actual.minY
      } else if follows(prior.maxY, actual.maxY, start.y, end.y) {
        result.size.height = actual.maxY - tile.minY
      }
    }
    return result.near(tile, tolerance: 2) || result.isEmpty ? nil : result
  }

  func topZone(on board: BoardKey, in snapshot: TileSnapshot) -> CGRect? {
    guard dragToMaximize, !option, let screen = snapshot.displays[board.display],
      screen.contains(start), screen.contains(end)
    else { return nil }
    return CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: 12)
  }

  // Include the edge padding and a small band of the usable desktop. Stop at
  // the physical display boundary, even if a second screen touches this one.
  func edge(on board: BoardKey, in snapshot: TileSnapshot) -> (left: Bool, zone: CGRect)? {
    guard option, let area = snapshot.areas[board] else { return nil }
    let screen = snapshot.displays[board.display] ?? area.insetBy(dx: -40, dy: -40)
    guard screen.contains(end) else { return nil }
    let left = end.x < area.midX
    let x = left ? screen.minX : area.maxX - 32
    let maxX = left ? area.minX + 32 : screen.maxX
    let zone = CGRect(x: x, y: screen.minY, width: maxX - x, height: screen.height)
    return zone.contains(end) ? (left, zone) : nil
  }
}

struct DropTarget: Equatable {
  let frame: CGRect
  // For an edge drop the pointer may be in the screen margin, outside the tile.
  let zone: CGRect
}

extension TileEngine {
  // The hover preview and the final mouse-up use the same decision. Preview
  // computes the proposed board on a copy and never changes the live layout.
  private enum Drop {
    case maximize(TileWindow, DropTarget)
    case resize(TileWindow)
    case float(TileWindow)
    case rearrange(BoardKey, Board, DropTarget)
    case retile(TileWindow, Board, DropTarget)
  }

  private func drop(_ drag: WindowDrag, from before: TileSnapshot, to after: TileSnapshot) -> Drop?
  {
    let previous = before.byID
    if drag.option, let result = edgeDrop(drag, from: before, to: after, previous: previous) {
      return result
    }
    let candidates = after.windows.compactMap { w -> TileWindow? in
      guard w.visible, w.resizable, let tile = targets[w.id],
        let prior = previous[w.id], prior.ref == w.ref, prior.visible,
        prior.board == w.board, before.areas[w.board] == after.areas[w.board],
        !before.incomplete.contains(w.board), !after.incomplete.contains(w.board),
        !tile.near(w.frame, tolerance: 2), placement(w) == .tile
      else { return nil }
      if !prior.frame.near(tile),
        let adjusted = drag.roundedResize(tile: tile, prior: prior.frame, actual: w.frame)
      {
        var resized = w
        resized.frame = adjusted
        return resized
      }
      guard tile.insetBy(dx: -8, dy: -8).contains(drag.start) else { return nil }
      // WindowServer can report the pre-swap frame until the next scan.
      // Accept a rapid second drag only if the pointer motion accounts for
      // the new position relative to the tile we just requested.
      let translated = tile.offsetBy(dx: drag.end.x - drag.start.x, dy: drag.end.y - drag.start.y)
      return prior.frame.near(tile) || translated.near(w.frame, tolerance: 3) ? w : nil
    }
    guard candidates.count == 1, let w = candidates.first, let old = targets[w.id] else {
      return nil
    }
    let resized = abs(old.width - w.frame.width) > 2 || abs(old.height - w.frame.height) > 2
    if resized {
      return drag.resize && boards[w.board]?.fullWidth != true ? .resize(w) : nil
    }
    guard abs(drag.start.x - drag.end.x) > 2 || abs(drag.start.y - drag.end.y) > 2 else {
      return nil
    }
    if boards[w.board]?.fullWidth == true { return drag.behavior == .float ? .float(w) : nil }
    // Require a real window move, not a selection, border resize or a drag
    // across displays. Keep the original split tree intact for restoration.
    if let zone = drag.topZone(on: w.board, in: before),
      before.displays[w.board.display] == after.displays[w.board.display],
      let screen = before.displays[w.board.display], let area = before.areas[w.board],
      var board = boards[w.board], board.tileOrder.count > 1,
      old.contains(drag.start), drag.start.y - old.minY <= 64,
      after.focused == nil || after.focused == w.id
    {
      if maximized[w.board] == w.ref {
        if !zone.contains(drag.end), drag.end.y - drag.start.y >= 12,
          let slot = board.frames(display: screen, limits: limits)[w.id]
        {
          let y = max(zone.maxY, drag.start.y + 12)
          return .maximize(
            w,
            DropTarget(
              frame: slot,
              zone: CGRect(
                x: screen.minX, y: y, width: screen.width, height: screen.maxY - y)))
        }
        return nil
      }
      if zone.contains(drag.end), drag.start.y - drag.end.y >= 8 {
        return .maximize(w, DropTarget(frame: area, zone: zone))
      }
    }
    switch drag.behavior {
    case .snapBack: return nil
    case .float:
      return .float(w)
    case .swap:
      guard
        let other = after.windows.first(where: { candidate in
          candidate.board == w.board && candidate.id != w.id && candidate.visible
            && previous[candidate.id]?.ref == candidate.ref && placement(candidate) == .tile
            && targets[candidate.id]?.contains(drag.end) == true
        }), let frame = targets[other.id], var board = boards[w.board],
        board.tileOrder.contains(w.id), board.tileOrder.contains(other.id)
      else { return nil }
      if board.selectedLayout == .scroll, let display = after.displays[w.board.display] {
        board.swap(w.id, other.id, limits: limits)
        board.strip.select(Int(w.id))
        guard let slot = board.frames(display: display, limits: limits)[w.id] else { return nil }
        return .rearrange(w.board, board, DropTarget(frame: slot, zone: frame))
      }
      guard let oldTree = board.tree else { return nil }
      var zone = frame
      if layout(for: w.board, in: after) == .pinwheel, oldTree.trio?.tall == other.id {
        // Reserve the center for the existing swap gesture. The preview
        // expires immediately when the pointer crosses between thirds.
        let band = frame.height / 3
        zone = frame.insetBy(dx: 0, dy: band)
        if !zone.contains(drag.end) {
          let below = drag.end.y >= zone.maxY
          zone = frame.divided(atDistance: band, from: below ? .maxYEdge : .minYEdge).slice
          guard let slot = board.moveToStack(w.id, below: below, limits: limits) else { return nil }
          return .rearrange(w.board, board, DropTarget(frame: slot, zone: zone))
        }
      }
      board.swap(w.id, other.id, limits: limits)
      guard board.tree != oldTree,
        let slot = board.tree?.frames(board.area, limits: limits, gap: gap)[w.id]
      else { return nil }
      return .rearrange(w.board, board, DropTarget(frame: slot, zone: zone))
    }
  }

  // Try the ordinary layout with the floater reinserted, then exchange it
  // with the slot next to the pointer. This preserves the desktop's other
  // dividers, including custom sizes and the order of Pinwheel's four corners.
  private func edgeDrop(
    _ drag: WindowDrag, from before: TileSnapshot, to after: TileSnapshot,
    previous: [ID: TileWindow]
  ) -> Drop? {
    guard abs(drag.start.x - drag.end.x) > 2 || abs(drag.start.y - drag.end.y) > 2 else {
      return nil
    }
    let moved = after.windows.filter { w in
      guard w.visible, w.resizable, layout(for: w.board, in: after) != .float,
        placement(w) == .float, let prior = previous[w.id],
        prior.visible, prior.ref == w.ref, prior.board == w.board, prior.frame.contains(drag.start),
        before.areas[w.board] == after.areas[w.board],
        !before.incomplete.contains(w.board), !after.incomplete.contains(w.board),
        abs(prior.frame.minX - w.frame.minX) > 2 || abs(prior.frame.minY - w.frame.minY) > 2
      else { return false }
      // macOS may resize a window when the mouse reaches an edge. Accept
      // that only for a title-bar grab, never for an Option-resize handle.
      if abs(prior.frame.width - w.frame.width) > 2 || abs(prior.frame.height - w.frame.height) > 2
      {
        return prior.frame.insetBy(dx: 6, dy: 3).contains(drag.start)
          && drag.start.y < prior.frame.minY + 64
      }
      return true
    }
    guard moved.count == 1, let w = moved.first, let prior = previous[w.id],
      let area = after.areas[w.board], let edge = drag.edge(on: w.board, in: after)
    else { return nil }
    let ids = after.windows.filter {
      $0.board == w.board && ($0.id == w.id || placement($0) == .tile)
    }
    .map(\.id).sorted()
    var board = boards[w.board] ?? Board()
    board.fullWidth = layout(for: w.board, in: after) == .scroll && scrollStyle == .fullWidth
    board.update(
      ids, in: area, existing: Set(after.owners.keys), limits: limits,
      layout: layout(for: w.board, in: after), gap: gap, primaryPanes: primaryPanes,
      pinwheelDirection: pinwheelDirection)
    if board.selectedLayout == .scroll, let display = after.displays[w.board.display] {
      board.strip.placeAtEdge(Int(w.id), left: edge.left)
      board.focus = w.id
      guard let frame = board.frames(display: display, limits: limits)[w.id] else { return nil }
      return .retile(prior, board, DropTarget(frame: frame, zone: edge.zone))
    }
    guard let tree = board.tree, Set(tree.ids) == Set(ids) else { return nil }
    let frames = tree.frames(area, limits: limits, gap: gap)
    let column = frames.filter { _, rect in
      edge.left ? rect.minX == area.minX : rect.maxX == area.maxX
    }.sorted { $0.value.minY < $1.value.minY }
    for (index, slot) in column.enumerated() {
      let top = index == 0 ? edge.zone.minY : slot.value.minY - gap / 2
      let bottom = index == column.count - 1 ? edge.zone.maxY : slot.value.maxY + gap / 2
      let zone = CGRect(x: edge.zone.minX, y: top, width: edge.zone.width, height: bottom - top)
      guard zone.contains(drag.end) else { continue }
      if slot.key != w.id {
        board.swap(w.id, slot.key, limits: limits)
        guard board.tree != tree else { return nil }
      }
      guard let frame = board.tree?.frames(area, limits: limits, gap: gap)[w.id] else { return nil }
      return .retile(prior, board, DropTarget(frame: frame, zone: zone))
    }
    return nil
  }

  func dropTarget(_ drag: WindowDrag, from before: TileSnapshot, to after: TileSnapshot)
    -> DropTarget?
  {
    switch drop(drag, from: before, to: after) {
    case .maximize(_, let target), .rearrange(_, _, let target), .retile(_, _, let target):
      return target
    default: return nil
    }
  }

  @discardableResult
  mutating func finishDrag(_ drag: WindowDrag, from before: TileSnapshot, to after: TileSnapshot)
    -> Bool
  {
    guard let change = drop(drag, from: before, to: after) else { return false }
    let boardKey: BoardKey
    switch change {
    case .maximize(let w, _): boardKey = w.board
    case .resize(let w), .float(let w), .retile(let w, _, _): boardKey = w.board
    case .rearrange(let key, _, _): boardKey = key
    }
    let previous = savedLayout(boardKey, in: before)
    switch change {
    case .maximize(let w, _): return edit(.maximize, on: w, in: before) == nil
    case .resize(let w):
      resize(w)
      if boards[boardKey]?.tree == previous?.board.tree
        && boards[boardKey]?.strip == previous?.board.strip
      {
        return false
      }
    case .float(let w):
      manual[w.id] = .float
      // A drag expresses a new location. Don't restore the old floating frame.
      restore[w.id] = nil
      returning[w.id] = nil
    case .rearrange(let key, let board, _):
      boards[key] = board
    case .retile(let prior, let board, _):
      manual[prior.id] = .tile
      restore[prior.id] = prior.frame
      returning[prior.id] = nil
      boards[prior.board] = board
    }
    maximized[boardKey] = nil
    undo[boardKey] = previous
    return true
  }
}
