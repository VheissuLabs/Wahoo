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
    "Use the ID in `shortcuts` or `disabledKeys`. Wahoo and Raycast can both invoke the same action. The two focus groups share four Raycast commands.",
    "",
    "[Edit a shortcut](shortcuts.md) · [Configure Wahoo](configuration.md) · [Connect Raycast](raycast.md)",
    "",
  ]
  var commands = [String]()
  for group in ShortcutGroup.allCases {
    lines += [
      "## " + group.rawValue, "",
      "| ID | Default | Shortcut text | Raycast command |",
      "| --- | --- | --- | --- |",
    ]
    for key in group.keys {
      let id = group == .arrows ? key.id.replacingOccurrences(of: "arrow.", with: "focus.") : key.id
      guard let action = RaycastAction.named(id), action.operation == .command(key.command) else {
        preconditionFailure("Missing action for \(key.id)")
      }
      let label = key.chord?.label ?? "Unassigned"
      let text = key.chord.map { "`\($0.text)`" } ?? "—"
      lines.append("| `\(key.id)` | \(label) | \(text) | \(action.title) |")
      commands.append(action.id)
    }
    lines.append("")
  }
  lines += [
    "## More Raycast and command line actions", "",
    "These actions have no built-in Wahoo key. You can give them hotkeys in Raycast.",
    "", "| Action ID | Raycast command |", "| --- | --- |",
  ]
  for action in RaycastAction.all where !commands.contains(action.id) {
    lines.append("| `\(action.id)` | \(action.title) |")
  }
  lines += [
    "", "## Supported keys", "",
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
