import Cocoa

// Exercise the shipped shell scripts and command-line client against an
// isolated receiver. The test copy never opens a user window or registers
// shortcuts. Its unique bundle ID keeps it separate from a running Wahoo.
@MainActor func checkScripts(_ input: String) throws {
  let manager = FileManager.default
  let id = "com.vheissulabs.wahoo.test." + UUID().uuidString
  let directory = manager.temporaryDirectory.appendingPathComponent("Wahoo tests " + id)
  try manager.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? manager.removeItem(at: directory) }
  let bundle = directory.appendingPathComponent("Wahoo.app")
  try manager.copyItem(at: URL(fileURLWithPath: input), to: bundle)
  let contents = bundle.appendingPathComponent("Contents")
  let scripts = contents.appendingPathComponent("Resources/Raycast")
  let executable = contents.appendingPathComponent("MacOS/Wahoo")
  let plist = contents.appendingPathComponent("Info.plist")
  func execute(_ url: URL, _ arguments: [String] = [], status: Int32 = 0) throws -> String {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = url
    process.arguments = arguments
    process.standardOutput = pipe
    try process.run()
    let deadline = Date().addingTimeInterval(15)
    while process.isRunning && Date() < deadline {
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
    }
    if process.isRunning { process.terminate() }
    process.waitUntilExit()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    guard process.terminationStatus == status else {
      print("\(url.lastPathComponent) exited \(process.terminationStatus). \(output)")
      exit(1)
    }
    return output
  }
  _ = try execute(
    URL(fileURLWithPath: "/usr/bin/plutil"),
    ["-replace", "CFBundleIdentifier", "-string", id, plist.path])
  _ = try execute(
    URL(fileURLWithPath: "/usr/bin/codesign"),
    ["--force", "--sign", "-", "--timestamp=none", bundle.path])
  let contentsOfScripts = try manager.contentsOfDirectory(atPath: scripts.path)
  let actions = RaycastAction.all
  func scriptName(_ action: RaycastAction) -> String {
    action.id == "layout.pinwheel" ? "wahoo-layout.fib.sh" : "wahoo-\(action.id).sh"
  }
  let keys = Hotkey.actions
  precondition(
    Set(actions.map(\.id)).count == actions.count
      && actions.count == keys.count + TileLayout.allCases.count + 5)
  precondition(
    actions.contains { $0.id == "makePrimary" && $0.operation == .shortcut(.layout(.makePrimary)) })
  precondition(
    Set(contentsOfScripts.filter { $0.hasSuffix(".sh") })
      == Set(actions.map(scriptName)))
  for layout in TileLayout.allCases {
    precondition(
      RaycastAction.named("current." + layout.actionID)?.operation == .desktopLayout(layout))
  }
  precondition(RaycastAction.named("current.layout.default")?.operation == .desktopLayout(nil))
  precondition(RaycastAction.named("title.float")?.operation == .titleRule(.float))
  precondition(RaycastAction.named("title.tile")?.operation == .titleRule(.tile))
  precondition(RaycastAction.named("title.reset")?.operation == .titleRule(nil))
  precondition(RaycastAction.named("togglePause")?.operation == .togglePause)
  let list = try execute(executable, ["--list-actions"])
  precondition(list == actions.map { "\($0.id)\t\($0.title)\n" }.joined())
  precondition(
    list.contains("layout.pinwheel\tUse Pinwheel Layout\n") && !list.contains("layout.fib"))
  let unknown = try execute(executable, ["--action", "wrong"], status: 2)
  precondition(unknown.contains("--list-actions"))
  var received = [RaycastAction]()
  var error: String?
  var server = ActionPort(name: id + ".actions") { action, reply in
    precondition(Thread.isMainThread)
    received.append(action)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { reply(error) }
  }
  precondition(server != nil)
  let legacy = try execute(executable, ["--action", "layout.fib"])
  precondition(legacy.isEmpty && received.map(\.operation) == [.shortcut(.select(.pinwheel))])
  received.removeAll()
  for action in actions {
    let url = scripts.appendingPathComponent(scriptName(action))
    let source = try String(contentsOf: url, encoding: .utf8)
    precondition(source.contains("# @raycast.title \(action.title)\n"))
    precondition(source.contains("# @raycast.mode silent\n"))
    let output = try execute(url)
    precondition(output.isEmpty && received == [action])
    received.removeAll()
  }
  let move = scripts.appendingPathComponent("wahoo-move.3.sh")
  error = "Resume Wahoo first."
  let refusal = try execute(move, status: 1)
  precondition(refusal == error! + "\n" && received.map(\.id) == ["move.3"])
  server = nil
  let stopped = try execute(move, status: 1)
  precondition(stopped.contains("enable commands"))
  print("All \(actions.count) Raycast scripts, action IDs, replies and disabled receiver passed")
}
