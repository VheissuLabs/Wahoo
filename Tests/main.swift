import CoreGraphics
import Foundation

let area = CGRect(x: 8, y: 8, width: 1208, height: 808)
let pair = Tree.update(nil, windows: [1, 2], focus: nil, in: area)!
let three = Tree.update(pair, windows: [1, 2, 3], focus: 2, in: area)!
let frames = three.frames(area)
precondition(frames[1] == CGRect(x: 8, y: 8, width: 600, height: 808))
precondition(frames[3] == CGRect(x: 616, y: 416, width: 600, height: 400))
precondition(three.prune([1, 3])?.frames(area)[3] == pair.frames(area)[2])
precondition(Tree.update(pair, windows: [2, 1, 3], focus: 1, in: area)?.ids == [1, 3, 2])
precondition(three.prune([]) == nil)
for name in ["Slack", "Discord", "Finder", "Microsoft Teams", "Messages"] {
  precondition(!floats(name, title: ""))
}
precondition(!floats("Zen", title: "Settings"))
precondition(!floats("Yab", title: "Preferences"))
precondition(floats("Terminal", title: "Preferences"))
precondition(floats("Terminal", title: "Terminal Settings"))
precondition(floats("Terminal", title: "Terminal Preferences"))
precondition(!floats("Editor", title: "Settings.swift"))
precondition(!floats("Terminal", title: "vim Preferences.json"))
precondition(!floats("Slack", title: "Settings", isBrowser: true))
do {
  func rex(_ title: String) -> WindowName {
    WindowName(app: "Rex", bundle: "com.superlogical.rex", title: title)
  }
  var rules = Rules()
  for pane in ["General", "Server"] {
    rules.set(.float, for: rex("Settings - " + pane), byTitle: true)
  }
  let terminal = rex("Settings - Terminal")
  precondition(rules.placement(for: terminal) == .float)
  precondition(rules.placement(for: rex("Settings - General")) == .float)
  precondition(rules.placement(for: rex("Rex Client")) == .tile)
  precondition(rules.placement(for: rex("Client - Settings - Terminal")) == .tile)
  let unrelated = WindowName(app: "Rex", bundle: "other.app", title: terminal.title)
  precondition(rules.placement(for: unrelated) == .tile)
  rules.set(.tile, for: terminal, byTitle: true)
  precondition(rules.placement(for: terminal) == .tile)
  precondition(rules.placement(for: rex("Settings - Editor")) == .float)
  rules.set(.tile, for: rex("Rex Client"), byTitle: false)
  precondition(rules.placement(for: rex("Settings - Editor")) == .tile)
  precondition(rules.placement(for: rex("Settings - Server")) == .float)
}
do {
  func name(_ title: String) -> WindowName {
    WindowName(app: "Editor", bundle: "editor", title: title)
  }
  func pattern(_ text: String, _ value: Placement = .float) -> PlacementRule {
    PlacementRule(app: "Editor", key: "editor", title: nil, placement: value, titlePattern: text)
  }
  let broad = pattern("Settings*")
  let specific = pattern("Settings - *", .tile)
  precondition(broad.matches(name("Settings")))
  precondition(!broad.matches(name("settings")))
  precondition(!broad.matches(name("App Settings")))
  precondition(!broad.matches(WindowName(app: "Editor", bundle: "other", title: "Settings")))
  precondition(pattern("*.[a]?").matches(name("file.[a]?")))
  precondition(!pattern("*.[a]?").matches(name("file.aa")))
  precondition(pattern("A*🔥**C*Z").matches(name("A🔥C and Z")))
  precondition(!pattern("A*🔥*C*Z").matches(name("AC🔥Z")))
  precondition(!pattern("abc*bc").matches(name("abc")))
  let general = name("Settings - General")
  for order in [[broad, specific], [specific, broad]] {
    var rules = Rules()
    rules.set(.tile, for: general, byTitle: false)
    for entry in order { rules.update(entry) }
    precondition(rules.placement(for: general) == .tile)
    precondition(rules.placement(for: name("Settings Panel")) == .float)
    rules.set(.float, for: name("Settings - *"), byTitle: true)
    precondition(rules.placement(for: name("Settings - *")) == .float)
    precondition(rules.placement(for: general) == .tile)
    rules.set(.float, for: general, byTitle: true)
    precondition(rules.placement(for: general) == .float)
    rules.set(nil, for: general, byTitle: true)
    rules.update(specific, remove: true)
    precondition(rules.placement(for: general) == .float)
    rules.update(broad, remove: true)
    precondition(rules.placement(for: general) == .tile)
  }
}
print("App-scoped wildcard, exact title, overlap and fallback checks passed")
print("Layout and floating checks passed")
// Desktop 5 on this Mac had SkyLight ID 10, not 5.
let source = Desktop(id: 8, number: 3, display: 0, active: true)
let target = Desktop(id: 10, number: 5, display: 0, active: false)
let fullscreen = Desktop(id: 11, number: nil, display: 0, active: false)
let otherDisplay = Desktop(id: 13, number: 6, display: 1, active: true)
let spaces = [source, target, fullscreen, otherDisplay]
let primaryWindow = DesktopWindow(id: 179, spaces: [8], onscreen: true)
let sibling = DesktopWindow(id: 200, spaces: [10], onscreen: false)
let sticky = DesktopWindow(id: 101, spaces: [8, 10], onscreen: true)
func plan(_ windows: [DesktopWindow], _ dest: Desktop = target, pinned: Bool = false) -> MovePlan {
  planMove(windows, desktops: spaces, destination: dest, pinned: pinned)
}
precondition(plan([primaryWindow]) == .single(179))
precondition(plan([primaryWindow, sibling]) == .individual(179))
precondition(plan([sibling, primaryWindow]) == .individual(179))
precondition(
  plan([primaryWindow], otherDisplay) == .unavailable("Choose a desktop on this display"))
precondition(plan([primaryWindow], fullscreen) == .unavailable("Desktop unavailable"))
precondition(plan([primaryWindow], pinned: true) == .unavailable("App assigned in Dock"))
precondition(plan([sibling]) == .unavailable("No visible window"))
precondition(plan([]) == .unavailable("No visible window"))
precondition(plan([sticky]) == .unavailable("Window is fullscreen or on multiple Spaces"))
var assignments: [UInt64] = []
func record(_ id: UInt64) -> Int32 {
  assignments.append(id)
  return 0
}
precondition(
  relocateSingleWindow(
    target.id, assign: record,
    arrived: {
      precondition(assignments == [10, 0])
      return true
    }) == nil)
assignments.removeAll()
precondition(relocateSingleWindow(0, assign: record, arrived: { false }) == "Desktop unavailable")
precondition(assignments.isEmpty)
precondition(
  relocateSingleWindow(
    10,
    assign: { sid in
      assignments.append(sid)
      return 3
    }, arrived: { false }) == "Move failed (3)")
precondition(assignments == [10])
assignments.removeAll()
precondition(
  relocateSingleWindow(
    10,
    assign: { sid in
      assignments.append(sid)
      return assignments.count == 2 ? 1 : 0
    }, arrived: { true }) == nil)
precondition(assignments == [10, 0, 0])
precondition(
  relocateSingleWindow(10, assign: { $0 == 0 ? 1 : 0 }, arrived: { true })
    == "Could not release app assignment")
print("Native Space selection and assignment cleanup checks passed")

let macArea = CGRect(x: 8, y: 48, width: 2040, height: 1273)
let left = CGRect(x: 8, y: 48, width: 1016, height: 1273)
let right = CGRect(x: 1032, y: 48, width: 1016, height: 1273)
let desktop4 = BoardKey(display: "main", space: 9)
let desktop3 = BoardKey(display: "main", space: 8)
let picture = BoardKey(display: "other", space: 18)
func window(
  _ id: ID, _ app: String, _ board: BoardKey, _ rect: CGRect, title: String = "",
  resize: Bool = true, pid: Int32? = nil, isBrowser: Bool = false
) -> TileWindow {
  TileWindow(
    id: id, pid: pid ?? Int32(id),
    name: WindowName(app: app, bundle: "app.\(app)", title: title, isBrowser: isBrowser),
    board: board, frame: rect, resizable: resize, visible: board != desktop4)
}
func snapshot(_ list: [TileWindow], _ focus: ID? = nil, missing: [ID: Int32] = [:]) -> TileSnapshot
{
  TileSnapshot(
    areas: [desktop4: macArea, desktop3: macArea, picture: area], windows: list,
    owners: Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0.pid) }).merging(missing) {
      x, _ in x
    }, focused: focus)
}
let editor = window(363, "Editor", desktop4, left)
let browser4 = window(179, "Browser", desktop4, right)
let browser3 = window(179, "Browser", desktop3, right)
let slack = window(
  68, "Slack", desktop3, CGRect(x: 15, y: 210, width: 650, height: 750), title: "Settings")
