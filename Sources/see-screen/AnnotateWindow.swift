import AppKit

final class AnnotateWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let canvas: CanvasView
    private var completion: ((Result?) -> Void)?
    private let receivers: Receivers?
    let picker = NSPopUpButton(frame: .zero, pullsDown: false)

    struct Result {
        let annotations: [Annotation]
        /// Nil means the clipboard.
        let receiver: Receivers.Key?
    }

    /// Calls back once, with nil if the user cancelled. Without `receivers` there is no "Send to" choice.
    init(shot: Shot, receivers: Receivers?, preferred: Receivers.Key?, completion: @escaping (Result?) -> Void) {
        self.completion = completion
        self.receivers = receivers

        let barHeight: CGFloat = 44
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let limit = CGSize(width: visible.width * 0.92, height: visible.height * 0.92 - barHeight - 28)
        let zoom = min(1 / shot.scale, limit.width / shot.size.width, limit.height / shot.size.height)
        let canvasSize = CGSize(width: max(receivers == nil ? 560 : 800, (shot.size.width * zoom).rounded(.up)),
                                height: max(160, (shot.size.height * zoom).rounded(.up)))

        canvas = CanvasView(shot: shot, frame: NSRect(x: 0, y: barHeight, width: canvasSize.width, height: canvasSize.height))
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height + barHeight),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()

        window.title = "SeeScreen"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrameOrigin(NSPoint(x: visible.midX - window.frame.width / 2,
                                      y: visible.midY - window.frame.height / 2))

        let hint = NSTextField(labelWithString: "Drag: arrow   Click: text   ⌘Z: undo   ↩: done   esc: cancel")
        hint.textColor = .secondaryLabelColor
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelClicked))
        let done = NSButton(title: "Done", target: self, action: #selector(doneClicked))
        done.bezelColor = .controlAccentColor
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let sendTo = NSTextField(labelWithString: "Send to:")
        picker.widthAnchor.constraint(lessThanOrEqualToConstant: 240).isActive = true
        let bar = NSStackView(views: [hint, spacer] + (receivers == nil ? [] : [sendTo, picker]) + [cancel, done])
        bar.distribution = .fill
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)

        let content = NSView(frame: NSRect(origin: .zero, size: window.contentLayoutRect.size))
        content.addSubview(canvas)
        content.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: barHeight),
        ])
        window.contentView = content

        fillPicker(selecting: preferred)

        canvas.onDone = { [weak self] in self?.doneClicked() }
        canvas.onCancel = { [weak self] in self?.finish(nil) }
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
    }

    /// Call when agents come or go. If the chosen one left, falls back to the clipboard
    /// rather than to another agent.
    func receiversChanged() { fillPicker(selecting: selectedReceiver) }

    var selectedReceiver: Receivers.Key? { picker.selectedItem?.representedObject as? Receivers.Key }

    private func fillPicker(selecting selection: Receivers.Key?) {
        guard let receivers else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(withTitle: "Clipboard", action: nil, keyEquivalent: "0")
        for (index, receiver) in receivers.list.enumerated() {
            let item = NSMenuItem(title: receiver.key.title + (receiver.isBusy ? " (busy, gets it next)" : ""),
                                  action: nil, keyEquivalent: index < 9 ? "\(index + 1)" : "")
            item.representedObject = receiver.key
            menu.addItem(item)
        }
        picker.menu = menu
        picker.select(menu.items.first { $0.representedObject as? Receivers.Key == selection } ?? menu.items[0])
    }

    @objc private func doneClicked() {
        canvas.endEditing(keep: true)
        finish(Result(annotations: canvas.annotations, receiver: selectedReceiver))
    }

    @objc private func cancelClicked() { finish(nil) }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        finish(nil)
        return false
    }

    private func finish(_ result: Result?) {
        guard let completion else { return }
        self.completion = nil
        window.orderOut(nil)
        completion(result)
    }
}
