import Foundation

struct Desktop: Equatable {
  let id: UInt64
  let number: Int?
  let display: Int
  let active: Bool
  var uuid: UUID?
  var ordinary: Bool { number != nil }

  // SkyLight lists fullscreen Spaces alongside ordinary desktops. Mission
  // Control numbers only the latter, continuing across display groups.
  // Keep unnumbered Spaces so we can still identify a fullscreen source.
  static func indexed(_ groups: [[String: Any]]) -> [Desktop]? {
    var result = [Desktop]()
    var number = 0
    for (display, group) in groups.enumerated() {
      guard let spaces = group["Spaces"] as? [[String: Any]],
        let current = group["Current Space"] as? [String: Any],
        let activeID = current["id64"] as? UInt64
      else { return nil }
      for space in spaces {
        guard let id = space["id64"] as? UInt64, id != 0, let type = space["type"] as? Int
        else { return nil }
        if type == 0 { number += 1 }
        result.append(
          Desktop(
            id: id, number: type == 0 ? number : nil, display: display, active: id == activeID,
            uuid: (space["uuid"] as? String).flatMap(UUID.init(uuidString:))))
      }
    }
    return result
  }
}

struct DesktopWindow: Equatable {
  let id: ID
  let spaces: [UInt64]
  let onscreen: Bool
}

enum MovePlan: Equatable {
  case single(ID)
  case individual(ID)
  case unavailable(String)
}

func planMove(_ windows: [DesktopWindow], desktops: [Desktop], destination: Desktop, pinned: Bool)
  -> MovePlan
{
  guard destination.ordinary, destination.id > 0 else { return .unavailable("Desktop unavailable") }
  guard let front = windows.first(where: { $0.onscreen }) else {
    return .unavailable("No visible window")
  }
  guard front.spaces.count == 1, let source = desktops.first(where: { $0.id == front.spaces[0] }),
    source.ordinary, source.active
  else { return .unavailable("Window is fullscreen or on multiple Spaces") }
  guard !pinned else { return .unavailable("App assigned in Dock") }
  guard source.display == destination.display else {
    return .unavailable("Choose a desktop on this display")
  }
  guard windows.count == 1 else { return .individual(front.id) }
  return .single(front.id)
}

func waitUntil(_ check: () -> Bool) -> Bool {
  for _ in 0..<50 {
    if check() { return true }
    Thread.sleep(forTimeInterval: 0.02)
  }
  return check()
}

// Assigning zero immediately releases the process assignment. Future windows
// must follow the user's active Space, not the previous move's destination.
func relocateSingleWindow(_ destination: UInt64, assign: (UInt64) -> Int32, arrived: () -> Bool)
  -> String?
{
  guard destination != 0 else { return "Desktop unavailable" }
  let error = assign(destination)
  guard error == 0 else { return "Move failed (\(error))" }
  if assign(0) != 0 && assign(0) != 0 { return "Could not release app assignment" }
  return waitUntil(arrived) ? nil : "Move unconfirmed"
}