let mail = window(71, "Mail", picture, area)
let dialog = window(98, "Terminal", desktop4, right, resize: false)
let before = snapshot([editor, browser4, slack, mail, dialog])
do {
  let desktop2 = BoardKey(display: "main", space: 7)
  let original = CGRect(x: 55, y: 110, width: 720, height: 510)
  let free = window(201, "Free", desktop2, original)
  let standard = window(202, "Standard", desktop3, original)
  var scene = snapshot([free, standard, editor, browser4], free.id)
  scene.areas = [desktop2: macArea, desktop3: macArea, desktop4: macArea]
  scene.numbers = [desktop2.space: 2, desktop3.space: 3, desktop4.space: 4]
  scene.displays = ["main": CGRect(x: 0, y: 0, width: 2056, height: 1340)]
  let overrides: [Int: TileLayout] = [2: .float, 3: .pinwheel, 4: .scroll]
  var engine = TileEngine(layout: .wide, desktopLayouts: overrides)
  precondition(engine.arrange(scene)[free.id] == nil && engine.targets[free.id] == nil)
  precondition(engine.placement(free) == .float && engine.targets[standard.id] == macArea)
  precondition(engine.boards[desktop4]?.selectedLayout == .scroll)
  precondition(engine.edit(.toggle, on: free, in: scene) != nil)
  let moved = original.offsetBy(dx: 90, dy: 20)
  scene.windows[0].frame = moved
  precondition(engine.arrange(scene)[free.id] == nil)
  engine.select(.tall, desktopLayouts: [:])
  precondition(engine.arrange(scene)[free.id] == macArea)
  scene.windows[0].frame = macArea
  engine.select(.wide, desktopLayouts: overrides)
  precondition(engine.arrange(scene)[free.id] == moved)
  scene.windows[0].frame = moved
  precondition(engine.arrange(scene)[free.id] == nil)
  scene.numbers = [desktop2.space: 3, desktop3.space: 2, desktop4.space: 4]
  _ = engine.arrange(scene)
  precondition(engine.targets[free.id] == macArea && engine.targets[standard.id] == nil)
  print("Float, Pinwheel and Scroll coexist and follow desktop numbering")
}
do {
  let first = (1...4).map { window(ID($0), "Editor", desktop3, macArea) }
  let second = (5...8).map { window(ID($0), "Browser", desktop4, macArea) }
  var mixed = snapshot(first + second, 1)
  mixed.numbers = [desktop3.space: 3, desktop4.space: 4]
  var tiled = TileEngine(layout: .pinwheel, desktopLayouts: [4: .dwindle])
  _ = tiled.arrange(mixed)
  precondition(tiled.targets.count == 8 && tiled.targets[5] == left)
  precondition(tiled.targets[1]!.height < left.height)
  var wide = first[0]
  wide.frame = tiled.targets[1]!
  wide.frame.size.width += 121
  tiled.resize(wide)
  _ = tiled.arrange(mixed)
  let changed = tiled.boards[desktop3]!.tree!
  let resized = tiled.targets[1]
  precondition(resized == wide.frame)
  tiled.select(.pinwheel, desktopLayouts: [:])
  _ = tiled.arrange(mixed)
  precondition(tiled.targets[5]!.height < left.height)
  precondition(tiled.boards[desktop3]?.tree == changed && tiled.targets[1] == resized)
  tiled.select(.dwindle, desktopLayouts: [3: .pinwheel])
  _ = tiled.arrange(mixed)
  precondition(tiled.targets[5] == left && tiled.targets[1] == resized)
  mixed.windows.removeAll { $0.id == 4 }
  mixed.owners[4] = nil
  _ = tiled.arrange(mixed)
  precondition(tiled.stack(first[2], left: true))
  _ = tiled.arrange(mixed)
  precondition(tiled.targets[3]!.minX == left.minX && tiled.targets[2]!.height == left.height)
  // Preferences follow desktop numbers if Mission Control changes the order.
  mixed.numbers = [desktop3.space: 4, desktop4.space: 3]
  _ = tiled.arrange(mixed)
  precondition(!tiled.stack(first[2], left: true) && tiled.targets[5]!.height < left.height)
  print(
    "Mixed desktop layouts, divider preservation, corner actions and desktop renumbering passed")
}
precondition(before.windowsWithNeighbors.isEmpty)
precondition(
  snapshot([browser3, slack, mail, editor]).windowsWithNeighbors == [browser3.ref, slack.ref])
var hiddenChat = slack
hiddenChat.visible = false
precondition(snapshot([browser3, hiddenChat, mail, editor]).windowsWithNeighbors.isEmpty)
print(
  "Focus outline visibility for one window, floating windows, hidden windows and separate Spaces passed"
)
var layout = TileEngine()
precondition(layout.arrange(before).isEmpty)
precondition(layout.targets[363] == left && layout.targets[179] == right)
precondition(
  layout.arrange(snapshot([browser3, editor, slack, mail, dialog], 179)) == [
    363: macArea, 179: macArea,
  ])
precondition(layout.arrange(before).isEmpty)
precondition(layout.targets[363] == left && layout.targets[179] == right)
precondition(
  layout.arrange(snapshot([editor, slack, mail], nil, missing: [179: 179])) == [363: macArea])
precondition(layout.arrange(before).isEmpty)
var partial = snapshot([editor, browser3, mail])
partial.incomplete.insert(desktop4)
precondition(layout.arrange(partial) == [179: macArea])
precondition(layout.targets[179] == macArea)
precondition(layout.arrange(before).isEmpty)
precondition(layout.targets[68] == nil && layout.targets[98] == nil)
let reconstructed = Tree.recover([363: left, 179: right])
precondition(reconstructed?.prune([363])?.frames(macArea) == [363: macArea])
precondition(reconstructed?.prune([179])?.frames(macArea) == [179: macArea])
precondition(Tree.recover([1: left, 2: macArea]) == nil)
precondition(Tree.recover(frames)?.frames(area) == frames)
precondition(Tree.recover(frames)?.prune([1, 3])?.frames(area)[3] == pair.frames(area)[2])
print("Inactive Desktop 4 reflow, partial inventory, restoration and floating regressions passed")

var boardLayout = TileEngine()
let a = window(10, "A", desktop3, left)
let b = window(20, "B", desktop3, right)
let c = window(30, "C", desktop3, left)
let two = snapshot([a, b, slack], 10)
do {
  // Switching tabs changes only the title. Neither window should move, even
  // if the current Space is inactive or the title is exactly "Settings".
  for mode in TileLayout.tilingLayouts {
    for board in [desktop3, desktop4] {
      var engine = TileEngine(layout: mode)
      func tab(_ title: String, _ frame: CGRect) -> TileWindow {
        window(10, "Browser", board, frame, title: title, isBrowser: true)
      }
      var peer = window(20, "Terminal", board, right)
      _ = engine.arrange(snapshot([tab("Home", left), peer]))
      let split = engine.targets
      precondition(split.count == 2 && !split[10]!.intersects(split[20]!))
      peer.frame = split[20]!
      for title in ["Settings — Example", "Account Preferences", "Settings", "Preferences", "Home"]
      {
        let current = tab(title, split[10]!)
        let scene = snapshot([current, peer], current.visible ? current.id : nil)
        precondition(engine.arrange(scene).isEmpty && engine.targets == split)
      }
      let settings = tab("Settings", split[10]!)
      engine.rules.set(.tile, for: settings.name, byTitle: false)
      engine.rules.set(.float, for: settings.name, byTitle: true)
      precondition(engine.placement(settings) == .float)
      precondition(engine.placement(tab("Other", left)) == .tile)
      engine.toggle(settings)
      precondition(engine.placement(settings) == .tile)
      let saved = engine.rules.rule(for: settings.name, byTitle: true)!
      engine.setRules(engine.rules, windows: [settings, peer], affected: saved)
      precondition(engine.placement(settings) == .float)
      precondition(engine.placement(tab("Other", left)) == .tile)
    }
  }
  print("Tab changes, native panel titles and explicit placement rules passed in every layout")
}
precondition(boardLayout.arrange(two).isEmpty)
let extra = boardLayout.arrange(snapshot([c, b, slack, a], 30))
precondition(extra[30]?.minX == 8 && extra[30]!.minY > 48)
precondition(boardLayout.targets[20] == right)
precondition(boardLayout.arrange(two).isEmpty)
precondition(boardLayout.neighbour(a, direction: .right, windows: two.windows, swap: true) == 20)
precondition(boardLayout.neighbour(b, direction: .left, windows: two.windows, swap: false) == 10)
precondition(
  boardLayout.neighbour(slack, direction: .left, windows: two.windows, swap: true) == nil)
boardLayout.swap(a, with: 20)
precondition(boardLayout.arrange(two) == [10: right, 20: left])
boardLayout.swap(a, with: 20)
_ = boardLayout.arrange(two)
var narrow = a
narrow.frame.size.width = 735
boardLayout.resize(narrow)
let adjusted = boardLayout.arrange(snapshot([narrow, b], 10))
precondition(adjusted[20]!.minX == 751 && adjusted[20]!.width == 1297)
boardLayout.learnMinimum(
  10, actual: CGRect(x: 8, y: 48, width: 920, height: 1273), requested: narrow.frame)
_ = boardLayout.arrange(two)
precondition(boardLayout.targets[10]!.width == 920)
boardLayout.toggle(a)
precondition(boardLayout.arrange(two)[20] == macArea)
precondition(boardLayout.targets[10] == nil)
boardLayout.toggle(a)
_ = boardLayout.arrange(two)
precondition(boardLayout.targets[10]!.width == 920)
boardLayout.toggle(slack)
_ = boardLayout.arrange(two)
var boxed = slack
boxed.frame = boardLayout.targets[68]!
boardLayout.toggle(boxed)
precondition(boardLayout.arrange(snapshot([a, b, boxed]))[68] == slack.frame)
precondition(boardLayout.arrange(two)[68] == nil)
boardLayout.toggle(a)
_ = boardLayout.arrange(two)
_ = boardLayout.arrange(snapshot([window(10, "New", desktop3, left, pid: 500), b]))
precondition(boardLayout.targets[10] == right)
precondition(boardLayout.limits[10] == nil)
print("Dwindle focus, swap, divider resize, minimum size, temporary floats and ID reuse passed")

