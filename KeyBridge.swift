import Cocoa

struct Hotkey: Equatable, Identifiable {
  enum Command: Equatable {
    case desktop(Int, move: Bool)
    case layout(LayoutAction)
    case select(TileLayout)
    case settings
  }
  let chord: KeyChord?
  let name: String
  let command: Command
  let isSecondary: Bool

  init(code: Int, flags: Int, name: String, command: Command, isSecondary: Bool = false) {
    self.isSecondary = isSecondary
    chord = KeyChord(code: code, flags: flags)
    self.name = name
    self.command = command
  }

  init(unassigned name: String, command: Command, isSecondary: Bool = false) {
    self.isSecondary = isSecondary
    chord = nil
    self.name = name
    self.command = command
  }

  // A slot keeps its identity when remapped, cleared or disabled. The original
  // arrow IDs are the second focus slots so existing dotfiles need no migration.
  var id: String {
    guard isSecondary else { return actionID }
    if case .layout(.focus(let direction)) = command {
      return "arrow." + String(describing: direction)
    }
    return "second." + actionID
  }

  var actionID: String {
    switch command {
    case .settings: return "settings"
    case .select(let layout): return layout.actionID
    case .desktop(let number, let move): return (move ? "move." : "desktop.") + String(number)
    case .layout(.focus(let direction)):
      return "focus." + String(describing: direction)
    case .layout(.swap(let direction)): return "swap." + String(describing: direction)
    case .layout(.stack(let left)): return left ? "stack.left" : "stack.right"
    case .layout(.toggle): return "toggleFloat"
    case .layout(.makePrimary): return "makePrimary"
    case .layout(.resize(let size)): return "resize." + size.rawValue
    case .layout(.maximize): return "toggleMaximize"
    case .layout(.undo): return "undoLayout"
    case .layout(.display(let step)): return "display." + step.rawValue
    }
  }

  var movesWindowToDesktop: Bool {
    if case .desktop(_, true) = command { return true }
    return false
  }

  // Desktop switching belongs to Mission Control. Keep the optional
  // Command bindings available in the editor, switched off on first launch.
  static let switchIDs = Set(
    actions.compactMap { key -> String? in
      if case .desktop(_, false) = key.command { return key.id }
      return nil
    })

  // Version 1 files omit Shift-Command moves. Their meaning must stay
  // stable even when a newer installation starts with different keys.
  var classicMove: KeyChord? {
    guard !isSecondary, movesWindowToDesktop, let chord else { return nil }
    return KeyChord(code: chord.code, flags: cmdKey | shiftKey)
  }

  var legacyName: String {
    if case .desktop(let n, true) = command, !isSecondary { return "⌘⇧\(n)" }
    return name
  }

  var secondary: Hotkey {
    if case .layout(.focus(let direction)) = command {
      let i = direction.rawValue
      return Hotkey(
        code: [123, 125, 126, 124][i], flags: optionKey, name: "⌥" + ["←", "↓", "↑", "→"][i],
        command: command, isSecondary: true)
    }
    return Hotkey(unassigned: chord == nil ? name : actionID, command: command, isSecondary: true)
  }

