import Darwin
import Foundation

// One home per unambiguous app in each display setup. Keep several groups
// of tiles so closing an app for the day doesn't erase the split it left.
struct WorkspaceArchive: Codable, Equatable {
  struct Home: Codable, Equatable {
    let app: String
    let desktop: WorkspaceDesktop
    let floating: WorkspaceFrame?
  }

  struct Profile: Codable, Equatable {
    static let maxHomes = 128
    static let maxLayouts = 64
    let setup: WorkspaceSetup
    var homes = [Home]()
    var layouts = [WorkspaceLayout]()

    mutating func remember(_ home: Home) {
      if let i = homes.firstIndex(where: { $0.app == home.app }) {
        guard homes[i] != home else { return }
        homes.remove(at: i)
      }
      homes.insert(home, at: 0)
      if homes.count > Self.maxHomes { homes.removeLast() }
    }

    mutating func remember(_ layout: WorkspaceLayout) {
      if let i = layouts.firstIndex(where: { $0.matches(layout) }) {
        guard layouts[i] != layout else { return }
        layouts.remove(at: i)
      }
      layouts.insert(layout, at: 0)
      if layouts.count > Self.maxLayouts { layouts.removeLast() }
    }

    var valid: Bool {
      let displays = Set(setup.displays)
      return !displays.isEmpty && displays.count <= 16 && displays.sorted() == setup.displays
        && displays.allSatisfy { !$0.isEmpty && $0.utf8.count <= 128 }
        && homes.count <= Self.maxHomes && layouts.count <= Self.maxLayouts
        && Set(homes.map(\.app)).count == homes.count
        && homes.allSatisfy {
          validWorkspaceApp($0.app) && displays.contains($0.desktop.display)
            && $0.floating?.valid != false
        }
        && layouts.allSatisfy { displays.contains($0.desktop.display) && $0.valid }
    }
  }

  static let maxProfiles = 8
  var version = 1
  var profiles = [Profile]()

  var valid: Bool {
    version == 1 && profiles.count <= Self.maxProfiles
      && Set(profiles.map(\.setup)).count == profiles.count && profiles.allSatisfy(\.valid)
  }

  mutating func remember(_ profile: Profile) {
    guard !profile.homes.isEmpty || !profile.layouts.isEmpty else { return }
    profiles.removeAll { $0.setup == profile.setup }
    profiles.insert(profile, at: 0)
    if profiles.count > Self.maxProfiles { profiles.removeLast() }
  }
}

// A private directory outside the portable configuration. Development
// builds and tests must never learn from or change a production workspace.
struct WorkspaceStore {
  let url: URL
  private static let limit = 8 * 1_024 * 1_024
  private enum Problem: Error { case invalid, unavailable }

  static var local: Self {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let development = Bundle.main.object(forInfoDictionaryKey: "WahooDevelopmentBuild") as? Bool
    let folder = development == true ? "Wahoo/Development" : "Wahoo"
    return Self(url: base.appendingPathComponent(folder + "/WorkspaceMemory/arrangements.json"))
  }

  var exists: Bool {
    var info = stat()
    return lstat(url.path, &info) == 0
  }

  private func checkDirectory() throws {
    var info = stat()
    let folder = url.deletingLastPathComponent()
    guard lstat(folder.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
      info.st_uid == geteuid(), info.st_mode & 0o077 == 0
    else { throw Problem.unavailable }
  }

  func load() throws -> WorkspaceArchive {
    if exists { try checkDirectory() }
    let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard fd >= 0 else {
      if errno == ENOENT { return WorkspaceArchive() }
      throw Problem.unavailable
    }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? handle.close() }
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
      info.st_size > 0, info.st_size <= Self.limit,
      let data = try handle.read(upToCount: Self.limit + 1), data.count == info.st_size
    else { throw Problem.invalid }
    let saved = try JSONDecoder().decode(WorkspaceArchive.self, from: data)
    guard saved.valid else { throw Problem.invalid }
    return saved
  }

  func save(_ archive: WorkspaceArchive) throws {
    guard archive.valid else { throw Problem.invalid }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(archive)
    guard data.count <= Self.limit else { throw Problem.invalid }
    let folder = url.deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try checkDirectory()
    let tmp = folder.appendingPathComponent(UUID().uuidString)
    let fd = open(tmp.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
    guard fd >= 0 else { throw Problem.unavailable }
    defer { unlink(tmp.path) }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    try handle.write(contentsOf: data)
    try handle.close()
    guard rename(tmp.path, url.path) == 0 else { throw Problem.unavailable }
  }

  func forget() throws {
    if exists { try checkDirectory() }
    guard unlink(url.path) == 0 || errno == ENOENT else { throw Problem.unavailable }
  }
}