do {
  var fit = TileEngine(layout: .pinwheel)
  _ = fit.arrange(two)
  let forced = CGRect(
    x: right.minX - 124, y: right.minY, width: right.width + 124, height: right.height)
  fit.learnMinimum(b.id, actual: forced.offsetBy(dx: -38, dy: 0), requested: right, in: macArea)
  precondition(fit.limits[b.id] == nil)
  fit.learnMinimum(b.id, actual: forced, requested: right, in: macArea)
  _ = fit.arrange(two)
  precondition(fit.targets[b.id] == forced && fit.targets[a.id]!.maxX + defaultGap == forced.minX)
  var handSized = b
  handSized.frame = right
  fit.resize(handSized)
  _ = fit.arrange(two)
  precondition(fit.targets[b.id] == right)
  let bottom = CGRect(x: right.minX, y: right.maxY - 410, width: right.width, height: 410)
  let taller = CGRect(x: bottom.minX, y: bottom.minY - 90, width: bottom.width, height: 500)
  fit.learnMinimum(c.id, actual: taller, requested: bottom, in: macArea)
  precondition(fit.limits[c.id]?.height == 500)
  // An app too wide for a two-column split can still fit above its neighbor.
  fit.learnMinimum(
    a.id, actual: CGRect(x: left.minX, y: left.minY, width: 1200, height: left.height),
    requested: left, in: macArea)
  _ = fit.arrange(two)
  precondition(
    fit.targets[a.id]!.width == macArea.width && fit.targets[b.id]!.width == macArea.width)
  precondition(!fit.targets[a.id]!.intersects(fit.targets[b.id]!))
  print("Trailing-edge app minima, stale geometry, relaxed limits and alternate split passed")
}

// A window can retain a few points of its old size when padding changes.
// Treating an impossible size as a minimum would strand it behind the next tile.
for layout in TileLayout.tilingLayouts {
  for extra in [
    CGSize(width: 13, height: 0), CGSize(width: 0, height: 13),
    CGSize(width: 13, height: 13),
  ] {
    let work = CGRect(x: 12, y: 34, width: 3176, height: 1754)
    var enlarged = work
    enlarged.size.width += extra.width
    enlarged.size.height += extra.height
    let first = window(1, "Editor", desktop4, enlarged)
    let second = window(2, "Console", desktop4, work)
    var state = snapshot([first])
    state.areas[desktop4] = work
    var tiles = TileEngine(layout: layout, gap: 10)
    _ = tiles.arrange(state)
    tiles.learnMinimum(first.id, actual: enlarged, requested: work, in: work)
    _ = tiles.arrange(state)
    precondition(tiles.limits[first.id] == nil && tiles.targets[first.id] == work)
    state.windows.append(second)
    state.owners[second.id] = second.pid
    _ = tiles.arrange(state)
    precondition(tiles.targets.count == 2)
    precondition(!tiles.targets[first.id]!.intersects(tiles.targets[second.id]!))
    precondition(tiles.targets[first.id]!.union(tiles.targets[second.id]!) == work)
  }
}
do {
  var engine = TileEngine(layout: .pinwheel)
  let huge = CGRect(x: 8, y: 48, width: 3050, height: 1800)
  let real = CGRect(x: 8, y: 48, width: 2500, height: 328)
  let request = CGRect(x: 8, y: 48, width: 1500, height: 250)
  engine.learnMinimum(a.id, actual: real, requested: request, in: huge)
  precondition(engine.limits[a.id] == real.size)
  _ = engine.arrange(two)
  precondition(engine.limits[a.id] == CGSize(width: minimumTile.width, height: real.height))
  precondition(engine.targets[a.id] == left && engine.targets[b.id] == right)
  var inactive = TileEngine(layout: .pinwheel)
  inactive.learnMinimum(
    a.id, actual: macArea, requested: left, in: macArea, backgroundSize: macArea.size)
  precondition(inactive.limits[a.id] == nil)
  var constrained = left
  constrained.size.width += 120
  inactive.learnMinimum(
    a.id, actual: constrained, requested: left, in: macArea, backgroundSize: macArea.size)
  precondition(inactive.limits[a.id]?.width == constrained.width)
}
print("Oversized edges, smaller work areas and subsequent splits passed in all layouts")

func checkRules() throws {
  let name = WindowName(
    app: "Slack", bundle: "com.tinyspeck.slackmacgap", title: "[One] · (a+b)* $1")
  let another = WindowName(app: "Slack", bundle: name.bundle, title: "Other")
  let copy = WindowName(app: "Other", bundle: "other", title: name.title)
  var prefs = Rules()
  precondition(prefs.placement(for: name) == .tile)
  prefs.set(.float, for: name, byTitle: false)
  precondition(prefs.placement(for: another) == .float)
  precondition(
    WindowName(app: "Equipo", bundle: "com.microsoft.teams2", title: "").defaultPlacement == .tile)
  prefs.set(.tile, for: name, byTitle: false)
  prefs.set(.float, for: name, byTitle: true)
  precondition(prefs.placement(for: name) == .float)
  precondition(prefs.placement(for: another) == .tile)
  precondition(prefs.placement(for: copy) == .tile)
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let file = directory.appendingPathComponent("test.json")
  defer { try? FileManager.default.removeItem(at: directory) }
  try prefs.save(to: file)
  var loaded = try Rules.load(from: file)
  precondition(loaded == prefs)
  let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
  precondition(mode == 0o600)
  loaded.remove(loaded.rule(for: name, byTitle: true)!)
  precondition(loaded.placement(for: name) == .tile)
  loaded.set(nil, for: name, byTitle: false)
  precondition(loaded.placement(for: name) == .tile && loaded.entries.isEmpty)
  try Data("broken".utf8).write(to: file)
  precondition((try? Rules.load(from: file)) == nil)
}
try checkRules()

do {
  func terminal(_ title: String, _ frame: CGRect) -> TileWindow {
    TileWindow(
      id: 10, pid: 10,
      name: WindowName(app: "Terminal", bundle: "com.apple.Terminal", title: title),
      board: desktop3, frame: frame, resizable: true, visible: true)
  }
  var engine = TileEngine(layout: .pinwheel)
  let original = terminal("work — -zsh — 139×43", left)
  engine.rules.set(.float, for: original.name, byTitle: false)
  engine.rules.set(.tile, for: original.name, byTitle: true)
  let tile = engine.arrange(snapshot([original], 10))[10]!
  let resized = terminal("work — -zsh — 211×80", tile)
  for _ in 0..<5 {
    precondition(engine.arrange(snapshot([resized], 10)).isEmpty)
    precondition(engine.placement(resized) == .tile)
  }
  precondition(engine.placement(terminal("other — -zsh — 211×80", tile)) == .float)
  precondition(engine.placement(terminal("work — -zsh — 211×80 notes", tile)) == .float)
  engine.rules.set(.float, for: resized.name, byTitle: true)
  precondition(engine.rules.entries.count == 2 && engine.placement(original) == .float)
  engine.rules.set(nil, for: original.name, byTitle: true)
  precondition(engine.rules.entries.count == 1)
  let editor = window(20, "Editor", desktop3, left, title: original.name.title)
  engine.rules.set(.float, for: editor.name, byTitle: true)
  precondition(
    engine.placement(window(20, "Editor", desktop3, tile, title: resized.name.title)) == .tile)
}
print("Terminal grid resize and exact-title rule priority passed")
print("Persistent app and exact-title rule checks passed")

for count in 1...24 {
  let ids = (1...count).map { ID($0) }
  for rect in [area, macArea, CGRect(x: -1024, y: -244, width: 960, height: 1420)] {
    let tree = Tree.update(nil, windows: ids, focus: nil, in: rect)!
    let tiles = tree.frames(rect)
    precondition(Set(tree.ids) == Set(tiles.keys))
    precondition(Tree.recover(tiles)?.frames(rect) == tiles)
    for (id, box) in tiles {
      precondition(box.width >= minimumTile.width && box.height >= minimumTile.height)
      precondition(rect.contains(box))
      precondition(!tiles.contains { $0.key != id && $0.value.intersects(box) })
    }
  }
}
print("Layout geometry and reconstruction checks passed")

