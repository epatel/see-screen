import AppKit

/// CLI <-> menu bar app messaging over distributed notifications.
///
/// The app does the capturing, so only it needs Screen Recording permission.
/// Any local process can send a request, which is why every capture needs the
/// user to select something and confirm: never add an unattended capture here.
enum Remote {
    /// Tests set SEE_SCREEN_CHANNEL so they don't talk to the app the user is running.
    private static let prefix = "com.memention.see-screen"
        + (ProcessInfo.processInfo.environment["SEE_SCREEN_CHANNEL"].map { "." + $0 } ?? "")
    static let requestName = Notification.Name(prefix + ".request")
    static let watchName = Notification.Name(prefix + ".watch")
    static let replyName = Notification.Name(prefix + ".reply")

    static func post(_ name: Notification.Name, _ info: [String: String]) {
        DistributedNotificationCenter.default().postNotificationName(
            name, object: nil, userInfo: info, deliverImmediately: true)
    }

    static func observe(_ name: Notification.Name, _ handler: @escaping ([String: String]) -> Void) {
        DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main) {
            handler($0.userInfo as? [String: String] ?? [:])
        }
    }

    /// CLI side: ask the app for a capture, wait for the user, print the path.
    static func request(file: String?) -> Int32 {
        let id = UUID().uuidString
        var acknowledged = false
        var result: [String: String]?
        observe(replyName) { info in
            guard info["id"] == id else { return }
            acknowledged = true
            if info["status"] != "ack" { result = info }
        }

        var message = ["id": id]
        message["file"] = file

        if let error = connect(requestName, message, until: { acknowledged }) { return fail(error) }

        let userDeadline = Date().addingTimeInterval(540)
        while result == nil {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            if Date() > userDeadline { return fail("timed out waiting for the capture") }
        }
        guard let path = result?["path"] else { return fail(result?["error"] ?? "failed") }
        print(path)
        return 0
    }

    private enum WatchEnd {
        case shots(String)
        case replaced
        case timedOut
        /// The agent is gone, so nobody would see a capture.
        case orphaned
    }

    /// CLI side: wait until the user sends this agent a capture, print it, exit.
    static func watch(name: String, folder: String, timeout: TimeInterval?) -> Int32 {
        let message = ["id": UUID().uuidString, "name": name, "folder": folder]
        var acknowledged = false
        var answer: WatchEnd?
        observe(replyName) { info in
            guard info["id"] == message["id"] else { return }
            acknowledged = true
            answer = watchEnd(info) ?? answer
        }
        if let error = connect(watchName, message, until: { acknowledged }) { return fail(error) }

        let deadline = timeout.map { Date().addingTimeInterval($0) } ?? .distantFuture
        switch waitForEnd(message, deadline: deadline, answer: { answer }) {
        case let .shots(paths): deliver(paths, message)
        case .replaced: print("(stopped: a newer see-screen watch with this name took over)")
        case .timedOut: print("(no screenshot)")
        case .orphaned: return 1
        }
        return 0
    }

    /// Nil for a plain acknowledgement.
    private static func watchEnd(_ info: [String: String]) -> WatchEnd? {
        switch info["status"] {
        case "shots": info["paths"].map(WatchEnd.shots)
        case "replaced": .replaced
        default: nil
        }
    }

    /// Heartbeats go on if the app quits, so waiting survives a restart of it.
    private static func waitForEnd(_ message: [String: String], deadline: Date, answer: () -> WatchEnd?) -> WatchEnd {
        let parent = getppid()
        var nextHeartbeat = Date().addingTimeInterval(Receivers.heartbeat)
        while true {
            if let end = answer() { return end }
            if Date() > deadline { return .timedOut }
            if getppid() != parent { return .orphaned }
            if Date() > nextHeartbeat {
                post(watchName, message)
                nextHeartbeat = Date().addingTimeInterval(Receivers.heartbeat)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        }
    }

    private static func deliver(_ paths: String, _ message: [String: String]) {
        for path in paths.components(separatedBy: "\n") { print("SCREENSHOT \(path)") }
        print("Open each image; red arrows and labels are the user's. Run the same watch command again to get the next one.")
        fflush(stdout)
        // Confirm only after printing, so a capture is not lost if this process dies.
        post(watchName, message.merging(["received": paths]) { $1 })
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }

    /// Repeats the message until the app answers, starting the app if needed. Returns an error text.
    private static func connect(_ name: Notification.Name, _ message: [String: String],
                                until acknowledged: () -> Bool) -> String? {
        let deadline = Date().addingTimeInterval(10)
        var launched = false
        while true {
            post(name, message)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            if acknowledged() { return nil }
            if !launched {
                launched = true
                guard launchApp() else { return "SeeScreen.app is not running and could not be started" }
            }
            if Date() > deadline { return "SeeScreen.app did not respond" }
        }
    }

    private static func launchApp() -> Bool {
        // .../SeeScreen.app/Contents/MacOS/see-screen, possibly through a symlink on PATH.
        guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return false }
        let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard app.pathExtension == "app" else { return false }
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-g", app.path]
        guard (try? open.run()) != nil else { return false }
        open.waitUntilExit()
        return open.terminationStatus == 0
    }

    private static func fail(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data("see-screen: \(message)\n".utf8))
        return 1
    }
}
