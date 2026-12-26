import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Finished captures live in ~/.see-screen, readable only by the user.
enum Store {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".see-screen", isDirectory: true)
    static let keep = 20

    /// All captures, oldest first (names are timestamps, so they sort by age).
    static func all() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.lastPathComponent.hasPrefix("shot-") && $0.pathExtension == "png" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func save(_ image: CGImage, dpi: CGFloat) throws -> URL {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let url = directory.appendingPathComponent("shot-\(formatter.string(from: Date())).png")

        let properties = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }

        for old in all().dropLast(keep) { try? FileManager.default.removeItem(at: old) }
        return url
    }

    /// Image and path on one pasteboard item: Ctrl+V in Claude Code attaches the
    /// image, Cmd+V in a terminal pastes the path.
    static func copyToPasteboard(_ url: URL) {
        let item = NSPasteboardItem()
        if let data = try? Data(contentsOf: url) { item.setData(data, forType: .png) }
        item.setString(url.path, forType: .string)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([item])
    }
}
