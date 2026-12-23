import Cocoa

enum LayoutAction: Equatable {
  case focus(Direction)
  case swap(Direction)
  case toggle
}

struct Hotkey: Equatable {
  enum Command: Equatable {
    case desktop(Int, move: Bool)
    case layout(LayoutAction)
  }
  let code: Int
  let flags: Int
  let name: String
  let command: Command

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
    return result
  }()
}

// Register only the named combinations with Carbon. No global key listener.
final class Keyboard {
  private var active = [Int: Hotkey]()
  var handle: ((LayoutAction) -> Void)?
  var desktop: ((Int, Bool) -> Void)?
  var moveCount: Int { active.keys.filter { $0 < 9 }.count }
  var count: Int { active.count }

  func press(_ index: Int) {
    guard let command = active[index]?.command else { return }
    switch command {
    case .desktop(let number, let move): desktop?(number, move)
    case .layout(let action): handle?(action)
    }
  }

  func register(disabled: Set<String> = [], bind: (Int32, Int32, Int32) -> Int32 = bindKey)
    -> [String]
  {
    var conflicts = [String]()
    for (index, binding) in Hotkey.all.enumerated() {
      if disabled.contains(binding.name) {
        if active.removeValue(forKey: index) != nil { unbindKey(Int32(index)) }
        continue
      }
      guard active[index] == nil else { continue }
      let result = bind(Int32(binding.code), Int32(binding.flags), Int32(index))
      if result == 0 { active[index] = binding } else { conflicts.append(binding.name) }
    }
    return conflicts
  }

  func close() {
    for index in active.keys { unbindKey(Int32(index)) }
    active.removeAll()
  }
}
