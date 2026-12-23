import Foundation

// Screen notifications arrive in bursts while a dock negotiates resolution,
// mirroring and sleep. Compare stable display identities across the whole burst.
struct DisplayChanges {
  enum Result: Equatable { case added, removed, replaced, unchanged }
  private var settled = Set<String>()
  private(set) var pending: Set<String>?
  private(set) var sleeping = false
  var settling: Bool { sleeping || pending != nil }

  mutating func start(_ ids: Set<String>) {
    settled = ids
    pending = nil
    sleeping = false
  }

  mutating func sleep() {
    sleeping = true
    pending = nil
  }

  mutating func wake() { sleeping = false }

  mutating func observe(_ ids: Set<String>) -> Bool {
    guard !sleeping, !ids.isEmpty else { return false }
    guard !settled.isEmpty else {
      start(ids)
      return false
    }
    if ids == settled && pending == nil { return false }
    pending = ids
    return true
  }

  mutating func finish(_ ids: Set<String>) -> Result? {
    guard !sleeping, !ids.isEmpty, pending == ids else { return nil }
    let previous = settled
    start(ids)
    if ids.count > previous.count { return .added }
    if ids.count < previous.count { return .removed }
    return ids == previous ? .unchanged : .replaced
  }
}