// Pinwheel fills slots by arrival on this Space, even when the incoming window
// has an older ID, a floating app is focused, or z-order is different.
func checkPinwheel() {
  let one = window(40, "One", desktop3, area)
  let two = window(30, "Two", desktop3, area)
  let three = window(20, "Three", desktop3, area)
  let four = window(10, "Four", desktop3, area)
  let five = window(5, "Five", desktop3, area)
  var inherited = TileEngine(layout: .pinwheel)
  precondition(inherited.arrange(before).isEmpty)
  precondition(inherited.targets[editor.id] == left && inherited.targets[browser4.id] == right)
  precondition(Tree.pinwheel([40, 30, 20, 10])?.clockwiseOrder == [40, 30, 20, 10])
  var pinwheel = TileEngine(layout: .pinwheel)
  func feed(_ windows: [TileWindow], _ focus: ID? = nil, missing: [ID: Int32] = [:]) {
    var state = snapshot(windows + [slack, mail], focus, missing: missing)
    state.areas[desktop3] = area
    _ = pinwheel.arrange(state)
    precondition(pinwheel.targets[slack.id] == nil && pinwheel.targets[mail.id] == area)
  }
  let tl = CGRect(x: 8, y: 8, width: 600, height: 400)
  let tr = CGRect(x: 616, y: 8, width: 600, height: 400)
  let br = CGRect(x: 616, y: 416, width: 600, height: 400)
  let bl = CGRect(x: 8, y: 416, width: 600, height: 400)
  feed([one], one.id)
  precondition(pinwheel.targets[one.id] == area)
  feed([two, one], two.id)
  precondition(
    pinwheel.targets[one.id] == pair.frames(area)[1]
      && pinwheel.targets[two.id] == pair.frames(area)[2])
  feed([one, two], one.id)
  feed([three, one, two], three.id)
  precondition(
    pinwheel.targets[one.id] == pair.frames(area)[1] && pinwheel.targets[two.id] == tr
      && pinwheel.targets[three.id] == br)
  let all = [three, two, four, one]
  feed(all, four.id)
  let grid: [ID: CGRect] = [one.id: tl, two.id: tr, three.id: br, four.id: bl, mail.id: area]
  precondition(pinwheel.targets == grid)
  feed(all.reversed(), slack.id)
  precondition(pinwheel.targets == grid)
  feed([five] + all, five.id)
  precondition(pinwheel.targets[one.id]!.union(pinwheel.targets[five.id]!) == tl)
  precondition(
    pinwheel.targets[two.id] == tr && pinwheel.targets[three.id] == br
      && pinwheel.targets[four.id] == bl)
  feed(all)
  precondition(pinwheel.targets == grid)
  // Minimize / restore, a temporary float, then source reflow after a move.
  feed([one, two, three], one.id, missing: [four.id: four.pid])
  precondition(pinwheel.targets[one.id] == pair.frames(area)[1])
  feed(all, three.id)
  precondition(pinwheel.targets == grid)
  pinwheel.toggle(two)
  feed(all, one.id)
  precondition(
    pinwheel.targets[two.id] == nil && pinwheel.targets[three.id] == tr
      && pinwheel.targets[four.id] == br)
  pinwheel.toggle(two)
  feed(all)
  precondition(pinwheel.targets == grid)
  let away = window(four.id, "Four", desktop4, bl)
  feed([one, two, three, away])
  precondition(
    pinwheel.targets[four.id] == macArea && pinwheel.targets[one.id] == pair.frames(area)[1])
  feed(all)
  precondition(pinwheel.targets == grid)
  pinwheel.swap(three, with: four.id)
  feed(all, three.id)
  precondition(pinwheel.targets[three.id] == bl && pinwheel.targets[four.id] == br)
  pinwheel.swap(four, with: three.id)
  feed(all)
  precondition(pinwheel.targets == grid)
  var wider = one
  wider.frame = CGRect(x: 8, y: 8, width: 660, height: 400)
  pinwheel.resize(wider)
  feed(all)
  precondition(pinwheel.targets[four.id]!.width == 660 && pinwheel.targets[two.id]!.width == 540)
  pinwheel.select(.dwindle)
  feed(all)
  precondition(pinwheel.targets[one.id]?.height == area.height)
  pinwheel.select(.pinwheel)
  feed(all)
  precondition(pinwheel.targets == grid)
  // The ten-window preview makes two clockwise passes. The next two
  // windows split the upper-right tile inside each of the top corners.
  let ten = Tree.pinwheel(Array(ID(1)...ID(10)))!
  let frames = ten.frames(CGRect(x: 0, y: 0, width: 1600, height: 1000), gap: 0)
  let rows: [[ID]] = [[1, 5, 2, 6], [1, 9, 2, 10], [4, 8, 3, 7], [4, 8, 3, 7]]
  for (row, ids) in rows.enumerated() {
    for (column, id) in ids.enumerated() {
      let point = CGPoint(x: 200 + 400 * column, y: 125 + 250 * row)
      precondition(frames[id]?.contains(point) == true)
    }
  }
  // A narrow app may force an alternate axis. Never overlap its neighbours.
  for count in 1...18 {
    let ids = (1...count).map { ID($0) }
    let tree = Tree.pinwheel(ids)!
    let regions = tree.frames(macArea)
    precondition(regions.count == count)
    for (id, region) in regions {
      precondition(macArea.contains(region))
      precondition(!regions.contains { $0.key != id && $0.value.intersects(region) })
    }
  }
}
checkPinwheel()
print(
  "Clockwise Pinwheel 1–2 / 4–3, fifth split, focus, float, resize, swap, mode change and move checks passed"
)

func checkMirrored() {
  let order: [ID] = [40, 30, 20, 10]
  let list = order.map { window($0, "Editor", desktop3, area) }
  var engine = TileEngine(
    layout: .dwindle, desktopLayouts: [3: .pinwheel],
    pinwheelDirection: .mirrored)
  func feed(_ count: Int) -> TileSnapshot {
    var state = snapshot(Array(list.prefix(count).reversed()) + [slack, mail])
    state.numbers[desktop3.space] = 3
    state.areas[desktop3] = area
    _ = engine.arrange(state)
    precondition(engine.targets[slack.id] == nil && engine.targets[mail.id] == area)
    return state
  }
  let tl = CGRect(x: 8, y: 8, width: 600, height: 400)
  let tr = CGRect(x: 616, y: 8, width: 600, height: 400)
  let bl = CGRect(x: 8, y: 416, width: 600, height: 400)
  let br = CGRect(x: 616, y: 416, width: 600, height: 400)
  _ = feed(1)
  precondition(engine.targets[40] == area)
  _ = feed(2)
  precondition(engine.targets[40] == tr.union(br) && engine.targets[30] == tl.union(bl))
  _ = feed(3)
  precondition(
    engine.targets[40] == tr.union(br) && engine.targets[30] == tl && engine.targets[20] == bl)
  var state = feed(4)
  let grid: [ID: CGRect] = [40: tr, 30: tl, 20: bl, 10: br, mail.id: area]
  precondition(engine.targets == grid)
  for index in state.windows.indices {
    if let frame = grid[state.windows[index].id] { state.windows[index].frame = frame }
  }
  var restarted = TileEngine(layout: .pinwheel, pinwheelDirection: .mirrored)
  precondition(restarted.arrange(state).isEmpty && restarted.targets == grid)
  engine.toggle(list[2])
  _ = feed(4)
  precondition(
    engine.targets[20] == nil && engine.targets[10] == bl && engine.targets[40] == tr.union(br))
  engine.toggle(list[2])
  _ = feed(4)
  precondition(engine.targets == grid)
  engine.select(.dwindle, pinwheelDirection: .clockwise)
  _ = feed(4)
  precondition(engine.targets[30] == tr && engine.targets[10] == bl)
  engine.select(.dwindle, pinwheelDirection: .mirrored)
  _ = feed(4)
  precondition(engine.targets == grid)
  // A mirrored grid reflects every level, including the two-tile splits
  // within each quadrant. This width divides evenly down to eight columns.
  for count in 1...24 {
    let ids = Array(ID(1)...ID(count))
    let standard = Tree.pinwheel(ids)!.frames(macArea)
    let reflected = Tree.pinwheel(ids, direction: .mirrored)!.frames(macArea)
    precondition(reflected.count == count && standard.count == count)
    for (id, box) in reflected {
      let original = standard[id]!
      let x = macArea.minX + macArea.maxX - original.maxX
      precondition(box == original.offsetBy(dx: x - original.minX, dy: 0))
      precondition(!reflected.contains { $0.key != id && $0.value.intersects(box) })
    }
  }
}
checkMirrored()
print(
  "Mirrored Pinwheel 2–1 / 3–4, desktop overrides, switch, restart and 1–24 tiles passed")

// Window IDs and focus order say nothing about a manually rearranged grid.
// Preserve its occupants and dividers on relaunch, including nested corners.
func checkPinwheelRecovery() {
  let screen = CGRect(x: -2540.5, y: 40.5, width: 2518.5, height: 1590)
  let order = (1...16).map { ID(500 - $0) }
  for direction in PinwheelDirection.allCases {
    for gap: CGFloat in [0, 8, 31] {
      for stackOnLeft in [true, false] {
        for count in 2...order.count {
          let ids = Array(order.prefix(count))
          let plan = Tree.pinwheel(ids, stackOnLeft: stackOnLeft, direction: direction)!
          guard case .split(.x, _, let first, let second) = plan else { preconditionFailure() }
          let swapped = Tree.split(.x, 0.59, first, second).swapped(ids[0], ids[count - 1])
          let grid = swapped.frames(screen, gap: gap)
          let list = ids.reversed().map { window($0, "Editor", desktop3, grid[$0]!) }
          var scene = snapshot(list, ids[1])
          scene.areas[desktop3] = screen
          var restart = TileEngine(layout: .pinwheel, gap: gap, pinwheelDirection: direction)
          precondition(restart.arrange(scene).isEmpty && restart.targets == grid)
          // A broken grid with two windows in one slot must be repaired.
          scene.windows[0].frame = scene.windows[1].frame
          var repair = TileEngine(layout: .pinwheel, gap: gap, pinwheelDirection: direction)
          precondition(!repair.arrange(scene).isEmpty)
          precondition(
            repair.targets
              == Tree.pinwheel(ids.sorted(), direction: direction)!.frames(screen, gap: gap))
        }
      }
    }
  }
}
checkPinwheelRecovery()
print("Pinwheel relaunch preserved nested swaps and resized dividers and repaired overlaps")

func checkMirroredDividers() {
  // Use unequal columns and different row heights on each side. Flipping
  // twice must restore every point, including the manually moved stack.
  let screen = CGRect(x: -2150, y: 31, width: 2130, height: 1197)
  let gap: CGFloat = 11
  func adjusted(_ node: Tree, _ leading: Bool = true) -> Tree {
    guard case .split(let axis, _, let a, let b) = node else { return node }
    let ratio: CGFloat = leading ? 0.59 : 0.43
    return .split(axis, ratio, adjusted(a), adjusted(b, false))
  }
  for count in [2, 3, 4, 5, 9, 10, 16] {
    let ids = (1...count).map { ID(500 - $0) }
    for side in [false, true] {
      let grid = adjusted(Tree.pinwheel(ids, stackOnLeft: side)!).frames(screen, gap: gap)
      let windows = ids.map { window($0, "Editor", desktop3, grid[$0]!) }
      var scene = snapshot(windows)
      scene.areas[desktop3] = screen
      var engine = TileEngine(layout: .pinwheel, gap: gap)
      precondition(engine.arrange(scene).isEmpty)
      for _ in 0..<8 {
        engine.select(.pinwheel, pinwheelDirection: .mirrored)
        _ = engine.arrange(scene)
        for (id, box) in grid {
          let x = screen.minX + screen.maxX - box.maxX
          precondition(engine.targets[id] == box.offsetBy(dx: x - box.minX, dy: 0))
        }
        engine.select(.pinwheel, pinwheelDirection: .clockwise)
        precondition(engine.arrange(scene).isEmpty && engine.targets == grid)
      }
    }
  }
}
checkMirroredDividers()
print("Repeated Pinwheel mirroring preserved custom dividers, nested sizes and hand-placed stacks")

