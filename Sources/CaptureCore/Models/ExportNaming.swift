import Foundation

/// Human-readable, filesystem-safe export names derived from a capture title.
public enum ExportNaming {
    public static let fallback = "ClearCapture"

    /// `attempt` 0 is the plain name; later attempts add " 2", " 3", … for collisions.
    public static func filename(for title: String, attempt: Int = 0) -> String {
        var base = String(title.unicodeScalars.map { scalar -> Character in
            if CharacterSet.controlCharacters.contains(scalar) || "/:\\".unicodeScalars.contains(scalar) { return " " }
            return Character(scalar)
        })
        base = base.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while base.hasPrefix(".") { base.removeFirst() }
        base = base.trimmingCharacters(in: .whitespaces)
        // Leave room for a suffix and extension within the 255-byte APFS name limit.
        while base.utf8.count > 200 { base.removeLast() }
        if base.isEmpty { base = fallback }
        return base + (attempt > 0 ? " \(attempt + 1)" : "") + ".png"
    }
}
