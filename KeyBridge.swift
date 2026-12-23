import Cocoa

struct Hotkey: Equatable, Identifiable {
  enum Command: Equatable {
    case desktop(Int, move: Bool)
    case layout(LayoutAction)
    case select(TileLayout)
  }
  let chord: KeyChord?
  let name: String
  let command: Command

  init(code: Int, flags: Int, name: String, command: Command) {
    chord = KeyChord(code: code, flags: flags)
    self.name = name
    self.command = command
  }

  init(unassigned name: String, command: Command) {
    chord = nil
    self.name = name
    self.command = command
  }

  var isArrow: Bool { chord.map { (123...126).contains($0.code) } ?? false }

  var id: String {
    switch command {
    case .select(let layout): return layout.actionID
    case .desktop(let number, let move): return (move ? "move." : "desktop.") + String(number)
    case .layout(.focus(let direction)):
      return (isArrow ? "arrow." : "focus.") + String(describing: direction)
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

  static let all: [Hotkey] = {
    var result = [Hotkey]()
    func add(_ code: Int, _ flags: Int, _ name: String, _ command: Command) {
      result.append(Hotkey(code: code, flags: flags, name: name, command: command))
    }
    for (i, code) in numberCodes.enumerated() {
      add(code, cmdKey | shiftKey, "⌘⇧\(i+1)", .desktop(i + 1, move: true))
    }
    for (i, code) in numberCodes.enumerated() {
      add(code, cmdKey, "⌘\(i+1)", .desktop(i + 1, move: false))
    }
    for d in Direction.allCases {
      let i = d.rawValue
      let letter = [4, 38, 40, 37][i]
      let arrow = [123, 125, 126, 124][i]
      let label = ["H", "J", "K", "L"][i]
      add(letter, optionKey, "⌥" + label, .layout(.focus(d)))
      add(arrow, optionKey, "⌥" + ["←", "↓", "↑", "→"][i], .layout(.focus(d)))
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
    for layout in TileLayout.allCases {
      result.append(Hotkey(unassigned: layout.rawValue, command: .select(layout)))
    }
    return result
  }()
}

// Register only the named combinations with Carbon. No global key listener.
final class Keyboard {
  private var active = [Int: KeyChord]()
  private let unbind: (Int32) -> Void
  var handle: ((LayoutAction) -> Void)?
  var desktop: ((Int, Bool) -> Void)?
  var select: ((TileLayout) -> Void)?
  var moveCount: Int { active.keys.filter { $0 < 9 }.count }
  var count: Int { active.count }

  init(unbind: @escaping (Int32) -> Void = unbindKey) { self.unbind = unbind }

  func press(_ index: Int) {
    guard active[index] != nil else { return }
    switch Hotkey.all[index].command {
    case .desktop(let number, let move): desktop?(number, move)
    case .layout(let action): handle?(action)
    case .select(let layout): select?(layout)
    }
  }

  // Release every changed binding before registering any new ones. This
  // also permits exchanging two shortcuts in a single config edit.
  func register(
    disabled: Set<String> = [], shortcuts: [String: KeyChord] = [:],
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
