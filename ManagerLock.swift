import Cocoa

// Local builds can use a different bundle ID. Both still manage the same
// windows. Hold one nonblocking lock per user for the manager's lifetime.
final class ManagerLock {
  private let descriptor: Int32

  static var directory: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/Wahoo", isDirectory: true)
  }

  // A manager from before the shared lock will not hold it. Recognize older
  // copies by their executable, including locally signed and renamed bundles.
  static var runningCopy: NSRunningApplication? {
    NSWorkspace.shared.runningApplications.first { app in
      app.processIdentifier != getpid() && !app.isTerminated && app.isFinishedLaunching
        && app.activationPolicy == .accessory && app.bundleURL?.pathExtension == "app"
        && app.executableURL?.lastPathComponent == "Wahoo"
    }
  }

  init?(in directory: URL = ManagerLock.directory) throws {
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let file = directory.appendingPathComponent("manager.lock")
    let fd = open(file.path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
      let error = errno
      close(fd)
      if error == EWOULDBLOCK { return nil }
      throw POSIXError(POSIXErrorCode(rawValue: error) ?? .EIO)
    }
    descriptor = fd
  }

  // Never unlink the shared file. The kernel releases the lock even on a crash.
  deinit { close(descriptor) }
}
