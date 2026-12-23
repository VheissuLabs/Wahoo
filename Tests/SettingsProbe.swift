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
func control(_ role: String, _ label: String) -> AXUIElement {
  let element = nodes(window).first { node in
    read(node, "AXRole") as? String == role
      && ["AXTitle", "AXDescription", "AXIdentifier"].contains {
        read(node, $0) as? String == label
      }
  }
  guard let element else {
    print("Could not find \(label)")
    exit(4)
  }
  return element
}
func press(_ role: String, _ label: String, action: String = kAXPressAction) {
  let element = control(role, label)
  guard AXUIElementPerformAction(element, action as CFString) == .success else {
    print("Could not press \(label)")
    exit(4)
  }
  Thread.sleep(forTimeInterval: 0.1)
}
func selectLayout(_ name: String) {
  press("AXButton", name)
  if name == "Pinwheel" {
    _ = control("AXRadioButton", "Clockwise")
    _ = control("AXRadioButton", "Mirrored")
    return
  }
  let directionLabels = ["Pinwheel direction", "Clockwise", "Mirrored"]
  for node in nodes(window) {
    guard let role = read(node, "AXRole") as? String,
      role == "AXStaticText" || role == "AXRadioButton"
    else { continue }
    for field in ["AXTitle", "AXDescription", "AXValue"] {
      if let label = read(node, field) as? String, directionLabels.contains(label) {
        print("Unexpected \(label) control with \(name) selected")
        exit(8)
      }
    }
  }
}
switch page {
case "Preview":
  let slider = control("AXSlider", "Preview windows")
  func check(_ count: Int) {
    guard read(slider, "AXValue") as? Int == count,
      read(slider, "AXValueDescription") as? String
        == (count == 1 ? "1 window" : "\(count) windows")
    else {
      print("Expected \(count) preview windows")
      exit(7)
    }
  }
  precondition(read(slider, "AXMinValue") as? Int == 1 && read(slider, "AXMaxValue") as? Int == 10)
  check(4)
  for value in (1...3).reversed() {
    press("AXSlider", "Preview windows", action: kAXDecrementAction)
    check(value)
  }
  for value in 2...10 {
    press("AXSlider", "Preview windows", action: kAXIncrementAction)
    check(value)
  }
case "Edges":
  press("AXRadioButton", "Per edge")
  press("AXRadioButton", "Pixels")
  for (index, side) in ["Top", "Right", "Bottom", "Left"].enumerated() {
    for _ in 0...index {
      press("AXIncrementor", "padding.\(side).step", action: kAXIncrementAction)
    }
    let field = control("AXTextField", "padding.\(side)")
    precondition(read(field, "AXValue") as? String == String(9 + index))
  }
case "Mirrored": press("AXRadioButton", "Mirrored")
case "Clockwise": press("AXRadioButton", "Clockwise")
case "DirectionOverride":
  selectLayout("Dwindle")
  selectLayout("Pinwheel")
  precondition(read(control("AXRadioButton", "Mirrored"), "AXValue") as? Int == 1)
case "Shared": press("AXRadioButton", "All")
case "PerEdge": press("AXRadioButton", "Per edge")
case "ResetSpacing": press("AXLink", "spacing.reset")
case "Layout":
  for name in ["Tall", "Wide", "Centered", "Pinwheel", "Dwindle"] {
    selectLayout(name)
  }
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
case "SearchRaycast":
  guard
    nodes(window).contains(where: {
      read($0, "AXValue") as? String == "Stack Window at Bottom Left"
    })
  else {
    print("Search did not reveal the requested command")
    exit(10)
  }
case "SearchStack":
  press("AXButton", "result.Stack in a lower corner")
  _ = control("AXButton", "Change Stack in a lower corner Bottom left")
case "SearchMaximize":
  _ = control("AXButton", "Change Arrange window Maximize or restore")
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
  _ = control("AXButton", "shortcut.second.stack.left")
  press("AXButton", "expand.Focus a window")
  _ = control("AXButton", "shortcut.focus.left")
  _ = control("AXButton", "shortcut.arrow.left")
  let first = control("AXCheckBox", "Focus a window Left")
  let second = control("AXCheckBox", "Secondary Focus a window Left")
  press("AXCheckBox", "Secondary Focus a window Left")
  precondition(read(first, "AXValue") as? Int == 1 && read(second, "AXValue") as? Int == 0)
  press("AXCheckBox", "Secondary Focus a window Left")
case "Record", "Assign", "Second": press("AXButton", "Save")
case "Duplicate", "Reserved", "Unavailable":
  let reason = [
    "Duplicate": "primary shortcut already uses", "Reserved": "Mission Control",
    "Unavailable": "another app is using",
  ][page]!
  guard
    nodes(window).contains(where: { (read($0, "AXValue") as? String)?.contains(reason) == true }),
    read(control("AXButton", "Save"), "AXEnabled") as? Bool == false
  else {
    print("Missing conflict warning on " + page)
    exit(11)
  }
  press("AXButton", "Cancel")
case "Clear", "ClearSecond":
  press("AXButton", "Clear Shortcut")
  press("AXButton", "Save")
case "SetupAccess": press("AXButton", "setup.access")
case "Preset": press("AXButton", "Apply Preset")
case "DesktopLayout": press("AXRadioButton", "Dwindle")
case "Tall", "Wide", "Centered": press("AXRadioButton", page)
case "PanesCancel", "PanesApply":
  press("AXRadioButton", "Right")
  press("AXRadioButton", "Bottom")
  press("AXSlider", "Tall primary width", action: kAXIncrementAction)
  press("AXSlider", "Wide primary height", action: kAXDecrementAction)
  press("AXSlider", "Centered primary width", action: kAXIncrementAction)
  press("AXButton", page == "PanesCancel" ? "Cancel" : "panes.apply")
case "PanesReset":
  press("AXButton", "panes.reset")
  press("AXButton", "panes.apply")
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
case "Raycast":
  for (name, title) in [
    ("Desktops and displays", "Move Window to Desktop 4"),
    ("Arrange windows", "Make Window Primary"),
    ("Layouts and Settings", "Open Wahoo Settings"),
  ] {
    press("AXButton", "raycast." + name)
    guard nodes(window).contains(where: { read($0, "AXValue") as? String == title }) else {
      print("Missing command in \(name)")
      exit(9)
    }
    press("AXButton", "raycast." + name)
  }
  precondition(read(control("AXCheckBox", "Enable Raycast commands"), "AXValue") as? Int == 0)
  press("AXCheckBox", "Enable Raycast commands")
case "Setup":
  press("AXButton", "setup.check")
  press("AXButton", "setup.shortcuts")
  press("AXButton", "expand.Focus a window")
case "General":
  press("AXCheckBox", "Show desktop number")
  press("AXButton", "page.Layout")
  press("AXButton", "Pinwheel")
default: exit(2)
}
