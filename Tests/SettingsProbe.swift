import Cocoa

// The probe can only press controls in a hidden fixture owned by its
// immediate parent. No mouse movement, focus change or real preferences.
let args = CommandLine.arguments
guard args.count == 3, let pid = pid_t(args[1]), pid == getppid() else { exit(2) }
let page = args[2]
let parent = AXUIElementCreateApplication(pid)
func read(_ node: AXUIElement, _ field: String) -> CFTypeRef? {
  var result: CFTypeRef?
  if AXUIElementCopyAttributeValue(node, field as CFString, &result) != .success { return nil }
  return result
}
var fixture: AXUIElement?
for _ in 0..<40 {
  let windows = read(parent, "AXWindows") as? [AXUIElement]
  fixture = windows?.first { read($0, "AXTitle") as? String == "Wahoo Settings Fixture" }
  if fixture != nil { break }
  Thread.sleep(forTimeInterval: 0.02)
}
guard let window = fixture else {
  print("No Settings fixture in test process")
  exit(3)
}
func nodes(_ element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
  guard depth < 14 else { return [] }
  let children = read(element, "AXChildren") as? [AXUIElement] ?? []
  return [element] + children.flatMap { nodes($0, depth: depth + 1) }
}
func press(_ role: String, _ label: String, action: String = kAXPressAction) {
  let element = nodes(window).first { node in
    read(node, "AXRole") as? String == role
      && ["AXTitle", "AXDescription", "AXIdentifier"].contains {
        read(node, $0) as? String == label
      }
  }
  guard let element, AXUIElementPerformAction(element, action as CFString) == .success
  else {
    print("Could not press \(label)")
    exit(4)
  }
  Thread.sleep(forTimeInterval: 0.1)
}
switch page {
case "Layout":
  press("AXButton", "Dwindle")
  press("AXRadioButton", "5")
  press("AXCheckBox", "Resize tiles")
  let wells = nodes(window).filter { read($0, "AXRole") as? String == "AXColorWell" }
  guard wells.count == 1 else {
    print("Expected one shared outline color well, found \(wells.count)")
    exit(5)
  }
  press("AXLink", "Reset Color")
  press("AXSlider", "Outline opacity", action: kAXDecrementAction)
  press("AXCheckBox", "Hide focus outline for a single window")
  press("AXCheckBox", "Show focused window outline")
  press("AXCheckBox", "Show drop target outline")
case "Window Rules": press("AXRadioButton", "Tile")
case "Shortcuts":
  press("AXCheckBox", "Switch desktops")
  press("AXButton", "expand.Stack in a lower corner")
  let actions = nodes(window).compactMap { read($0, "AXDescription") as? String }
  for side in ["left", "right"] {
    guard actions.contains("Change Stack in a lower corner Bottom " + side) else {
      print("Missing shortcut recorder button for bottom \(side)")
      exit(6)
    }
  }
case "Record", "Assign": press("AXButton", "Save")
case "Clear":
  press("AXButton", "Clear Shortcut")
  press("AXButton", "Save")
case "SetupAccess": press("AXButton", "setup.access")
case "Preset": press("AXButton", "Apply Preset")
case "DesktopLayout": press("AXRadioButton", "Dwindle")
case "LayoutDefaults": press("AXButton", "Use Default for All")
case "Import", "Reset": press("AXButton", "config.confirm")
case "Issue": press("AXButton", "status.issue")
case "Access": press("AXButton", "issue.access")
case "Reload": press("AXButton", "issue.reload")
case "CheckLayout": press("AXButton", "issue.checkLayout")
case "CopySummary": press("AXButton", "diagnostics.copy")
case "CloseSummary": press("AXButton", "Done")
case "Cancel": press("AXButton", "Cancel")
case "Restore":
  press("AXButton", "Restore Default")
  press("AXButton", "Save")
case "Raycast": press("AXCheckBox", "Enable Raycast commands")
case "Setup":
  press("AXButton", "setup.check")
  press("AXButton", "setup.shortcuts")
  press("AXButton", "expand.Focus a window")
case "General":
  press("AXCheckBox", "Show desktop number")
  press("AXButton", "page.Layout")
  press("AXButton", "Fib")
default: exit(2)
}