func checkDisplayChanges() {
  var watch = DisplayChanges()
  let main: Set<String> = ["internal"]
  let pair: Set<String> = ["internal", "external"]
  watch.start(main)
  precondition(!watch.observe(main))
  precondition(watch.observe(pair))
  precondition(watch.observe(pair))
  precondition(watch.finish(pair) == .added)
  precondition(watch.finish(pair) == nil && !watch.observe(pair))
  watch.sleep()
  precondition(!watch.observe(main))
  watch.wake()
  precondition(!watch.observe(pair))
  precondition(watch.observe(main))
  precondition(watch.finish(main) == .removed)
  precondition(watch.observe(pair))
  precondition(watch.observe(main))
  precondition(watch.finish(pair) == nil && watch.finish(main) == .unchanged)
  precondition(watch.observe(["projector"]) && watch.finish(["projector"]) == .replaced)
  precondition(!watch.observe([]))
}
checkDisplayChanges()
print("Display attach, detach, sleep, transient reconnect and duplicate notification checks passed")

// Default two-tile geometry on macArea (2040 by 1273, with an 8 pt gap).
func defaultPair(_ mode: TileLayout) -> (CGRect, CGRect) {
  switch mode {
  case .wide:
    return (
      CGRect(x: 8, y: 48, width: 2040, height: 759),
      CGRect(x: 8, y: 815, width: 2040, height: 506)
    )
  case .tall:
    return (
      CGRect(x: 8, y: 48, width: 1219, height: 1273),
      CGRect(x: 1235, y: 48, width: 813, height: 1273)
    )
  default: return (left, right)
  }
}

// Simulate a monitor mounted above and to the left of the Mac. Verify tile
// coordinates and board removal as the same windows migrate between displays.
func checkDisplayFrames() {
  for mode in TileLayout.tilingLayouts {
    var engine = TileEngine(layout: mode)
    let (left, right) = defaultPair(mode)
    let a = window(200, "One", desktop3, left)
    let b = window(201, "Two", desktop3, right)
    func view(_ group: [TileWindow], external: CGRect? = nil) -> TileSnapshot {
      var boards = [desktop3: macArea]
      boards[picture] = external
      return TileSnapshot(
        areas: boards, windows: group, owners: [200: 200, 201: 201, 68: 68], focused: 200)
    }
    precondition(engine.arrange(view([a, b, slack])).isEmpty)
    let monitor = CGRect(x: -2040, y: -840, width: 1816, height: 1124)
    let second = window(201, "Two", picture, right)
    let attached = engine.arrange(view([a, second, slack], external: monitor))
    precondition(attached == [200: macArea, 201: monitor])
    let vertical = CGRect(x: -1080, y: 16, width: 1064, height: 1820)
    let rotated = engine.arrange(view([a, second, slack], external: vertical))
    precondition(rotated[201] == vertical)
    let back = engine.arrange(
      view([window(200, "One", desktop3, macArea), window(201, "Two", desktop3, vertical), slack]))
    precondition(back == [200: left, 201: right])
    precondition(engine.boards[picture] == nil && engine.targets[slack.id] == nil)
  }
}
checkDisplayFrames()
print("All layouts across attach, rotation and disconnection passed")

func testMouse() {
  let origin = CGPoint(x: 200, y: 59)
  precondition(DragBehavior.swap.withOption(true) == .float)
  precondition(DragBehavior.float.withOption(true) == .swap)
  precondition(DragBehavior.swap.withOption(false) == .swap)
  for kind in TileLayout.tilingLayouts {
    let (left, right) = defaultPair(kind)
    let a = window(10, "A", desktop3, left)
    let b = window(20, "B", desktop3, right)
    let two = snapshot([a, b, slack], a.id)
    let destination = CGPoint(x: right.midX, y: right.midY)
    let drop = WindowDrag(start: origin, end: destination, behavior: .swap, resize: true)
    var moved = a
    moved.frame.origin = CGPoint(x: destination.x - 200, y: destination.y - 12)
    var movedSlack = slack
    movedSlack.frame.origin = destination
    let after = snapshot([moved, b, slack], a.id)
    var initial = TileEngine(layout: kind)
    precondition(initial.arrange(two).isEmpty)
    do {
      var base = two
      base.displays[desktop3.display] = CGRect(x: 0, y: 0, width: 2056, height: 1340)
      var engine = initial
      _ = engine.arrange(base)
      var top = WindowDrag(
        start: origin, end: CGPoint(x: 300, y: 2), behavior: .snapBack, resize: true)
      var hover = base
      hover.windows[0].frame = left.offsetBy(dx: 100, dy: -8)
      precondition(engine.dropTarget(top, from: base, to: hover) == nil)
      top.dragToMaximize = true
      precondition(engine.dropTarget(top, from: base, to: base) == nil)
      top.option = true
      precondition(engine.dropTarget(top, from: base, to: hover) == nil)
      top.option = false
      precondition(engine.dropTarget(top, from: base, to: hover)?.frame == macArea)
      precondition(engine.maximized.isEmpty)
      precondition(engine.finishDrag(top, from: base, to: hover))
      _ = engine.arrange(hover)
      precondition(engine.targets[a.id] == macArea)
      var full = base
      full.windows[0].frame = macArea
      var down = full
      down.windows[0].frame = macArea.offsetBy(dx: 0, dy: 75)
      let pull = WindowDrag(
        start: origin, end: CGPoint(x: 200, y: 134), behavior: .swap, resize: true,
        dragToMaximize: true)
      precondition(engine.dropTarget(pull, from: full, to: down)?.frame == left)
      precondition(engine.finishDrag(pull, from: full, to: down))
      _ = engine.arrange(down)
      precondition(engine.targets == initial.targets && engine.maximized.isEmpty)
    }
    let vertical = kind == .wide
    let gapPoint =
      vertical
      ? CGPoint(x: left.midX, y: left.maxY + 3)
      : CGPoint(x: left.maxX + 3, y: left.midY)
    precondition(initial.dropTarget(drop, from: two, to: after)?.frame == right)
    precondition(initial.dropTarget(drop, from: two, to: two) == nil)
    precondition(initial.dropTarget(drop, from: two, to: snapshot([a, b, movedSlack])) == nil)
    precondition(
      initial.dropTarget(
        WindowDrag(start: origin, end: gapPoint, behavior: .swap, resize: false), from: two,
        to: after) == nil)
    precondition(
      initial.dropTarget(
        WindowDrag(start: origin, end: destination, behavior: .snapBack, resize: false), from: two,
        to: after) == nil)
    precondition(initial.arrange(two).isEmpty)
    var swap = initial
    precondition(swap.finishDrag(drop, from: two, to: after))
    precondition(swap.arrange(after) == [a.id: right, b.id: left])
    precondition(swap.arrange(two) == [a.id: right, b.id: left])
    var floating = initial
    let pull = WindowDrag(start: origin, end: destination, behavior: .float, resize: true)
    precondition(initial.dropTarget(pull, from: two, to: after) == nil)
    precondition(floating.finishDrag(pull, from: two, to: after))
    precondition(floating.arrange(after) == [b.id: macArea])
    precondition(floating.placement(moved) == .float)
    floating.toggle(moved)
    precondition(floating.arrange(after)[a.id] == left)
    var edge = initial
    var resized = a
    if vertical { resized.frame.size.height += 76 } else { resized.frame.size.width += 76 }
    let resize = WindowDrag(
      start: vertical ? CGPoint(x: left.midX, y: left.maxY) : CGPoint(x: left.maxX, y: left.midY),
      end: vertical
        ? CGPoint(x: left.midX, y: left.maxY + 76) : CGPoint(x: left.maxX + 76, y: left.midY),
      behavior: .swap, resize: true)
    let larger = snapshot([resized, b, slack], a.id)
    precondition(initial.dropTarget(resize, from: two, to: larger) == nil)
    precondition(edge.finishDrag(resize, from: two, to: larger))
    _ = edge.arrange(larger)
    precondition(edge.targets[a.id] == resized.frame)
    precondition(
      vertical
        ? edge.targets[b.id]?.minY == resized.frame.maxY + defaultGap
        : edge.targets[b.id]?.minX == resized.frame.maxX + defaultGap)
    var missing = after
    missing.incomplete.insert(desktop3)
    precondition(initial.dropTarget(drop, from: two, to: missing) == nil)
    let otherSpace = window(b.id, "B", desktop4, right)
    precondition(initial.dropTarget(drop, from: two, to: snapshot([moved, otherSpace])) == nil)
    precondition(!initial.finishDrag(drop, from: two, to: missing))
    precondition(!initial.finishDrag(drop, from: two, to: snapshot([a, b, movedSlack])))
    precondition(!initial.finishDrag(drop, from: two, to: two))
    precondition(
      !initial.finishDrag(
        WindowDrag(start: origin, end: CGPoint(x: 900, y: 500), behavior: .swap, resize: true),
        from: two, to: after))
    precondition(
      !initial.finishDrag(
        WindowDrag(start: origin, end: destination, behavior: .snapBack, resize: true), from: two,
        to: after))
    precondition(
      !initial.finishDrag(
        WindowDrag(start: resize.start, end: resize.end, behavior: .swap, resize: false), from: two,
        to: larger))
    let reused = snapshot([window(a.id, "Other", desktop3, moved.frame, pid: 999), b, slack])
    precondition(initial.dropTarget(drop, from: two, to: reused) == nil)
    precondition(!initial.finishDrag(drop, from: two, to: reused))
    precondition(initial.arrange(two).isEmpty)
  }
}
testMouse()
print("Mouse swap, Option-float at drop point, edge resize and rejected gestures passed")
for spacing: CGFloat in [0, 1, 7, 8, 17, 40] {
  for count in 1...12 {
    let ids = (1...count).map { ID($0) }
    for tree in [
      Tree.pinwheel(ids)!, Tree.update(nil, windows: ids, focus: nil, in: macArea, gap: spacing)!,
    ] {
      let frames = tree.frames(macArea, gap: spacing)
      precondition(frames.count == count)
      precondition(Tree.recover(frames, gap: spacing)?.frames(macArea, gap: spacing) == frames)
    }
  }
  var engine = TileEngine(layout: .pinwheel)
  _ = engine.arrange(two)
  engine.gap = spacing
  _ = engine.arrange(two)
  precondition(engine.targets[b.id]!.minX - engine.targets[a.id]!.maxX == spacing)
}
print("Configurable gap, zero-gap recovery and live layout geometry passed")
do {
  let visible = CGRect(x: 0, y: 39, width: 2056, height: 1290)
  let single = CGSize(width: 1, height: 1)
  let retina = CGSize(width: 0.5, height: 0.5)
  let pixels = EdgePadding(top: 10, right: 8, bottom: 12, left: 8, unit: .pixels)
  let inset = pixels.inset(visible, pointsPerPixel: retina)
  precondition(inset == CGRect(x: 4, y: 44, width: 2048, height: 1279))
  precondition(
    pixels.inset(visible, pointsPerPixel: single)
      == CGRect(x: 8, y: 49, width: 2040, height: 1268))
  let other = CGRect(x: -1600, y: -120, width: 1600, height: 900)
  let asym = EdgePadding(top: 0, right: 7, bottom: 80, left: 19, unit: .points)
  let external = asym.inset(other, pointsPerPixel: retina)
  precondition(external == CGRect(x: -1581, y: -120, width: 1574, height: 820))
  precondition(EdgePadding.uniform(0).inset(visible, pointsPerPixel: retina) == visible)
  precondition(
    EdgePadding.uniform(8).inset(visible, pointsPerPixel: retina) == visible.insetBy(dx: 8, dy: 8))
  for kind in TileLayout.tilingLayouts {
    var engine = TileEngine(layout: kind)
    engine.gap = 17
    var scene = snapshot([a, b, editor, mail, slack], a.id)
    _ = engine.arrange(scene)
    scene.areas = [desktop3: inset, desktop4: inset, picture: external]
    let plan = engine.arrange(scene)
    let first = plan[a.id]!
    let second = plan[b.id]!
    let spacing = kind == .wide ? second.minY - first.maxY : second.minX - first.maxX
    precondition(first.union(second) == inset && spacing == engine.gap)
    precondition(plan[editor.id] == inset && plan[mail.id] == external && plan[slack.id] == nil)

    // An app that rounds a fractional point must receive the new target once.
    var solo = snapshot([window(a.id, "A", desktop3, inset)])
    solo.areas[desktop3] = inset
    precondition(engine.arrange(solo).isEmpty)
    var changed = pixels
    changed.left += 1
    let target = changed.inset(visible, pointsPerPixel: retina)
    solo.areas[desktop3] = target
    precondition(target.minX == inset.minX + 0.5 && target.maxX == inset.maxX)
    precondition(engine.arrange(solo) == [a.id: target])
    precondition(engine.arrange(solo).isEmpty)
    solo.areas[desktop3] = inset
    precondition(engine.arrange(solo).isEmpty)
  }
  print("Independent screen edges, live Spaces, display scales and one-pixel adjustments passed")
}

