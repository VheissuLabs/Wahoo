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
  if name == "Scroll" {
    press("AXRadioButton", "Full Width")
    press("AXRadioButton", "Columns")
  }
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
case "Back", "Forward":
  precondition(read(control("AXButton", page), "AXEnabled") as? Bool == true)
  press("AXButton", page)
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
case "SpacingOff", "SpacingOn":
  let on = page == "SpacingOn"
  press("AXCheckBox", "spacing.enabled")
  precondition(read(control("AXCheckBox", "spacing.enabled"), "AXValue") as? Int == (on ? 1 : 0))
  let choices = nodes(window).filter {
    read($0, "AXRole") as? String == "AXRadioButton"
      && read($0, "AXDescription") as? String == "Match macOS"
  }
  precondition(choices.count == (on ? 1 : 0))
case "MatchMac", "CustomSpacing":
  let custom = page == "CustomSpacing"
  let mode = custom ? "Custom" : "Match macOS"
  press("AXRadioButton", mode)
  precondition(read(control("AXRadioButton", mode), "AXValue") as? Int == 1)
  let ids = nodes(window).compactMap { read($0, "AXIdentifier") as? String }
  for id in ["padding.Top", "padding.Bottom", "padding.Left", "padding.Right", "spacing.reset"] {
    precondition(ids.contains(id) == custom, "Unexpected visibility for " + id)
  }
case "ResetSpacing": press("AXButton", "spacing.reset")
case "Layout":
  for name in ["Tall", "Wide", "Centered", "Scroll", "Pinwheel", "Dwindle"] {
    selectLayout(name)
  }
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
  let identifiers = nodes(window).compactMap { read($0, "AXIdentifier") as? String }
  for id in ["toggleFloat", "settings"] {
    for prefix in ["shortcut.", "shortcut.second."] {
      precondition(
        identifiers.filter { $0 == prefix + id }.count == 1, "Expected one " + prefix + id)
    }
  }
  for name in ["Toggle floating", "Wahoo Settings", "Open Settings"] {
    precondition(!identifiers.contains("expand." + name), "Duplicate disclosure for " + name)
  }
  let floating = control("AXCheckBox", "Toggle floating")
  press("AXCheckBox", "Toggle floating")
  precondition(read(floating, "AXValue") as? Int == 0)
  press("AXCheckBox", "Toggle floating")
  precondition(read(floating, "AXValue") as? Int == 1)
  let desktops = control("AXCheckBox", "Switch desktops")
  precondition(read(desktops, "AXValue") as? Int == 0)
  precondition(read(control("AXCheckBox", "Move window and follow"), "AXValue") as? Int == 1)
  press("AXCheckBox", "Switch desktops")
  precondition(read(control("AXCheckBox", "Switch desktops"), "AXValue") as? Int == 1)
  press("AXCheckBox", "Switch desktops")
  precondition(read(control("AXCheckBox", "Switch desktops"), "AXValue") as? Int == 0)
  press("AXDisclosureTriangle", "expand.Stack in a lower corner")
  let actions = nodes(window).compactMap { read($0, "AXDescription") as? String }
  for side in ["left", "right"] {
    guard actions.contains("Change Stack in a lower corner Bottom " + side) else {
      print("Missing shortcut recorder button for bottom \(side)")
      exit(6)
    }
  }
  _ = control("AXButton", "shortcut.second.stack.left")
  press("AXDisclosureTriangle", "expand.Focus a window")
  _ = control("AXButton", "shortcut.focus.left")
  _ = control("AXButton", "shortcut.arrow.left")
  // Multiple expanded groups share one set of column labels.
  // AppKit can expose a heading as a label instead of a string value.
  let labels = nodes(window).filter { node in
    let role = read(node, "AXRole") as? String
    return role == "AXHeading" || role == "AXStaticText"
  }.map { node in
    Set(["AXTitle", "AXDescription", "AXValue"].compactMap { read(node, $0) as? String })
  }
  for name in ["Action", "Primary", "Secondary", "Toggle floating", "Open Settings"] {
    guard labels.filter({ $0.contains(name) }).count == 1 else {
      print("Expected a single label for \(name). Found \(labels)")
      exit(6)
    }
  }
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
case let request where request.hasPrefix("DesktopLayout."):
  let choice = String(request.dropFirst("DesktopLayout.".count))
  press("AXPopUpButton", "desktop.layout.3")
  press("AXMenuItem", choice)
  for _ in 0..<30 {
    let value = read(control("AXPopUpButton", "desktop.layout.3"), "AXValue") as? String
    if value == choice { exit(0) }
    Thread.sleep(forTimeInterval: 0.04)
  }
  print("Desktop layout did not change to " + choice)
  exit(4)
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
case "LayoutDefaults": press("AXButton", "desktops.reset")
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
case "MemoryStay", "MemoryReturn", "MemoryFollow":
  precondition(read(control("AXRadioButton", "Keep it where it opens"), "AXValue") as? Int == 1)
  if page == "MemoryReturn" {
    press("AXRadioButton", "Return when safe")
  } else if page == "MemoryFollow" {
    press("AXRadioButton", "Return and follow")
  }
  press("AXButton", "memory.confirm")