  static let actions: [Hotkey] = {
    var result = [Hotkey]()
    func add(_ code: Int, _ flags: Int, _ name: String, _ command: Command) {
      result.append(Hotkey(code: code, flags: flags, name: name, command: command))
    }
    for (i, code) in numberCodes.enumerated() {
      add(code, controlKey | shiftKey, "⌃⇧\(i+1)", .desktop(i + 1, move: true))
    }
    for (i, code) in numberCodes.enumerated() {
      add(code, cmdKey, "⌘\(i+1)", .desktop(i + 1, move: false))
    }
    for d in Direction.allCases {
      let i = d.rawValue
      let letter = [4, 38, 40, 37][i]
      let label = ["H", "J", "K", "L"][i]
      add(letter, optionKey, "⌥" + label, .layout(.focus(d)))
      add(letter, optionKey | shiftKey, "⌥⇧" + label, .layout(.swap(d)))
    }
    add(49, optionKey | shiftKey, "⌥⇧Space", .layout(.toggle))
    let stack = controlKey | optionKey | shiftKey
    add(4, stack, "⌃⌥⇧H", .layout(.stack(left: true)))
    add(37, stack, "⌃⌥⇧L", .layout(.stack(left: false)))
    for size in TileResize.allCases {
      result.append(Hotkey(unassigned: size.rawValue.capitalized, command: .layout(.resize(size))))
    }
    result.append(Hotkey(unassigned: "Maximize or restore", command: .layout(.maximize)))
    result.append(Hotkey(unassigned: "Undo layout change", command: .layout(.undo)))
    for step in DisplayStep.allCases {
      result.append(
        Hotkey(unassigned: step.rawValue.capitalized + " display", command: .layout(.display(step)))
      )
    }
    result.append(Hotkey(unassigned: "Make primary", command: .layout(.makePrimary)))
    for layout in TileLayout.tilingLayouts {
      result.append(Hotkey(unassigned: layout.rawValue, command: .select(layout)))
    }
    result.append(Hotkey(unassigned: "Open Wahoo Settings", command: .settings))
    return result
  }()

  // Carbon assigns a fixed index to each slot, including unassigned ones.
  // Keep the 33 built-in combinations in their established order.
  static let all: [Hotkey] = {
    let slots = actions.flatMap { [$0, $0.secondary] }
    return slots.filter { $0.chord != nil } + slots.filter { $0.chord == nil }
  }()
}

// Register only the named combinations with Carbon. No global key listener.
final class Keyboard {
  private var active = [Int: KeyChord]()
  private let unbind: (Int32) -> Void
  var handle: ((LayoutAction) -> Void)?
  var desktop: ((Int, Bool) -> Void)?
  var select: ((TileLayout) -> Void)?
  var openSettings: (() -> Void)?
  var moveCount: Int { active.keys.filter { Hotkey.all[$0].movesWindowToDesktop }.count }
  var count: Int { active.count }

  init(unbind: @escaping (Int32) -> Void = unbindKey) { self.unbind = unbind }

  func press(_ index: Int) {
    guard active[index] != nil else { return }
    switch Hotkey.all[index].command {
    case .desktop(let number, let move): desktop?(number, move)
    case .layout(let action): handle?(action)
    case .select(let layout): select?(layout)
    case .settings: openSettings?()
    }
  }

  // Release every changed binding before registering any new ones. This
  // also permits exchanging two shortcuts in a single config edit.
  func register(
    disabled: Set<String> = Hotkey.switchIDs, shortcuts: [String: KeyChord] = [:],
    bind: (Int32, Int32, Int32) -> Int32 = bindKey
  )
    -> [String]
  {
    let keys = Hotkey.all
    for (index, old) in active {
      let key = keys[index]
      if disabled.contains(key.id) || old != (shortcuts[key.id] ?? key.chord) {
        unbind(Int32(index))
        active[index] = nil
      }
    }
    var conflicts = [String]()
    for (index, key) in keys.enumerated() where !disabled.contains(key.id) && active[index] == nil {
      guard let chord = shortcuts[key.id] ?? key.chord else { continue }
      let result = bind(Int32(chord.code), Int32(chord.flags), Int32(index))
      if result == 0 {
        active[index] = chord
      } else {
        conflicts.append(shortcuts[key.id]?.label ?? key.name)
      }
    }
    return conflicts
  }

  // The recorder temporarily releases Wahoo's registrations. Test a candidate
  // in an unused slot without dispatching it or changing the saved assignment.
  static func available(_ chord: KeyChord) -> Bool {
    let index = Int32(Hotkey.all.count)
    guard bindKey(Int32(chord.code), Int32(chord.flags), index) == 0 else { return false }
    unbindKey(index)
    return true
  }

  func close() {
    for index in active.keys { unbind(Int32(index)) }
    active.removeAll()
  }
}