func checkEdgeDrops() {
  for (kind, direction) in TileLayout.tilingLayouts.map({ ($0, PinwheelDirection.clockwise) })
    + [(.pinwheel, .mirrored)]
  {
    func checkDrop(_ count: Int, in usable: CGRect) {
      // A floating app returns to a live desktop containing zero or more tiles.
      var engine = TileEngine(layout: kind, pinwheelDirection: direction)
      let others = (1..<count).map { window(ID($0), "App\($0)", desktop3, usable) }
      var before = snapshot(others + [slack], slack.id)
      before.areas[desktop3] = usable
      before.displays = ["main": CGRect(x: 0, y: 0, width: 2056, height: 1329)]
      _ = engine.arrange(before)
      for i in others.indices { before.windows[i].frame = engine.targets[others[i].id]! }
      precondition(engine.arrange(before).isEmpty)
      let original = engine.targets
      let start = CGPoint(x: slack.frame.minX + 45, y: slack.frame.minY + 14)
      for x: CGFloat in [1, 2055] {
        for y: CGFloat in [110, 665, 1200] {
          let end = CGPoint(x: x, y: y)
          let drag = WindowDrag(
            start: start, end: end, behavior: .float, resize: true, option: true)
          var after = before
          var moving = slack
          moving.frame.origin = CGPoint(x: x - 45, y: y - 14)
          after.windows[others.count] = moving
          let target = engine.dropTarget(drag, from: before, to: after)!
          precondition(
            target.zone.contains(end) && target.frame.minY <= y + 4 && target.frame.maxY >= y - 4)
          let rail: CGFloat = kind == .scroll && count > 2 ? 48 + defaultGap : 0
          precondition(
            x < 100
              ? target.frame.minX == max(usable.minX, rail)
              : target.frame.maxX == min(usable.maxX, 2056 - rail))
          precondition(engine.placement(slack) == .float && engine.targets == original)
          var applied = engine
          precondition(applied.finishDrag(drag, from: before, to: after))
          _ = applied.arrange(after)
          precondition(applied.placement(slack) == .tile && applied.targets.count == count)
          precondition(applied.targets[slack.id] == target.frame && applied.rules == engine.rules)
          _ = applied.arrange(after)
          precondition(applied.targets[slack.id] == target.frame)
          var ordinary = drag
          ordinary.option = false
          precondition(engine.dropTarget(ordinary, from: before, to: after) == nil)
          precondition(!engine.finishDrag(ordinary, from: before, to: after))
          precondition(engine.dropTarget(drag, from: before, to: before) == nil)
          for away: CGFloat in [-1, 120, 1876, 2056] {
            let outside = WindowDrag(
              start: start, end: CGPoint(x: away, y: y), behavior: .float, resize: true,
              option: true)
            precondition(engine.dropTarget(outside, from: before, to: after) == nil)
          }
          var partial = after
          partial.incomplete.insert(desktop3)
          precondition(engine.dropTarget(drag, from: before, to: partial) == nil)
        }
      }
    }
    let visible = macArea.insetBy(dx: -defaultGap, dy: -defaultGap)
    let edges = EdgePadding(top: 13, right: 7, bottom: 33, left: 77, unit: .pixels)
    for count in 1...10 {
      checkDrop(count, in: macArea)
      checkDrop(count, in: visible)
      checkDrop(count, in: edges.inset(visible, pointsPerPixel: CGSize(width: 0.5, height: 0.5)))
    }
    // An Option-drag starting on a tile always pulls it out, even near the side.
    let (first, second) = defaultPair(kind)
    let a = window(10, "A", desktop3, first)
    let b = window(20, "B", desktop3, second)
    let two = snapshot([a, b, slack], a.id)
    var trial = TileEngine(layout: kind, pinwheelDirection: direction)
    precondition(trial.arrange(two).isEmpty)
    var out = a
    out.frame.origin = CGPoint(x: 645, y: 150)
    let moved = snapshot([out, b], a.id)
    let pull = WindowDrag(
      start: CGPoint(x: 300, y: 60), end: CGPoint(x: 2055, y: 160),
      behavior: .float, resize: true, option: true)
    precondition(trial.dropTarget(pull, from: two, to: moved) == nil)
    precondition(trial.finishDrag(pull, from: two, to: moved))
    _ = trial.arrange(moved)
    precondition(trial.placement(out) == .float)
    let full = window(b.id, "B", desktop3, macArea)
    let free = snapshot([out, full], a.id)
    var back = out
    back.frame.origin = CGPoint(x: 1900, y: 75)
    let ready = snapshot([back, full], a.id)
    let edge = WindowDrag(
      start: CGPoint(x: 800, y: 162), end: CGPoint(x: 2055, y: 87),
      behavior: .float, resize: true, option: true)
    let destination = kind == .wide ? first : second
    precondition(trial.dropTarget(edge, from: free, to: ready)?.frame == destination)
    precondition(trial.finishDrag(edge, from: free, to: ready))
    _ = trial.arrange(ready)
    precondition(
      trial.targets[a.id] == destination && trial.targets[b.id] == (kind == .wide ? second : first))
    trial.toggle(back)
    precondition(trial.arrange(ready)[a.id] == out.frame.clamped(to: macArea))
  }
}
checkEdgeDrops()
print(
  "Option edge return, both sides, 1–10 tiles, custom padding, app rules and stable previews passed"
)

