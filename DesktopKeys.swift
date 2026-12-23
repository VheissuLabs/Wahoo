import Cocoa

let numberCodes = [18, 19, 20, 21, 23, 22, 26, 28, 25]

// Never send Control-number if the user assigned it to something else.
func desktopKey(_ number: Int) -> Int? {
  guard (1...9).contains(number),
    let keys = CFPreferencesCopyAppValue(
      "AppleSymbolicHotKeys" as CFString,
      "com.apple.symbolichotkeys" as CFString) as? [String: Any],
    let key = keys[String(117 + number)] as? [String: Any], key["enabled"] as? Bool == true,
    let value = key["value"] as? [String: Any],
    let params = value["parameters"] as? [Int], params.count == 3,
    params[1] == numberCodes[number - 1], params[2] == Int(CGEventFlags.maskControl.rawValue)
  else { return nil }
  return params[1]
}

func focusUsingDesktopKey(_ number: Int) -> Bool {
  guard AXIsProcessTrusted(), let code = desktopKey(number) else { return false }
  guard let source = CGEventSource(stateID: .hidSystemState),
    let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: true),
    let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: false)
  else { return false }
  down.flags = .maskControl
  up.flags = .maskControl
  guard desktopSessionAvailable() else { return false }
  down.post(tap: .cghidEventTap)
  up.post(tap: .cghidEventTap)
  return true
}
