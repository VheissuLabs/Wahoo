import Foundation

func checkPrimaryLayouts() {
  let space = BoardKey(display: "wide", space: 80)
  let screen = CGRect(x: -2608, y: 30, width: 2547, height: 1627)
  let modes: [TileLayout] = [.tall, .wide, .centered]
  // Deliberately unlike the window ID sort order at launch.
  let ids: [ID] = [600, 500, 650, 200, 700, 140, 150, 901, 230, 300]
  func scene(_ order: [ID], frames: [ID: CGRect] = [:]) -> TileSnapshot {
    let windows = order.map { window($0, "Terminal", space, frames[$0] ?? screen) }
    return TileSnapshot(
      areas: [space: screen], windows: windows,
      owners: Dictionary(uniqueKeysWithValues: windows.map { ($0.id, $0.pid) }),
      focused: order.last, numbers: [80: 2])
  }

  for mode in modes {
    for position in mode.positions {
      for percent in [30, 51, 70] {
        for gap: CGFloat in [0, 8, 39] {
          let pane = PrimaryPane(position: position, percent: percent)
          let axis = pane.axis
          let cross = axis.opposite
          var engine = TileEngine(
            layout: .pinwheel, gap: gap, desktopLayouts: [2: mode],
            primaryPanes: [mode: pane])
          for count in 1...ids.count {
            let order = Array(ids.prefix(count))
            _ = engine.arrange(scene(order))
            let frames = engine.targets
            precondition(frames.count == count)
            let main = frames[ids[0]]!
            let centered = position == .center && count > 2
            let span = axis.length(screen.size) - gap * (centered ? 2 : 1)
            let expected = (span * CGFloat(percent) / 100).rounded()
            precondition(cross.length(main.size) == cross.length(screen.size))
            if count == 1 {
              precondition(main == screen)
              continue
            }
            precondition(
              axis.length(main.size) == expected,
              "\(mode) \(position) \(percent) \(count) \(frames)")
            if centered {
              precondition(abs(main.midX - screen.midX) <= 0.5)
            } else if position == .bottom || position == .right {
              precondition(axis.high(main) == axis.high(screen))
            } else {
              precondition(axis.low(main) == axis.low(screen))
            }
            var stacks = [[CGRect](), [CGRect]()]
            for (slot, id) in order.dropFirst().enumerated() {
              let frame = frames[id]!
              let before = position == .right || position == .bottom || (centered && slot % 2 == 0)
              if before {
                precondition(
                  axis.low(frame) == axis.low(screen) && axis.high(frame) + gap == axis.low(main))
              } else {
                precondition(
                  axis.high(frame) == axis.high(screen) && axis.low(frame) == axis.high(main) + gap)
              }
              stacks[before ? 0 : 1].append(frame)
            }
            for stack in stacks where !stack.isEmpty {
              let sizes = stack.map { cross.length($0.size) }
              precondition(sizes.max()! - sizes.min()! <= 1)
              precondition(cross.low(stack.first!) == cross.low(screen))
              precondition(cross.high(stack.last!) == cross.high(screen))
              for (first, next) in zip(stack, stack.dropFirst()) {
                precondition(cross.high(first) + gap == cross.low(next))
              }
            }
            let reordered = scene(order.reversed(), frames: frames)
            precondition(engine.arrange(reordered).isEmpty && engine.targets == frames)
            var restart = TileEngine(layout: mode, gap: gap, primaryPanes: [mode: pane])
            precondition(restart.arrange(reordered).isEmpty && restart.targets == frames)
          }
          // Remove the primary, then close the last secondary and return to a pair.
          let pair = [ids[1], ids[2]]
          _ = engine.arrange(scene(pair))
          let wanted = pane.tree(pair, in: screen, gap: gap)!.frames(screen, gap: gap)
          precondition(engine.targets == wanted, "Wrong pair after closing the primary in \(mode)")
        }
      }
    }
  }
  print("Primary layouts, sides, 30–70% shares, gap math, focus, 1–10 arrivals and restart passed")

  // Previewing a layout explicitly should keep the recovered order but use
  // the requested share, even on an already tiled desktop.
  for mode in modes {
    for side in mode.positions {
      let order = Array(ids.prefix(2))
      let old = PrimaryPane(position: side, percent: 50)
      let frames = old.tree(order, in: screen, gap: 8)!.frames(screen)
      let choice = PrimaryPane(position: side, percent: 63)
      var preview = TileEngine(layout: mode, primaryPanes: [mode: choice], recoverPaneSizes: false)
      _ = preview.arrange(scene(order, frames: frames))
      precondition(preview.targets == choice.tree(order, in: screen, gap: 8)!.frames(screen))
    }
  }
  print("Explicit primary layout overrides retain tile order and apply configured shares")

  // Small displays can fit two shorter stacks where a single stack would
  // cause Wahoo to give up the primary altogether.
  for mode in modes {
    for side in mode.positions {
      let pane = PrimaryPane(position: side, percent: 50)
      let area = CGRect(x: 0, y: 40, width: 1440, height: mode == .centered ? 460 : 720)
      let order = ids.sorted()
      var dense = scene(order)
      dense.areas = [space: area]
      var engine = TileEngine(layout: mode, primaryPanes: [mode: pane])
      _ = engine.arrange(dense)
      let frames = engine.targets
      precondition(frames.count == 10 && engine.boards[space]?.primaryID == order[0])
      let main = frames[order[0]]!
      let gaps = mode == .centered ? 2 : 1
      precondition(
        pane.axis.length(main.size) == (pane.axis.length(area.size) - CGFloat(gaps) * defaultGap)
          / 2)
      precondition(pane.axis.opposite.length(main.size) == pane.axis.opposite.length(area.size))
      for (id, frame) in frames {
        precondition(
          area.contains(frame) && frame.width >= minimumTile.width
            && frame.height >= minimumTile.height)
        precondition(!frames.contains { $0.key != id && $0.value.intersects(frame) })
      }
      var current = scene(order, frames: frames)
      current.areas = dense.areas
      var restart = TileEngine(layout: mode, primaryPanes: [mode: pane])
      precondition(restart.arrange(current).isEmpty && restart.targets == frames)
      let chosen = current.windows[7]
      precondition(engine.edit(.makePrimary, on: chosen, in: current) == nil)
      _ = engine.arrange(current)
      var promoted = frames
      promoted[order[0]] = frames[chosen.id]
      promoted[chosen.id] = main
      precondition(engine.targets == promoted && engine.boards[space]?.primaryID == chosen.id)
      precondition(engine.edit(.makePrimary, on: chosen, in: current) == nil)
      precondition(engine.edit(.undo, on: chosen, in: current) == nil)
      _ = engine.arrange(current)
      precondition(engine.targets == frames && engine.boards[space]?.primaryID == order[0])
    }
  }
  print("Crowded desktops, compact stacks, restart, make primary, repeat and undo passed")

  // A live preference edit should only invalidate a desktop that actually
  // uses the modified pane. A layout override also survives a default change.
  do {
    let other = BoardKey(display: space.display, space: 81)
    var desktops = scene([10, 11, 12])
    desktops.areas[other] = screen
    desktops.numbers[other.space] = 3
    for id: ID in [13, 14, 15] {
      let w = window(id, "Terminal", other, screen)
      desktops.windows.append(w)
      desktops.owners[id] = w.pid
    }
    var engine = TileEngine(layout: .pinwheel, desktopLayouts: [2: .tall])
    _ = engine.arrange(desktops)
    let a = desktops.windows[1]
    let b = desktops.windows[3]
    precondition(engine.edit(.makePrimary, on: b, in: desktops) != nil && !engine.canUndo(other))
    for w in [a, b] {
      precondition(engine.edit(.maximize, on: w, in: desktops) == nil)
    }
    desktops.focused = nil
    _ = engine.arrange(desktops)
    precondition(engine.maximized.count == 2)
    var reversed = engine
    reversed.select(.pinwheel, pinwheelDirection: .mirrored)
    _ = reversed.arrange(desktops)
    precondition(reversed.maximized[other] == nil && !reversed.canUndo(other))
    precondition(reversed.targets[15]?.minX == reversed.targets[14]?.minX)
    precondition(reversed.targets[13]?.height == screen.height)
    precondition(reversed.canUndo(space) && reversed.maximized[space] == a.ref)
    for id: ID in [10, 11, 12] { precondition(reversed.targets[id] == engine.targets[id]) }
    let right = PrimaryPane(position: .right, percent: 65)
    engine.select(.pinwheel, primaryPanes: [.tall: right])
    _ = engine.arrange(desktops)
    precondition(engine.targets[10]?.maxX == screen.maxX && engine.targets[11] != screen)
    precondition(!engine.canUndo(space) && engine.maximized[space] == nil)
    precondition(
      engine.canUndo(other) && engine.maximized[other] == b.ref && engine.targets[b.id] == screen)
    let first = engine.targets[10]
    engine.select(.wide)
    _ = engine.arrange(desktops)
    precondition(engine.targets[10] == first && engine.targets[13]?.width == screen.width)
    precondition(
      engine.boards[space]?.selectedLayout == .tall && engine.boards[other]?.selectedLayout == .wide
    )
    engine.toggle(a)
    _ = engine.arrange(desktops)
    precondition(engine.edit(.makePrimary, on: a, in: desktops) != nil)
  }
  print("Desktop overrides, live pane changes, isolated undo, maximize and floating guards passed")

  for mode in modes {
    let order = Array(ids.prefix(5)).sorted()
    var engine = TileEngine(layout: mode)
    _ = engine.arrange(scene(order))
    let first = engine.targets
    let snapshot = scene(order, frames: first)
    let primary = snapshot.windows[0]
    let swap = snapshot.windows[1]
    engine.swap(primary, with: swap.id)
    _ = engine.arrange(snapshot)
    precondition(engine.targets[primary.id] == first[swap.id])
    precondition(engine.targets[swap.id] == first[primary.id])
    let swapped = engine.targets
    let swappedScene = scene(order, frames: swapped)
    let active = swappedScene.byID[swap.id]!
    let resize: LayoutAction = .resize(mode == .wide ? .taller : .wider)
    precondition(engine.edit(resize, on: active, in: swappedScene) == nil)
    _ = engine.arrange(swappedScene)
    let resized = engine.targets
    precondition(resized[active.id] != swapped[active.id])
    let updated = scene(order, frames: resized)
    precondition(engine.arrange(updated).isEmpty)
    var restart = TileEngine(layout: mode)
    precondition(restart.arrange(updated).isEmpty && restart.targets == resized)
    precondition(engine.edit(.undo, on: updated.byID[active.id]!, in: updated) == nil)
    _ = engine.arrange(updated)
    precondition(engine.targets == swapped)
    precondition(engine.edit(.maximize, on: active, in: swappedScene) == nil)
    var focused = swappedScene
    focused.focused = active.id
    _ = engine.arrange(focused)
    precondition(engine.targets[active.id] == screen)
    _ = engine.arrange(swappedScene)
    precondition(engine.targets == swapped)
    engine.toggle(active)
    _ = engine.arrange(swappedScene)
    precondition(engine.targets[active.id] == nil && engine.targets.count == 4)
    engine.toggle(active)
    _ = engine.arrange(swappedScene)
    precondition(engine.targets == swapped)
    var incomplete = scene(Array(order.dropLast()))
    incomplete.incomplete = [space]
    precondition(engine.arrange(incomplete).isEmpty)
    precondition(engine.targets[active.id] == swapped[active.id])
  }
  print("Primary swap, keyboard resize, undo, maximize, float, restore and incomplete Space passed")
}
