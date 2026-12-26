import AppKit

/// Shows the shot. Drag draws an arrow, click places a text label.
final class CanvasView: NSView, NSTextFieldDelegate {
    private let shot: Shot
    private let picture: NSImage
    private(set) var annotations: [Annotation] = []
    private var dragStart: CGPoint?
    private var draft: Annotation?
    private var editor: (field: NSTextField, point: CGPoint)?
    private var committedOnMouseDown = false

    var onDone: () -> Void = {}
    var onCancel: () -> Void = {}

    init(shot: Shot, frame: NSRect) {
        self.shot = shot
        picture = NSImage(cgImage: shot.image, size: shot.size)
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(imageRect, cursor: .crosshair) }

    // MARK: Geometry

    /// View points per image pixel. Never larger than the capture's natural size.
    private var zoom: CGFloat {
        min(1 / shot.scale, bounds.width / shot.size.width, bounds.height / shot.size.height)
    }

    private var imageRect: CGRect {
        let size = CGSize(width: shot.size.width * zoom, height: shot.size.height * zoom)
        return CGRect(x: ((bounds.width - size.width) / 2).rounded(),
                      y: ((bounds.height - size.height) / 2).rounded(),
                      width: size.width, height: size.height)
    }

    private func imagePoint(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(max((point.x - imageRect.minX) / zoom, 0), shot.size.width),
                       y: min(max((point.y - imageRect.minY) / zoom, 0), shot.size.height))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()
        picture.draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: 1,
                     respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.clip(to: imageRect)
        context.translateBy(x: imageRect.minX, y: imageRect.minY)
        context.scaleBy(x: zoom, y: zoom)
        Renderer.draw(annotations + (draft.map { [$0] } ?? []), unit: shot.unit, in: shot.size)
        context.restoreGState()
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        committedOnMouseDown = endEditing(keep: true)
        dragStart = imagePoint(event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let point = imagePoint(event)
        let isDrag = hypot(point.x - start.x, point.y - start.y) * zoom >= 8
        draft = isDrag ? .arrow(from: start, to: point) : nil
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStart else { return }
        dragStart = nil
        if let arrow = draft {
            draft = nil
            annotations.append(arrow)
        } else if !committedOnMouseDown {
            // A click that just closed a label shouldn't open another one.
            beginEditing(at: start)
        }
        needsDisplay = true
    }

    // MARK: Text

    private func beginEditing(at point: CGPoint) {
        let field = NSTextField()
        field.isBordered = false
        field.focusRingType = .none
        field.drawsBackground = true
        field.backgroundColor = Renderer.color
        field.textColor = .white
        field.font = Renderer.font(unit: shot.unit * zoom)
        field.cell?.isScrollable = true
        field.delegate = self
        addSubview(field)
        editor = (field, point)
        layoutEditor()
        window?.makeFirstResponder(field)
        (field.currentEditor() as? NSTextView)?.insertionPointColor = .white
    }

    private func layoutEditor() {
        guard let editor else { return }
        // Extra room so the field doesn't scroll while typing.
        let label = Renderer.labelRect(editor.field.stringValue + "MM", at: editor.point, unit: shot.unit, in: shot.size)
        editor.field.frame = CGRect(x: imageRect.minX + label.minX * zoom, y: imageRect.minY + label.minY * zoom,
                                    width: label.width * zoom, height: label.height * zoom)
    }

    /// Returns true if a label was being edited.
    @discardableResult
    func endEditing(keep: Bool) -> Bool {
        guard let (field, point) = editor else { return false }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        editor = nil
        window?.makeFirstResponder(self)
        field.removeFromSuperview()
        if keep, !text.isEmpty { annotations.append(.text(text, at: point)) }
        needsDisplay = true
        return true
    }

    func controlTextDidChange(_ notification: Notification) { layoutEditor() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): endEditing(keep: true)
        case #selector(NSResponder.cancelOperation(_:)): endEditing(keep: false)
        default: return false
        }
        return true
    }

    // MARK: Keys and menu actions

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: onDone() // Return, Enter
        case 53: onCancel() // Esc
        default: super.keyDown(with: event)
        }
    }

    @objc func undo(_ sender: Any?) {
        if editor != nil {
            window?.undoManager?.undo()
        } else if !annotations.isEmpty {
            annotations.removeLast()
            needsDisplay = true
        }
    }

    @objc func copy(_ sender: Any?) { onDone() }
}
