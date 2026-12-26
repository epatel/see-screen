import Foundation

struct WatchOptions: Equatable {
    var name = ""
    var timeout: TimeInterval?

    /// Nil if the arguments are invalid. The name is required, since the user picks by it.
    init?(_ args: [String]) {
        guard args.count.isMultiple(of: 2) else { return nil }
        for index in stride(from: 0, to: args.count, by: 2) {
            let value = args[index + 1]
            switch args[index] {
            case "--name":
                // One short line, so it fits in the menu.
                name = String(value.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(40))
            case "--timeout":
                guard let seconds = TimeInterval(value), seconds > 0 else { return nil }
                timeout = seconds
            default: return nil
            }
        }
        if name.isEmpty { return nil }
    }
}
