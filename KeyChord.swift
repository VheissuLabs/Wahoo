import Cocoa

// Use physical Mac virtual key codes for Carbon and stable, readable names
// in a dotfile. In particular Option-H must stay H even when it types a glyph.
struct KeyChord: Hashable {
  let code: Int
  let flags: Int

  static let modifiers = [
    ("ctrl", controlKey, "⌃"), ("option", optionKey, "⌥"),
    ("shift", shiftKey, "⇧"), ("cmd", cmdKey, "⌘"),
  ]
  static let keys: [Int: String] = [
    0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v",
    10: "section", 11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t",
    18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
    27: "-", 28: "8", 29: "0", 30: "]", 31: "o", 32: "u", 33: "[", 34: "i", 35: "p",
    36: "return", 37: "l", 38: "j", 39: "'", 40: "k", 41: ";", 42: "\\", 43: ",",
    44: "/", 45: "n", 46: "m", 47: ".", 48: "tab", 49: "space", 50: "grave", 51: "delete",
    53: "escape", 64: "f17", 65: "padDecimal", 67: "padMultiply", 69: "padPlus", 71: "padClear",
    75: "padDivide", 76: "padEnter", 78: "padMinus", 79: "f18", 80: "f19", 81: "padEquals",
    82: "pad0", 83: "pad1", 84: "pad2", 85: "pad3", 86: "pad4", 87: "pad5", 88: "pad6",
    89: "pad7", 90: "f20", 91: "pad8", 92: "pad9", 96: "f5", 97: "f6", 98: "f7", 99: "f3",
    100: "f8", 101: "f9", 103: "f11", 105: "f13", 106: "f16", 107: "f14", 109: "f10",
    111: "f12", 113: "f15", 114: "help", 115: "home", 116: "pageUp", 117: "forwardDelete",
    118: "f4", 119: "end", 120: "f2", 121: "pageDown", 122: "f1",
    123: "left", 124: "right", 125: "down", 126: "up",
  ]

  init(code: Int, flags: Int) {
    self.code = code
    self.flags = flags
  }

  init?(event: NSEvent) {
    var flags = 0
    if event.modifierFlags.contains(.command) { flags |= cmdKey }
    if event.modifierFlags.contains(.option) { flags |= optionKey }
    if event.modifierFlags.contains(.shift) { flags |= shiftKey }
    if event.modifierFlags.contains(.control) { flags |= controlKey }
    self.init(code: Int(event.keyCode), flags: flags)
    if !isValid { return nil }
  }

  init?(_ text: String) {
    let words = text.lowercased().components(separatedBy: "+").map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    guard let last = words.last,
      let code = Self.keys.first(where: { $0.value.lowercased() == last })?.key
    else { return nil }
    var flags = 0
    for word in words.dropLast() {
      guard let bit = Self.modifiers.first(where: { $0.0 == word })?.1, flags & bit == 0 else {
        return nil
      }
      flags |= bit
    }
    self.init(code: code, flags: flags)
    if !isValid { return nil }
  }

  private var isValid: Bool {
    guard let key = Self.keys[code] else { return false }
    let function = key.first == "f" && Int(key.dropFirst()) != nil
    return flags & (cmdKey | controlKey | optionKey) != 0 || function
  }

  // Wahoo posts these exact events to Mission Control after a move. Capturing
  // one here would intercept the switch and could trigger another action.
  var usedByMissionControl: Bool { flags == controlKey && numberCodes.contains(code) }

  var text: String {
    let mods = Self.modifiers.filter { flags & $0.1 != 0 }.map { $0.0 }
    return (mods + [Self.keys[code]!]).joined(separator: "+")
  }

  var label: String {
    let mods = Self.modifiers.filter { flags & $0.1 != 0 }.map { $0.2 }.joined()
    let glyphs = [
      123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 48: "⇥", 51: "⌫", 53: "⎋", 49: "Space",
    ]
    let name = Self.keys[code]!
    return mods + (glyphs[code] ?? (name.count <= 3 ? name.uppercased() : name.capitalized))
  }
}
