import Foundation

/// The agents that captures can be sent to. Each one runs `see-screen watch`, which
/// says "still here" every few seconds and exits when it gets a capture.
final class Receivers {
    struct Key: Hashable {
        let name: String
        let folder: String

        var title: String { "\(name) — \((folder as NSString).lastPathComponent)" }
    }

    struct Receiver {
        let key: Key
        /// Nil while the agent works on a capture; new ones queue until it watches again.
        var watcher: String?
        var lastSeen: Date
        var queue: [String] = []

        var isBusy: Bool { watcher == nil }
    }

    static let heartbeat: TimeInterval = 3
    static let silenceLimit: TimeInterval = 10
    static let busyLimit: TimeInterval = 30 * 60

    private(set) var list: [Receiver] = []
    var onChange: () -> Void = {}
    private let reply: ([String: String]) -> Void
    /// Watchers that got their capture or were replaced. A late heartbeat must not revive them.
    private var retired: Set<String> = []

    init(reply: @escaping ([String: String]) -> Void) { self.reply = reply }

    func contains(_ key: Key) -> Bool { list.contains { $0.key == key } }

    /// A message from a watcher: a heartbeat, or a confirmation that it printed its captures.
    func handle(_ info: [String: String], now: Date = Date()) {
        guard let id = info["id"], let name = info["name"], let folder = info["folder"] else { return }
        if let received = info["received"] {
            confirm(id, paths: received.components(separatedBy: "\n"), now: now)
        } else {
            heartbeat(id, Key(name: name, folder: folder), now: now)
        }
    }

    private func heartbeat(_ id: String, _ key: Key, now: Date) {
        guard !retired.contains(id) else { return reply(["id": id, "status": "replaced"]) }
        reply(["id": id, "status": "ack"])
        if let index = list.firstIndex(where: { $0.key == key }) {
            let previous = list[index].watcher
            list[index].lastSeen = now
            list[index].watcher = id
            if let previous, previous != id {
                retired.insert(previous)
                reply(["id": previous, "status": "replaced"])
            }
            if previous != id { onChange() }
            push(list[index]) // Also repeats a delivery that was not confirmed.
        } else {
            list.append(Receiver(key: key, watcher: id, lastSeen: now))
            onChange()
        }
    }

    private func confirm(_ id: String, paths: [String], now: Date) {
        retired.insert(id)
        guard let index = list.firstIndex(where: { $0.watcher == id }) else { return }
        list[index].queue.removeAll { paths.contains($0) }
        list[index].watcher = nil
        list[index].lastSeen = now
        onChange()
    }

    /// False if the receiver is gone.
    func deliver(_ path: String, to key: Key) -> Bool {
        guard let index = list.firstIndex(where: { $0.key == key }) else { return false }
        list[index].queue.append(path)
        push(list[index])
        return true
    }

    private func push(_ receiver: Receiver) {
        guard let id = receiver.watcher, !receiver.queue.isEmpty else { return }
        reply(["id": id, "status": "shots", "paths": receiver.queue.joined(separator: "\n")])
    }

    /// Drops watchers that went silent, and busy agents that never came back.
    func sweep(now: Date = Date()) {
        let before = list.count
        list.removeAll { now.timeIntervalSince($0.lastSeen) > ($0.isBusy ? Self.busyLimit : Self.silenceLimit) }
        if list.count != before { onChange() }
    }
}
