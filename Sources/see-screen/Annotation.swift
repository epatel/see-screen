import AppKit
import ImageIO

/// A captured image with its resolution.
struct Shot {
    let image: CGImage
    let dpi: CGFloat

    init(image: CGImage, dpi: CGFloat) {
        self.image = image
        self.dpi = dpi
    }

    init?(url: URL) {
        // Read the bytes up front: ImageIO decodes lazily, and captures are deleted after loading.
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let dpi = properties?[kCGImagePropertyDPIWidth] as? CGFloat ?? 72
        self.init(image: image, dpi: dpi > 0 ? dpi : 72)
    }

    var size: CGSize { CGSize(width: image.width, height: image.height) }
    /// Pixels per point.
    var scale: CGFloat { max(1, dpi / 72) }
    /// Base size for annotations, in pixels. Grows with the image so labels are
    /// still legible once a large capture is downscaled for the model.
    var unit: CGFloat { max(scale, max(size.width, size.height) / 1200) }
}

/// Coordinates are image pixels with the origin at the top left.
enum Annotation: Equatable {
    case arrow(from: CGPoint, to: CGPoint)
    /// `at` is the left edge, vertically centred.
    case text(String, at: CGPoint)
}

enum Renderer {
    static let color = NSColor(srgbRed: 0.90, green: 0.07, blue: 0.14, alpha: 1)

    static func font(unit: CGFloat) -> NSFont { .systemFont(ofSize: 18 * unit, weight: .semibold) }

    static func labelRect(_ text: String, at point: CGPoint, unit: CGFloat, in bounds: CGSize) -> CGRect {
        let textSize = (text as NSString).size(withAttributes: [.font: font(unit: unit)])
        let size = CGSize(width: ceil(textSize.width) + 14 * unit, height: ceil(textSize.height) + 6 * unit)
        // Keep the label inside the image where it fits.
        return CGRect(x: max(0, min(point.x, bounds.width - size.width)),
                      y: max(0, min(point.y - size.height / 2, bounds.height - size.height)),
                      width: size.width, height: size.height)
    }

    /// Draws into the current NSGraphicsContext, which must be flipped (y down) and in image pixels.
    static func draw(_ annotations: [Annotation], unit: CGFloat, in bounds: CGSize) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        for annotation in annotations {
            context.saveGState()
            context.setFillColor(color.cgColor)
            context.setStrokeColor(.white)
            context.setLineJoin(.round)
            context.setLineWidth(3 * unit)
            switch annotation {
            case let .arrow(from, to):
                let path = arrowPath(from: from, to: to, unit: unit)
                context.addPath(path)
                context.strokePath()
                context.addPath(path)
                context.fillPath()
            case let .text(text, point):
                let rect = labelRect(text, at: point, unit: unit, in: bounds)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: 5 * unit, cornerHeight: 5 * unit, transform: nil))
                context.fillPath()
                (text as NSString).draw(
                    at: CGPoint(x: rect.minX + 7 * unit, y: rect.minY + 3 * unit),
                    withAttributes: [.font: font(unit: unit), .foregroundColor: NSColor.white])
            }
            context.restoreGState()
        }
    }

    static func arrowPath(from: CGPoint, to: CGPoint, unit: CGFloat) -> CGPath {
        let length = max(hypot(to.x - from.x, to.y - from.y), 0.001)
        let head = min(20 * unit, length * 0.6)
        let headHalf = head * 0.5
        let shaftHalf = min(2.5 * unit, headHalf * 0.5)
        // Built along +x from the origin, then rotated into place.
        let transform = CGAffineTransform(translationX: from.x, y: from.y)
            .rotated(by: atan2(to.y - from.y, to.x - from.x))
        let path = CGMutablePath()
        path.addLines(between: [
            CGPoint(x: 0, y: -shaftHalf), CGPoint(x: length - head, y: -shaftHalf),
            CGPoint(x: length - head, y: -headHalf), CGPoint(x: length, y: 0),
            CGPoint(x: length - head, y: headHalf), CGPoint(x: length - head, y: shaftHalf),
            CGPoint(x: 0, y: shaftHalf),
        ], transform: transform)
        path.closeSubpath()
        return path
    }

    /// The image with annotations burned in, at full resolution.
    static func flatten(_ shot: Shot, _ annotations: [Annotation]) -> CGImage? {
        if annotations.isEmpty { return shot.image }
        let source = shot.image.colorSpace
        let space = source?.model == .rgb && source?.supportsOutput == true
            ? source! : CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: shot.image.width, height: shot.image.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(shot.image, in: CGRect(origin: .zero, size: shot.size))
        context.translateBy(x: 0, y: shot.size.height)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(annotations, unit: shot.unit, in: shot.size)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}
