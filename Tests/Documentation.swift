import Foundation

// Render from the actual command registry. A stale reference or an invalid
// copy-and-paste example should fail the same test run as a broken binding.
func checkReference(write: Bool = false) throws {
  let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
  let docs = root.appendingPathComponent("docs")
  let defaults = try Configuration().encoded()
  let reference = docs.appendingPathComponent("reference.md")
  let example = docs.appendingPathComponent("config.example.json")
  var lines = [
    "# Action reference", "",
    "Use either ID in `shortcuts` or `disabledKeys`. Both slots run the same action. Focus keeps the existing `arrow.*` IDs for its second shortcuts. For the command line or Raycast, use the primary ID or the command name.",
    "",
    "[Edit a shortcut](shortcuts.md) · [Configure Wahoo](configuration.md) · [Connect Raycast](raycast.md)",
    "",
    "These are the defaults for a new installation of Wahoo 0.8.1 or later. Mission Control handles **⌃1–9**. Wahoo’s optional **⌘1–9** bindings start off. Existing configurations keep their saved keys, including the [Classic defaults](shortcuts.md#start-from-a-preset).",
    "",
  ]
  var commands = [String]()
  for group in ShortcutGroup.allCases {
    lines += [
      "## " + group.rawValue, "",
      "| Raycast command | Primary ID | Primary default | Secondary ID | Secondary default |",
      "| --- | --- | --- | --- | --- |",
    ]
    for key in group.actions {
      let second = key.secondary
      guard let action = RaycastAction.named(key.id), action.operation == .shortcut(key.command),
        second.command == key.command
      else {
        preconditionFailure("Missing action for \(key.id)")
      }
      func binding(_ slot: Hotkey) -> String {
        guard let chord = slot.chord else { return "Unassigned" }
        let disabled = Preferences().disabledKeys.contains(slot.id) ? " · off" : ""
        return "\(chord.label) (`\(chord.text)`)\(disabled)"
      }
      lines.append(
        "| \(action.title) | `\(key.id)` | \(binding(key)) | `\(second.id)` | \(binding(second)) |")
      commands.append(action.id)
    }
    lines.append("")
  }
  lines += [
    "## Additional Raycast and command-line actions", "",
    "These commands have no Wahoo shortcut slots. Assign hotkeys in Raycast.", "",
    "| Raycast command | Command ID |", "| --- | --- |",
  ]
  for action in RaycastAction.all {
    if case .shortcut = action.operation { continue }
    lines.append("| \(action.title) | `\(action.id)` |")
    commands.append(action.id)
  }
  lines.append("")
  precondition(commands.sorted() == RaycastAction.all.map(\.id).sorted())
  lines += [
    "## Supported keys", "",
    "Use `ctrl`, `option`, `shift` and `cmd` as modifiers. The key names below use physical Mac key positions.",
    "", KeyChord.keys.values.sorted().map { "`\($0)`" }.joined(separator: " "), "",
    "<!-- Generated with make reference. -->", "",
  ]
  let referenceData = Data(lines.joined(separator: "\n").utf8)
  if write {
    try referenceData.write(to: reference, options: .atomic)
    try defaults.write(to: example, options: .atomic)
    print("Updated docs/reference.md and docs/config.example.json")
    return
  }
  let expected = try Data(contentsOf: example)
  let table = try Data(contentsOf: reference)
  guard defaults == expected && table == referenceData else {
    preconditionFailure("Run make reference and review the new shortcuts and defaults in docs/.")
  }
  let decoded = try Configuration.decode(expected)
  precondition(decoded == Configuration())
  let fields = try JSONSerialization.jsonObject(with: defaults) as! [String: Any]
  let guide = try String(
    contentsOf: docs.appendingPathComponent("configuration.md"), encoding: .utf8)
  for field in fields.keys {
    precondition(guide.contains("`\(field)`"), "Document the setting \(field) in configuration.md")
  }
  let files = try FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)
  var samples = 0
  for file in files + [root.appendingPathComponent("README.md")] where file.pathExtension == "md" {
    let text = try String(contentsOf: file, encoding: .utf8)
    for block in text.components(separatedBy: "```json\n").dropFirst() {
      let json = block.components(separatedBy: "\n```")[0]
      _ = try Configuration.decode(Data(json.utf8))
      samples += 1
    }
  }
  precondition(samples > 0)
  print("Documented defaults, command reference and \(samples) configuration examples passed")
}
