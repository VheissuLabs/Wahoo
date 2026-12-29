import Cocoa

// Deliberately test-only. No AX handles, running applications, rules from disk,
// live display geometry or window writes are involved in a replay.
enum DiagnosticReplay {
  struct Scenario: Decodable {
    struct Surface: Decodable {
      enum Owner: String, Decodable { case dock, windowManager }
      let owner: Owner
      let layer: Int
      let visible: Bool
      let displaySized: Bool

      var isOverview: Bool {
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let frame = displaySized ? screen : screen.insetBy(dx: 10, dy: 10)
        let row: NSDictionary = [
          kCGWindowNumber: ID(1), kCGWindowLayer: layer,
          kCGWindowOwnerName: owner == .dock ? "Dock" : "WindowManager",
          kCGWindowIsOnscreen: visible, kCGWindowBounds: frame.dictionaryRepresentation,
        ]
        return Inventory.overviewSurface(
          row, screens: [Region(display: "fixture", bounds: screen, area: screen)]) != nil
      }
    }
    struct Desktop: Decodable {
      enum Window: String, Decodable { case unchecked, missing, excluded, fixed, float, tile }
      let layout: TileLayout
      let windows: [Window]
      let deferred: Bool
    }
    let surfaces: [Surface]
    let desktops: [Desktop]
  }
  enum Failure: Error { case invalidScenario, tooLarge }
  enum Outcome: Equatable, CustomStringConvertible {
    case overview, inspect
    case planned(targets: Int, deferred: Int)
    var description: String {
      switch self {
      case .overview: return "Pause for Mission Control"
      case .inspect: return "Continue to Accessibility inspection"
      case .planned(let targets, let deferred):
        return "Tile targets \(targets) · deferred desktops \(deferred)"
      }
    }
  }

  static func decode(_ data: Data) throws -> Scenario {
    guard data.count <= 262144 else { throw Failure.tooLarge }
    guard let value = try? JSONDecoder().decode(Scenario.self, from: data)
    else { throw Failure.invalidScenario }
    guard value.desktops.count <= 64,
      value.desktops.allSatisfy({ $0.windows.count <= 256 })
    else { throw Failure.tooLarge }
    return value
  }

  static func replay(_ scan: Scenario) -> Outcome {
    if scan.surfaces.contains(where: \.isOverview) { return .overview }
    var targets = 0
    var deferred = 0
    for desktop in scan.desktops {
      if desktop.windows.contains(.unchecked) { return .inspect }
      let key = BoardKey(display: "fixture", space: 1)
      let area = CGRect(x: 0, y: 0, width: 1920, height: 1080)
      var scene = TileSnapshot(
        areas: [key: area], windows: [], owners: [:], focused: nil,
        displays: [key.display: area], active: [key])
      var engine = TileEngine(layout: desktop.layout)
      var rows = [WindowRow]()
      var inspected = Set<ID>()
      for (index, kind) in desktop.windows.enumerated() {
        let ref = WindowRef(id: ID(index + 1), pid: Int32(index + 1))
        let name = WindowName(app: "Fixture \(index)", bundle: "", title: "")
        rows.append(
          WindowRow(ref: ref, app: name.app, bundle: "", board: key, frame: area, visible: true))
        if kind == .missing { continue }
        inspected.insert(ref.id)
        if kind == .excluded { continue }
        if kind == .float { engine.rules.set(.float, for: name, byTitle: false) }
        scene.owners[ref.id] = ref.pid
        scene.windows.append(
          TileWindow(
            id: ref.id, pid: ref.pid, name: name, board: key,
            frame: area, resizable: kind != .fixed, visible: true))
      }
      var coverage = WindowCoverage()
      scene.incomplete = coverage.incomplete(rows: rows, active: scene.active, inspected: inspected)
      // Simulate a deferral caused solely by a hidden window.
      if desktop.deferred && !desktop.windows.contains(.missing) { scene.incomplete.insert(key) }
      _ = engine.arrange(scene)
      targets += engine.targets.count
      deferred += scene.incomplete.count
    }
    return .planned(targets: targets, deferred: deferred)
  }

  static func check() throws {
    let cases: [(String, Outcome)] = [
      ("idle-dock", .inspect), ("tahoe-overview", .overview), ("overview", .overview),
      ("partial", .planned(targets: 0, deferred: 1)),
      ("recovered", .planned(targets: 2, deferred: 0)),
    ]
    for (name, expected) in cases {
      let data = try Data(contentsOf: URL(fileURLWithPath: "Tests/Diagnostics/\(name).json"))
      let scenario = try decode(data)
      precondition(replay(scenario) == expected, name)
    }
    precondition((try? decode(Data("{}".utf8))) == nil)
    print("Synthetic replay passed for idle Dock, two overviews, missing AX and recovery")
  }
}
