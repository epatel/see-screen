import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum Outcome {
        case saved(URL)
        case cancelled
        case failed(String)
    }

    private enum Destination {
        /// The user picks a waiting agent or the clipboard.
        case choose(preferred: Receivers.Key?)
        /// A CLI call is waiting for the path.
        case requester
    }

    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var annotateWindow: AnnotateWindow?
    private var isBusy = false
    private var handledRequests: Set<String> = []
    private var shortcutTitle = ""
    private let receivers = Receivers { Remote.post(Remote.replyName, $0) }
    private var lastReceiver: Receivers.Key?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeEditMenu()

        let configured = UserDefaults.standard.string(forKey: "hotkey") ?? "ctrl+opt+s"
        let shortcut = Shortcut(configured)
        hotKey = shortcut.flatMap { HotKey($0) { [weak self] in self?.captureFromUser(for: nil) } }
        shortcutTitle = hotKey != nil ? shortcut!.display : "hotkey “\(configured)” unavailable"

        let menu = NSMenu()
        menu.delegate = self

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "SeeScreen")
        statusItem.menu = menu

        Remote.observe(Remote.requestName) { [weak self] in self?.handleRequest($0) }
        Remote.observe(Remote.watchName) { [weak self] in self?.receivers.handle($0) }
        receivers.onChange = { [weak self] in self?.annotateWindow?.receiversChanged() }
        let sweep = Timer(timeInterval: Receivers.heartbeat, repeats: true) { [weak self] _ in self?.receivers.sweep() }
        RunLoop.main.add(sweep, forMode: .common)
    }

    // MARK: Triggers

    @objc private func captureFromUser() { captureFromUser(for: nil) }

    @objc private func captureForReceiver(_ item: NSMenuItem) {
        captureFromUser(for: item.representedObject as? Receivers.Key)
    }

    private func captureFromUser(for receiver: Receivers.Key?) {
        trigger(file: nil, destination: .choose(preferred: receiver)) { outcome in
            if case let .failed(message) = outcome { Self.showAlert(message) }
        }
    }

    private func handleRequest(_ info: [String: String]) {
        guard let id = info["id"] else { return }
        Remote.post(Remote.replyName, ["id": id, "status": "ack"])
        guard handledRequests.insert(id).inserted else { return }
        trigger(file: info["file"], destination: .requester) { outcome in
            var reply = ["id": id, "status": "done"]
            switch outcome {
            case let .saved(url): reply["path"] = url.path
            case .cancelled: reply["error"] = "cancelled by user"
            case let .failed(message): reply["error"] = message
            }
            Remote.post(Remote.replyName, reply)
        }
    }

    /// The single entry point for every trigger: hotkey, menu, CLI, and later serial.
    /// Captures (or loads `file`), annotates, saves and copies.
    private func trigger(file: String?, destination: Destination, completion: @escaping (Outcome) -> Void) {
        guard !isBusy else {
            annotateWindow?.show()
            return completion(.failed("a capture is already in progress"))
        }
        isBusy = true
        let finish: (Outcome) -> Void = { [weak self] outcome in
            self?.isBusy = false
            self?.annotateWindow = nil
            completion(outcome)
        }

        if let file {
            guard let shot = Shot(url: URL(fileURLWithPath: file)) else {
                return finish(.failed("cannot read image \(file)"))
            }
            return annotate(shot, destination, finish)
        }

        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            return finish(.failed("SeeScreen needs Screen Recording permission: System Settings > Privacy & Security > Screen & System Audio Recording. Then quit and reopen SeeScreen."))
        }
        capture { [weak self] shot in
            guard let shot else { return finish(.cancelled) }
            self?.annotate(shot, destination, finish)
        }
    }

    // MARK: Steps

    /// The system's own picker: drag a region, or press space to pick a window.
    private func capture(_ completion: @escaping (Shot?) -> Void) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("see-screen-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-o", "-x", url.path]
        process.terminationHandler = { _ in
            DispatchQueue.main.async {
                let shot = Shot(url: url) // No file means the user pressed esc.
                try? FileManager.default.removeItem(at: url)
                completion(shot)
            }
        }
        do { try process.run() } catch { completion(nil) }
    }

    /// The agent asked for, else the last one used, else the newest one that is waiting.
    private func initialReceiver(_ preferred: Receivers.Key?) -> Receivers.Key? {
        [preferred, lastReceiver].compactMap { $0 }.first(where: receivers.contains)
            ?? receivers.list.last { !$0.isBusy }?.key
    }

    private func annotate(_ shot: Shot, _ destination: Destination, _ completion: @escaping (Outcome) -> Void) {
        var choices: Receivers?
        var initial: Receivers.Key?
        if case let .choose(preferred) = destination {
            choices = receivers
            initial = initialReceiver(preferred)
        }
        annotateWindow = AnnotateWindow(shot: shot, receivers: choices, preferred: initial) { [weak self] result in
            NSApp.hide(nil) // Gives focus back to the previous app, ready to paste.
            guard let self, let result else { return completion(.cancelled) }
            guard let image = Renderer.flatten(shot, result.annotations) else {
                return completion(.failed("could not render the annotations"))
            }
            do {
                let url = try Store.save(image, dpi: shot.dpi)
                if let receiver = result.receiver, self.receivers.deliver(url.path, to: receiver) {
                    self.lastReceiver = receiver
                } else {
                    Store.copyToPasteboard(url)
                }
                completion(.saved(url))
            } catch {
                completion(.failed("could not save: \(error.localizedDescription)"))
            }
        }
        annotateWindow?.show()
    }

    // MARK: Menu

    /// Never visible, but it is what makes ⌘Z/⌘C/⌘V/⌘A work in the annotate window.
    private func makeEditMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem()) // The first menu is always the application menu.
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            return item
        }
        _ = add("Capture  (\(shortcutTitle))", #selector(captureFromUser as () -> Void))
        _ = add("Show Captures", #selector(showCaptures))
        menu.addItem(.separator())
        _ = add(receivers.list.isEmpty ? "No Agents Waiting" : "Capture for:", nil)
        for receiver in receivers.list {
            let item = add(receiver.key.title + (receiver.isBusy ? " (busy)" : ""), #selector(captureForReceiver(_:)))
            item.representedObject = receiver.key
            item.indentationLevel = 1
        }
        _ = add("Copy Agent Prompt", #selector(copyPrompt))
        menu.addItem(.separator())
        add("Launch at Login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "Quit SeeScreen", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    @objc private func copyPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(AgentPrompt.short, forType: .string)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            Self.showAlert("Could not change the login item: \(error.localizedDescription)")
        }
    }

    @objc private func showCaptures() {
        try? FileManager.default.createDirectory(
            at: Store.directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        NSWorkspace.shared.open(Store.directory)
    }

    private static func showAlert(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "SeeScreen"
        alert.informativeText = message
        alert.runModal()
    }
}