// With three tiles the outer thirds of the tall column accept the moving tile.
// Previewing a corner, passing through the middle and cancelling are read-only.
func checkThreeTileDrops(_ direction: PinwheelDirection) {
  for gap: CGFloat in [0, 8, 23] {
    for startLeft in [false, true] {
      for movedTop in [false, true] {
        let upper: ID = startLeft ? 1 : 2
        let tall: ID = startLeft ? 2 : 1
        let moving: ID = movedTop ? upper : 3
        let remaining: ID = movedTop ? 3 : upper
        let stack = Tree.split(.y, 0.57, .tile(upper), .tile(3))
        let single = Tree.tile(tall)
        let original = Tree.split(.x, 0.44, startLeft ? stack : single, startLeft ? single : stack)
        let frames = original.frames(macArea, gap: gap)
        let list = [ID(1), 2, 3].map { window($0, "Editor", desktop3, frames[$0]!) }
        let before = snapshot(list + [slack, mail], moving)
        var engine = TileEngine(layout: .pinwheel, gap: gap, pinwheelDirection: direction)
        precondition(engine.arrange(before).isEmpty)
        let source = frames[moving]!
        let target = frames[tall]!
        let origin = CGPoint(x: source.midX, y: source.minY + 16)
        let originalTargets = engine.targets
        for subject in list {
          for left in [false, true] {
            var keyed = engine
            precondition(keyed.stack(subject, left: left))
            _ = keyed.arrange(before)
            let bottom = keyed.targets[subject.id]!
            precondition(bottom.maxY == macArea.maxY && bottom.minY > macArea.minY)
            precondition((bottom.minX == macArea.minX) == left)
            precondition(keyed.targets[mail.id] == area && keyed.targets[slack.id] == nil)
            let once = keyed.targets
            precondition(keyed.stack(subject, left: left))
            _ = keyed.arrange(before)
            precondition(keyed.targets == once)
          }
        }
        precondition(!engine.stack(slack, left: true) && !engine.stack(mail, left: false))
        for row: CGFloat in [0.15, 0.5, 0.85] {
          let point = CGPoint(x: target.midX, y: target.minY + target.height * row)
          let drag = WindowDrag(start: origin, end: point, behavior: .swap, resize: true)
          var after = before
          let i = after.windows.firstIndex { $0.id == moving }!
          after.windows[i].frame = source.offsetBy(dx: point.x - origin.x, dy: point.y - origin.y)
          let preview = engine.dropTarget(drag, from: before, to: after)!
          precondition(preview.zone.contains(point))
          precondition(
            preview.zone.contains(CGPoint(x: target.midX, y: target.midY)) == (row == 0.5))
          precondition(engine.targets == originalTargets && engine.arrange(before).isEmpty)
          precondition(engine.dropTarget(drag, from: before, to: before) == nil)
          var applied = engine
          precondition(applied.finishDrag(drag, from: before, to: after))
          _ = applied.arrange(after)
          precondition(applied.targets[moving] == preview.frame)
          precondition(applied.targets[mail.id] == area && applied.targets[slack.id] == nil)
          if row > 0.5 {
            var keyed = engine
            precondition(keyed.stack(list.first { $0.id == moving }!, left: !startLeft))
            _ = keyed.arrange(before)
            precondition(keyed.targets == applied.targets)
          }
          if row == 0.5 {
            precondition(preview.frame == target && applied.targets[tall] == source)
            continue
          }
          let opposite = applied.targets[remaining]!
          let other = applied.targets[tall]!
          precondition(opposite.height == macArea.height && opposite.width == source.width)
          precondition(other.union(preview.frame) == target)
          precondition(!other.intersects(preview.frame))
          precondition((preview.frame.minY == target.minY) == (row < 0.5))
          precondition(preview.frame.height == frames[row < 0.5 ? upper : 3]!.height)
          let placed = list.map { window($0.id, "Editor", desktop3, applied.targets[$0.id]!) }
          let settled = snapshot(placed.reversed() + [slack, mail], remaining)
          precondition(applied.arrange(settled).isEmpty && applied.arrange(settled).isEmpty)
          var restart = TileEngine(layout: .pinwheel, gap: gap, pinwheelDirection: direction)
          precondition(restart.arrange(settled).isEmpty && restart.targets == applied.targets)
          // Window 4 fills the unused corner. Closing it must restore this choice.
          let fourth = window(4, "Editor", desktop3, macArea)
          _ = applied.arrange(snapshot(placed + [fourth, slack, mail]))
          precondition(!applied.stack(fourth, left: true))
          let last = applied.targets[4]!
          precondition(last.minX == opposite.minX)
          precondition(last.maxY == macArea.maxY)
          precondition(applied.targets[moving] == preview.frame && applied.targets[tall] == other)
          _ = applied.arrange(settled)
          precondition(applied.targets == restart.targets)
          var incomplete = after
          incomplete.incomplete.insert(desktop3)
          precondition(engine.dropTarget(drag, from: before, to: incomplete) == nil)
          let option = WindowDrag(
            start: origin, end: point, behavior: .float, resize: true, option: true)
          precondition(engine.dropTarget(option, from: before, to: after) == nil)
          var dwindle = TileEngine(layout: .dwindle, gap: gap)
          precondition(dwindle.arrange(before).isEmpty)
          precondition(!dwindle.stack(list[0], left: true))
          precondition(dwindle.dropTarget(drag, from: before, to: after)?.frame == target)
        }
      }
    }
  }
}
for direction in PinwheelDirection.allCases { checkThreeTileDrops(direction) }
print(
  "Three-tile Pinwheel stacking on both sides, center swaps, custom ratios, relaunch and fourth window passed"
)

func checkLayoutEdits(_ mode: TileLayout) {
  let primary = window(1, "One", desktop3, left)
  let secondary = window(2, "Two", desktop3, right)
  let third = window(3, "Three", desktop3, right)
  var scene = snapshot([primary, secondary, slack, editor], 1)
  var engine = TileEngine(layout: mode)
  func refresh() {
    let changes = engine.arrange(scene)
    for i in scene.windows.indices {
      if let frame = changes[scene.windows[i].id] { scene.windows[i].frame = frame }
    }
    precondition(engine.arrange(scene).isEmpty)
    precondition(engine.targets[editor.id] == macArea)
  }
  func act(_ action: LayoutAction, _ id: ID = 1, works: Bool = true) {
    scene.focused = id
    refresh()
    let error = engine.edit(action, on: scene.byID[id]!, in: scene)
    precondition((error == nil) == works, "\(action) \(String(describing: error))")
    refresh()
  }
  refresh()
  let initial = engine.targets
  act(.undo, works: false)
  act(.resize(.taller), works: false)
  act(.resize(.wider))
  let wider = engine.targets
  precondition(wider[1]!.width > left.width && wider[2]!.width < right.width)
  act(.maximize)
  precondition(engine.targets[1] == macArea && engine.targets[2] == wider[2])
  act(.maximize)
  precondition(engine.targets == wider)
  act(.resize(.narrower))
  precondition(engine.targets == initial)
  act(.undo)
  precondition(engine.targets == wider)
  act(.undo, works: false)
  act(.maximize)
  scene.focused = slack.id
  refresh()
  precondition(engine.targets[1] == macArea)
  scene.focused = 2
  refresh()
  precondition(engine.targets == wider)
  act(.resize(.wider), 2)
  precondition(engine.targets == initial)
  act(.swap(.right))
  precondition(engine.targets[1] == right)
  act(.undo)
  precondition(engine.targets == initial)
  act(.toggle)
  precondition(engine.targets[2] == macArea && engine.targets[1] == nil)
  act(.undo)
  precondition(engine.targets == initial)
  act(.toggle, slack.id)
  precondition(engine.targets[slack.id] != nil)
  act(.undo, slack.id)
  precondition(engine.targets == initial && scene.byID[slack.id]!.frame == slack.frame)
  scene.focused = 2
  refresh()
  scene.windows.append(third)
  scene.owners[third.id] = third.pid
  refresh()
  let trio = engine.targets
  act(.resize(.taller), 2)
  precondition(engine.targets[2]!.height > trio[2]!.height)
  act(.undo, 2)
  precondition(engine.targets == trio)
  if mode == .pinwheel {
    act(.stack(left: true), 3)
    precondition(engine.targets[3]!.minX == left.minX)
    act(.undo, 3)
    precondition(engine.targets == trio)
  }
  let original = scene
  let start = CGPoint(x: left.midX, y: left.minY + 10)
  let end = CGPoint(x: right.midX, y: right.minY + 10)
  scene.windows[0].frame.origin.x = right.origin.x
  let drag = WindowDrag(start: start, end: end, behavior: .float, resize: false)
  precondition(engine.finishDrag(drag, from: original, to: scene))
  refresh()
  precondition(engine.targets[1] == nil)
  act(.undo)
  precondition(engine.targets == trio)
  act(.resize(.wider))
  let copy = engine.targets
  act(.undo, slack.id)
  precondition(engine.targets == trio)
  act(.resize(.wider))
  precondition(engine.targets == copy)
  scene.owners[2] = 701
  scene.windows[1] = window(2, "Other owner", desktop3, right, pid: 701)
  refresh()
  act(.undo, works: false)
  act(.maximize)
  scene.windows.removeAll { $0.id == 3 }
  scene.owners.removeValue(forKey: 3)
  refresh()
  precondition(engine.maximized.isEmpty && !engine.canUndo(desktop3))
  let narrower = right.divided(atDistance: 100, from: .minXEdge).remainder
  engine.learnMinimum(2, actual: right, requested: narrower, in: macArea)
  refresh()
  act(.resize(.wider), works: false)
  precondition(engine.targets[2]!.width >= right.width)
}
checkLayoutEdits(.pinwheel)
checkLayoutEdits(.dwindle)
print(
  "Keyboard resize, minimums, maximize, focus, mouse and keyboard undo, ID reuse and close passed")

