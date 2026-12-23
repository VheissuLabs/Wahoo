import Cocoa

// The command IDs are independent of key assignments and shortcut ownership.
// Arrow bindings share the four focus actions with the letter bindings.
struct RaycastAction: Equatable {
  enum Operation: Equatable {
    case window(Hotkey.Command)
    case layout(TileLayout)
    case settings
  }
  let id: String
  let title: String
  let operation: Operation

  static let all: [Self] = {
    var actions = [Self]()
    for key in Hotkey.all where !key.id.hasPrefix("arrow.") {
      let title: String
      switch key.command {
      case .desktop(let number, let move):
        title = (move ? "Move Window to Desktop " : "Switch to Desktop ") + String(number)
      case .layout(.focus(let direction)):
        title = "Focus Window \(String(describing: direction).capitalized)"
      case .layout(.swap(let direction)):
        title = "Swap Tile \(String(describing: direction).capitalized)"
      case .layout(.stack(let left)): title = "Stack Window at Bottom " + (left ? "Left" : "Right")
      case .layout(.toggle): title = "Toggle Floating Window"
      case .layout(.resize(let size)): title = "Make Tile " + size.rawValue.capitalized
      case .layout(.maximize): title = "Maximize or Restore Tile"
      case .layout(.undo): title = "Undo Layout Change"
      case .layout(.display(let step)):
        title = "Move Window to " + step.rawValue.capitalized + " Display"
      }
      actions.append(Self(id: key.id, title: title, operation: .window(key.command)))
    }
    for layout in TileLayout.allCases {
      actions.append(
        Self(
          id: "layout." + layout.rawValue.lowercased(),
          title: "Use \(layout.rawValue) Layout", operation: .layout(layout)))
    }
    actions.append(Self(id: "settings", title: "Open Wahoo Settings", operation: .settings))
    return actions
  }()

  static func named(_ name: String) -> Self? { all.first { $0.id == name } }
}

// An opt-in, local message port keeps the window work in the running app.
// The caller sends only a known action ID. No URLs, paths, window IDs or
// keystrokes are accepted. The reply is empty on success or a short error.
final class ActionPort {
  typealias Completion = (String?) -> Void
  typealias Handler = (RaycastAction, @escaping Completion) -> Void
  private static let queue = DispatchQueue(
    label: "com.vheissulabs.wahoo.commands", qos: .userInitiated)
  static var name: String {
    (Bundle.main.bundleIdentifier ?? "com.vheissulabs.wahoo") + ".actions"
  }

  private final class Receiver {
    let perform: Handler
    init(_ perform: @escaping Handler) { self.perform = perform }

    func receive(_ data: Data) -> String {
      guard data.count <= 64, let id = String(data: data, encoding: .utf8),
        let action = RaycastAction.named(id)
      else { return "Unknown Wahoo action." }
      // The message port runs on a dedicated queue. Never block AppKit or
      // the layout worker while the requested move settles.
      let done = DispatchSemaphore(value: 0)
      let expiry = DispatchTime.now() + 1
      var result = ""
      DispatchQueue.main.async {
        guard DispatchTime.now() < expiry else {
          result = "Wahoo is busy. Try again."
          done.signal()
          return
        }
        self.perform(action) { error in
          result = error ?? ""
          done.signal()
        }
      }
      guard done.wait(timeout: .now() + 10) == .success else {
        return "Wahoo did not finish the action in time."
      }
      return result
    }
  }

  private let port: CFMessagePort
  init?(name: String = ActionPort.name, perform: @escaping Handler) {
    let receiver = Receiver(perform)
    var context = CFMessagePortContext(
      version: 0,
      info: Unmanaged.passUnretained(receiver).toOpaque(),
      retain: { info in
        guard let info else { return nil }
        return UnsafeRawPointer(Unmanaged<Receiver>.fromOpaque(info).retain().toOpaque())
      },
      release: { info in
        if let info { Unmanaged<Receiver>.fromOpaque(info).release() }
      }, copyDescription: nil)
    var existing = DarwinBoolean(false)
    let local = withExtendedLifetime(receiver) {
      CFMessagePortCreateLocal(
        nil, name as CFString,
        { _, _, payload, info in
          guard let info, let payload else { return nil }
          let receiver = Unmanaged<Receiver>.fromOpaque(info).takeUnretainedValue()
          let result = receiver.receive(payload as Data)
          return .passRetained(Data(result.utf8) as CFData)
        }, &context, &existing)
    }
    guard let local, !existing.boolValue else { return nil }
    port = local
    CFMessagePortSetDispatchQueue(local, Self.queue)
  }

  deinit { CFMessagePortInvalidate(port) }

  static func send(_ action: RaycastAction, name: String = ActionPort.name) -> String? {
    guard let remote = CFMessagePortCreateRemote(nil, name as CFString) else {
      return "Open Wahoo and enable commands in Settings → Raycast."
    }
    var reply: Unmanaged<CFData>?
    let result = CFMessagePortSendRequest(
      remote, 0, Data(action.id.utf8) as CFData,
      1, 12, CFRunLoopMode.defaultMode.rawValue, &reply)
    guard result == kCFMessagePortSuccess, let reply,
      let text = String(data: reply.takeRetainedValue() as Data, encoding: .utf8)
    else { return "Could not confirm the action. Check Wahoo’s menu." }
    return text.isEmpty ? nil : text
  }
}