case "MemoryOff":
  precondition(
    read(control("AXPopUpButton", "memory.return"), "AXValue") as? String == "Return and follow")
  _ = control("AXButton", "memory.forget")
  press("AXCheckBox", "Remember window arrangements")
  _ = control("AXButton", "memory.forget")
case "Raycast":
  let steps = nodes(window).flatMap { node in
    ["AXDescription", "AXTitle", "AXValue"].compactMap { read(node, $0) as? String }
  }.joined(separator: " ")
  for label in ["Script Commands", "Script Folders", "⇧⌘G", "Open Wahoo Settings"] {
    precondition(steps.contains(label), "Missing Raycast step \(label)")
  }
  for (name, title) in [
    ("Desktops and displays", "Move Window to Desktop 4"),
    ("Arrange windows", "Make Window Primary"),
    ("Current desktop layout", "Float Current Desktop"),
    ("Window rules", "Reset This Title Rule"),
    ("Layouts and Settings", "Open Wahoo Settings"),
  ] {
    press("AXDisclosureTriangle", "raycast." + name)
    guard nodes(window).contains(where: { read($0, "AXValue") as? String == title }) else {
      print("Missing command in \(name)")
      exit(9)
    }
    press("AXDisclosureTriangle", "raycast." + name)
  }
  precondition(read(control("AXCheckBox", "Enable Raycast commands"), "AXValue") as? Int == 0)
  press("AXCheckBox", "Enable Raycast commands")
case "Setup":
  press("AXButton", "setup.check")
  press("AXButton", "setup.shortcuts")
  press("AXDisclosureTriangle", "expand.Focus a window")
case "Appearance":
  let wells = nodes(window).filter { read($0, "AXRole") as? String == "AXColorWell" }
  guard wells.count == 1 else {
    print("Expected one shared outline color well, found \(wells.count)")
    exit(5)
  }
  press("AXButton", "Reset Color")
  press("AXSlider", "Outline opacity", action: kAXDecrementAction)
  press("AXCheckBox", "Hide focus outline for a single window")
  press("AXCheckBox", "Show focused window outline")
  press("AXCheckBox", "Show drop target outline")
case "General":
  press("AXCheckBox", "Resize tiles")
  press("AXCheckBox", "Drag to maximize")
  press("AXCheckBox", "Double-click to maximize")

  press("AXCheckBox", "Show desktop number")
  let row = nodes(window).first { row in
    read(row, "AXRole") as? String == "AXRow"
      && nodes(row).contains { read($0, "AXIdentifier") as? String == "page.Layout" }
  }!
  precondition(
    AXUIElementSetAttributeValue(row, "AXSelected" as CFString, kCFBooleanTrue) == .success)
  Thread.sleep(forTimeInterval: 0.16)
  press("AXButton", "Pinwheel")
default: exit(2)
}