func checkDisplayTransfers(shared: Bool) throws {
  let external = BoardKey(display: "external", space: shared ? desktop3.space : 91)
  let large = CGRect(x: -2560, y: -400, width: 2560, height: 1440)
  let small = CGRect(x: 0, y: 0, width: 2056, height: 1337)
  let dest = large.insetBy(dx: 8, dy: 8)
  var target = window(2, "Notes", external, dest)
  let moving = window(1, "Editor", desktop3, left)
  let sibling = window(3, "Browser", desktop3, right)
  var scene = snapshot([moving, sibling, target, slack], moving.id)
  scene.displays = ["external": large, "main": small]
  scene.areas = [external: dest, desktop3: macArea]
  scene.active = [desktop3, external]
  var engine = TileEngine(layout: .pinwheel)
  _ = engine.arrange(scene)
  let original = engine.targets
  let move = try DisplayMove.plan(.next, window: moving, in: scene, engine: engine, pinned: false)
  let reverse = try DisplayMove.plan(
    .previous, window: moving, in: scene, engine: engine, pinned: false)
  precondition(move == reverse && move.destination == external && dest.contains(move.frame))
  precondition(move.frame.minX < 0 && move.frame.width < dest.width && engine.targets == original)
  // Drop just across the seam while most of the window is still on "main".
  let start = CGPoint(x: left.minX + 100, y: left.minY + 12)
  let end = CGPoint(x: -48, y: start.y + 18)
  let drag = WindowDrag(start: start, end: end, behavior: .swap, resize: true)
  var dropped = scene
  dropped.windows[0].frame = left.offsetBy(dx: end.x - start.x, dy: end.y - start.y)
  precondition(small.contains(CGPoint(x: dropped.windows[0].frame.midX, y: left.midY)))
  precondition(DisplayMove.drop(drag, from: scene, to: dropped, engine: engine) == move)
  for behavior in [DragBehavior.float, .snapBack] {
    let other = WindowDrag(start: start, end: end, behavior: behavior, resize: true)
    precondition(DisplayMove.drop(other, from: scene, to: dropped, engine: engine) == nil)
  }
  for cause in [
    "text", "resize", "owner", "already moved", "unavailable", "incomplete", "unrelated",
  ] {
    var changed = dropped
    switch cause {
    case "text": changed = scene
    case "resize": changed.windows[0].frame.size.width += 10
    case "owner": changed.owners[moving.id] = 222
    case "already moved": changed.windows[0].board = external
    case "unavailable": changed.active.remove(external)
    case "incomplete": changed.incomplete.insert(external)
    default: changed.windows[0].frame.origin.x -= 25
    }
    precondition(DisplayMove.drop(drag, from: scene, to: changed, engine: engine) == nil, cause)
  }
  var floating = scene
  floating.focused = slack.id
  let chat = try DisplayMove.plan(.next, window: slack, in: floating, engine: engine, pinned: false)
  precondition(chat.frame.size == slack.frame.size && dest.contains(chat.frame))
  precondition(DisplayMove.translate(dest, from: dest, to: macArea) == macArea)
  let edge = CGRect(x: dest.maxX - 500, y: dest.minY, width: 500, height: 300)
  let translated = DisplayMove.translate(edge, from: dest, to: macArea)
  precondition(translated.maxX == macArea.maxX && translated.minY == macArea.minY)
  func refuse(_ reason: DisplayMove.Problem, _ test: TileSnapshot, pinned: Bool = false) {
    do {
      _ = try DisplayMove.plan(.next, window: moving, in: test, engine: engine, pinned: pinned)
      preconditionFailure("Unsafe move allowed")
    } catch { precondition(error as? DisplayMove.Problem == reason) }
  }
  var unavailable = scene
  unavailable.active = [desktop3]
  refuse(.unavailable, unavailable)
  unavailable.displays["external"] = nil
  refuse(.single, unavailable)
  unavailable = scene
  unavailable.incomplete = [external]
  refuse(.missing, unavailable)
  refuse(.pinned, scene, pinned: true)
  unavailable.focused = sibling.id
  refuse(.changed, unavailable)
  unavailable = scene
  unavailable.areas[external] = CGRect(x: -250, y: 0, width: 240, height: 130)
  refuse(.fit, unavailable)
  var three = scene
  three.displays["right"] = small.offsetBy(dx: small.width, dy: 0)
  let rightKey = BoardKey(display: "right", space: 151)
  three.active.insert(rightKey)
  three.areas[rightKey] = macArea.offsetBy(dx: small.width, dy: 0)
  let next = try DisplayMove.plan(.next, window: moving, in: three, engine: engine, pinned: false)
  precondition(next.destination == rightKey)
  engine.finishedMove(move, in: scene)
  scene.windows[0].board = external
  scene.windows[0].frame = move.frame
  let result = engine.arrange(scene)
  precondition(result[sibling.id] == macArea && result[slack.id] == nil && result[moving.id] == nil)
  target.frame = result[target.id]!
  precondition(!move.frame.intersects(target.frame) && move.frame.union(target.frame) == dest)
  let back = try DisplayMove.plan(
    .previous, window: scene.windows[0], in: scene, engine: engine, pinned: false)
  precondition(back.destination == desktop3 && back.frame == left)
}
try checkDisplayTransfers(shared: true)
try checkDisplayTransfers(shared: false)
print(
  "Cross-display moves, shared and separate Spaces, floating geometry, reflow and unavailable destinations passed"
)

checkPrimaryLayouts()

func checkScrollBoards() {
  let first = (1...5).map { window(ID($0), "Column\($0)", desktop3, macArea) }
  let other = [window(12, "Other", desktop4, macArea), window(13, "Other2", desktop4, macArea)]
  var scene = snapshot(first + other, 1)
  scene.numbers = [desktop3.space: 3, desktop4.space: 4]
  scene.areas[picture] = nil
  scene.displays = ["main": CGRect(x: 0, y: 0, width: 2056, height: 1340)]
  var engine = TileEngine(layout: .pinwheel, desktopLayouts: [3: .scroll])
  _ = engine.arrange(scene)
  precondition(engine.boards[desktop3]?.selectedLayout == .scroll)
  precondition(engine.boards[desktop4]?.selectedLayout == .pinwheel)
  let original = engine.targets
  precondition(original[4] == original[5])
  precondition(
    engine.neighbour(first[3], direction: .right, windows: scene.windows, swap: false) == 5)
  scene.focused = 5
  _ = engine.arrange(scene)
  precondition(macArea.contains(engine.targets[5]!))
  let before = engine.targets
  precondition(engine.edit(.resize(.wider), on: first[4], in: scene) == nil)
  _ = engine.arrange(scene)
  precondition(engine.targets[5]!.width > before[5]!.width)
  precondition(engine.edit(.undo, on: first[4], in: scene) == nil)
  _ = engine.arrange(scene)
  precondition(engine.targets == before)
  scene.displays["other"] = area.offsetBy(dx: 2056, dy: 0)
  _ = engine.arrange(scene)
  precondition(engine.boards[desktop3]?.selectedLayout == .dwindle)
  precondition(first.allSatisfy { macArea.contains(engine.targets[$0.id]!) })
  engine.select(.pinwheel, scrollStyle: .fullWidth)
  _ = engine.arrange(scene)
  precondition(first.allSatisfy { engine.targets[$0.id] == macArea })
  precondition(engine.boards[desktop4]?.selectedLayout == .pinwheel)
  precondition(engine.edit(.resize(.wider), on: first[4], in: scene) != nil)
  precondition(engine.edit(.maximize, on: first[4], in: scene) != nil)
  engine.select(.pinwheel, scrollStyle: .columns)
  scene.displays["other"] = nil
  _ = engine.arrange(scene)
  precondition(engine.boards[desktop3]?.selectedLayout == .scroll)
  precondition(engine.targets[12] == original[12])
  print("Scroll overrides, parked neighbors, undo and display fallback passed")
}
checkScrollBoards()

// Terminal quantizes the requested tile to its character grid.
func checkGridResize() {
  for layout in [TileLayout.pinwheel, .dwindle] {
    for axis in [Axis.x, .y] {
      var engine = TileEngine(layout: layout, pinwheelDirection: .mirrored)
      var before = snapshot(
        [
          window(10, "Terminal", desktop3, macArea),
          window(20, "Editor", desktop3, macArea),
        ], 10)
      if axis == .y { before.areas[desktop3] = CGRect(x: 0, y: 0, width: 800, height: 1600) }
      _ = engine.arrange(before)
      let tile = engine.targets[10]!
      let peer = engine.targets[20]!
      let split: Axis = tile.minX == peer.minX ? .y : .x
      let leading = split.low(tile) > split.low(peer)
      var prior = tile
      prior.size.width -= 2
      prior.size.height -= 9
      before.windows[0].frame = prior
      before.windows[1].frame = peer
      var after = before
      var start = CGPoint(x: prior.midX, y: prior.midY)
      if split == .x {
        start.x = leading ? prior.minX : prior.maxX
        if leading { after.windows[0].frame.origin.x -= 80 }
        after.windows[0].frame.size.width += 80
      } else {
        start.y = leading ? prior.minY : prior.maxY
        if leading { after.windows[0].frame.origin.y -= 80 }
        after.windows[0].frame.size.height += 80
      }
      let delta: CGFloat = leading ? -82 : 82
      let end = CGPoint(
        x: start.x + (split == .x ? delta : 0), y: start.y + (split == .y ? delta : 0))
      let drag = WindowDrag(start: start, end: end, behavior: .swap, resize: true)
      precondition(!engine.finishDrag(drag, from: before, to: before))
      let selection = WindowDrag(
        start: CGPoint(x: prior.midX, y: prior.midY), end: end, behavior: .swap, resize: true)
      precondition(!engine.finishDrag(selection, from: before, to: after))
      precondition(
        engine.finishDrag(drag, from: before, to: after), "Rounded terminal resize rejected")
      _ = engine.arrange(after)
      precondition(split.length(engine.targets[20]!.size) < split.length(peer.size))
      precondition(
        split.opposite.length(engine.targets[10]!.size) == split.opposite.length(tile.size))
    }
  }
  print("Grid-rounded window resize, neighbor reflow and unrelated drag checks passed")
}
checkGridResize()
