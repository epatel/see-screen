import AppKit
import Testing
@testable import see_screen

private func blankShot(width: Int, height: Int, dpi: CGFloat = 72) -> Shot {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return Shot(image: context.makeImage()!, dpi: dpi)
}

/// Is the pixel (top-left origin) annotation red?
private func isRed(_ image: CGImage, _ x: Int, _ y: Int) -> Bool {
    let color = NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)!
    return color.redComponent > 0.7 && color.blueComponent < 0.4
}

@Test func shortcutParsing() {
    #expect(Shortcut("ctrl+opt+s")?.display == "⌃⌥S")
    #expect(Shortcut("CMD+Shift+5")?.display == "⌘⇧5")
    for bad in ["", "s", "ctrl+", "foo+s", "ctrl+opt", "ctrl+space"] { #expect(Shortcut(bad) == nil) }
}

@Test func arrowIsDrawnWhereItWasPlaced() throws {
    // Off-centre, so a vertical flip or swapped ends would fail.
    let arrow = Annotation.arrow(from: CGPoint(x: 50, y: 40), to: CGPoint(x: 250, y: 40))
    let image = try #require(Renderer.flatten(blankShot(width: 400, height: 300), [arrow]))
    #expect(image.width == 400 && image.height == 300)
    #expect(isRed(image, 100, 40))
    #expect(isRed(image, 233, 46)) // The head is at the end of the drag.
    #expect(!isRed(image, 67, 46))
    #expect(!isRed(image, 100, 260))
}

@Test func labelStaysInsideImage() {
    let bounds = CGSize(width: 400, height: 300)
    for point in [CGPoint(x: 399, y: 299), CGPoint(x: 0, y: 0)] {
        let rect = Renderer.labelRect("hello", at: point, unit: 1, in: bounds)
        #expect(CGRect(origin: .zero, size: bounds).contains(rect))
    }
}

@Test func annotationsGrowWithImage() {
    #expect(blankShot(width: 400, height: 300, dpi: 144).unit == 2)
    #expect(blankShot(width: 3600, height: 300).unit == 3)
}

/// The capture's temp file is deleted right after loading, and ImageIO decodes lazily.
@Test func shotSurvivesDeletionOfItsFile() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
    try NSBitmapImageRep(cgImage: blankShot(width: 1400, height: 700).image)
        .representation(using: .png, properties: [:])!.write(to: url)
    let shot = try #require(Shot(url: url))
    try FileManager.default.removeItem(at: url)

    let arrow = Annotation.arrow(from: CGPoint(x: 50, y: 40), to: CGPoint(x: 250, y: 40))
    let image = try #require(Renderer.flatten(shot, [arrow]))
    let color = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 700, y: 500))
    #expect(color.alphaComponent == 1)
    #expect(color.blueComponent > 0.9)
}
