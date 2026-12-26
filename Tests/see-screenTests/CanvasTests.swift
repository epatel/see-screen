import AppKit
import Testing
@testable import see_screen

/// Drives the real canvas with synthetic events in a window that is never shown.
@MainActor
@Test func dragClickTypeUndoAndFinish() throws {
    _ = NSApplication.shared
    let context = CGContext(data: nil, width: 1200, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(.white)
    context.fill(CGRect(x: 0, y: 0, width: 1200, height: 800))
    let shot = Shot(image: context.makeImage()!, dpi: 144)

    // 1200x800 pixels at 2x fills this 600x400 canvas exactly.
    let canvas = CanvasView(shot: shot, frame: NSRect(x: 0, y: 0, width: 600, height: 400))
    let window = NSWindow(contentRect: canvas.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = canvas
    window.makeFirstResponder(canvas)
    var done = false
    canvas.onDone = { done = true }

    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: 0,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func click(_ x: CGFloat, _ y: CGFloat) {
        canvas.mouseDown(with: mouse(.leftMouseDown, x, y))
        canvas.mouseUp(with: mouse(.leftMouseUp, x, y))
    }

    canvas.mouseDown(with: mouse(.leftMouseDown, 100, 50))
    canvas.mouseDragged(with: mouse(.leftMouseDragged, 300, 150))
    canvas.mouseUp(with: mouse(.leftMouseUp, 300, 150))
    let arrow = Annotation.arrow(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 600, y: 300))
    #expect(canvas.annotations == [arrow])

    click(100, 200)
    let editor = try #require(window.firstResponder as? NSTextView)
    editor.insertText("Look here", replacementRange: editor.selectedRange())
    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    let label = Annotation.text("Look here", at: CGPoint(x: 200, y: 400))
    #expect(canvas.annotations == [arrow, label])
    #expect(window.firstResponder === canvas)

    // Esc drops the label being typed, and clicking away from an empty one adds nothing.
    click(300, 300)
    let second = try #require(window.firstResponder as? NSTextView)
    second.insertText("nope", replacementRange: second.selectedRange())
    second.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    click(300, 300)
    click(10, 10)
    #expect(canvas.annotations == [arrow, label])
    #expect(window.firstResponder === canvas)

    if let path = ProcessInfo.processInfo.environment["SEE_SCREEN_TEST_OUTPUT"] {
        let image = try #require(Renderer.flatten(shot, canvas.annotations))
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: path))
    }

    canvas.undo(nil)
    #expect(canvas.annotations == [arrow])
    canvas.keyDown(with: NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!)
    #expect(done)
}
