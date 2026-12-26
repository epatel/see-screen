import AppKit
import Testing
@testable import see_screen

private func beat(_ id: String, _ name: String) -> [String: String] { ["id": id, "name": name, "folder": "/tmp/project"] }
private func key(_ name: String) -> Receivers.Key { .init(name: name, folder: "/tmp/project") }

@Test func captureGoesOnlyToTheChosenAgentAndQueuesWhileBusy() {
    var sent: [[String: String]] = []
    let receivers = Receivers { if $0["status"] == "shots" { sent.append($0) } }
    receivers.handle(beat("1", "a"))
    receivers.handle(beat("2", "b"))
    #expect(receivers.deliver("/x.png", to: key("b")))
    #expect(sent.map { $0["id"] } == ["2"])

    receivers.handle(beat("2", "b")) // Not confirmed yet, so it is sent again.
    #expect(sent.count == 2)
    receivers.handle(beat("2", "b").merging(["received": "/x.png"]) { $1 })
    #expect(receivers.list.map(\.isBusy) == [false, true])

    #expect(receivers.deliver("/y.png", to: key("b")))
    #expect(receivers.deliver("/z.png", to: key("b")))
    #expect(sent.count == 2)
    receivers.handle(beat("3", "b"))
    #expect(sent.last == ["id": "3", "status": "shots", "paths": "/y.png\n/z.png"])
    #expect(!receivers.deliver("/x.png", to: key("nobody")))
}

@Test func silentAndReplacedWatchersLeave() {
    var replaced: [String?] = []
    let receivers = Receivers { if $0["status"] == "replaced" { replaced.append($0["id"]) } }
    let start = Date()
    receivers.handle(beat("1", "a"), now: start)
    receivers.handle(beat("2", "a"), now: start)
    receivers.handle(beat("1", "a"), now: start) // Late heartbeat: must not take the name back.
    #expect(replaced == ["1", "1"])
    #expect(receivers.list.map(\.watcher) == ["2"])
    receivers.sweep(now: start.addingTimeInterval(5))
    #expect(receivers.list.count == 1)
    receivers.sweep(now: start.addingTimeInterval(11))
    #expect(receivers.list.isEmpty)
}

@Test func watchOptions() {
    #expect(WatchOptions(["--name", " css \n fix ", "--timeout", "5"])?.name == "css fix")
    for bad in [[], ["--name"], ["--name", " "], ["--name", "a", "--timeout", "x"], ["--nme", "a"]] {
        #expect(WatchOptions(bad) == nil)
    }
}

@MainActor
@Test func pickerShortcutsAndLeavingAgent() throws {
    _ = NSApplication.shared
    let receivers = Receivers { _ in }
    receivers.handle(beat("1", "a"), now: Date(timeIntervalSinceNow: -60))
    receivers.handle(beat("2", "b"))
    let context = CGContext(data: nil, width: 900, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let window = AnnotateWindow(shot: Shot(image: context.makeImage()!, dpi: 72), receivers: receivers,
                                preferred: key("b")) { _ in }
    #expect(window.selectedReceiver == key("b"))
    func press(_ digit: String, _ code: UInt16) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                     windowNumber: window.picker.window!.windowNumber, context: nil, characters: digit,
                                     charactersIgnoringModifiers: digit, isARepeat: false, keyCode: code)!
        #expect(window.picker.window!.performKeyEquivalent(with: event))
    }
    press("1", 18)
    #expect(window.selectedReceiver == key("a"))
    if let path = ProcessInfo.processInfo.environment["SEE_SCREEN_TEST_WINDOW"] {
        let view = window.picker.window!.contentView!
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
    receivers.sweep() // "a" went silent.
    window.receiversChanged()
    #expect(window.selectedReceiver == nil) // The clipboard, not "b".
}
