import SwiftUI

/// The most characters each field takes. The database enforces the same
/// numbers (text_limits migration), and so does the website (lib/limits.ts).
enum TextLimit {
    static let workoutTitle = 35 // one line on the smallest iPhone
    static let raceName = 40
    static let chatName = 40
    static let personName = 50
    static let organization = 50
    static let bio = 300
    static let website = 200
    static let stepName = 40
    static let stepDetail = 100
    static let steps = 30
    static let note = 1000
    static let message = 4000

    /// Cuts to `max` the way the database counts, without splitting an emoji.
    static func clip(_ text: String, to max: Int) -> String {
        guard text.unicodeScalars.count > max else { return text }
        var kept = "", used = 0
        for ch in text {
            used += ch.unicodeScalars.count
            if used > max { break }
            kept.append(ch)
        }
        return kept
    }
}

extension View {
    /// Stops typing, or trims a paste, at `max` characters. Text saved before
    /// there were limits stays whole until someone edits it.
    func limit(_ text: Binding<String>, to max: Int) -> some View {
        onChange(of: text.wrappedValue) { _, new in
            let kept = TextLimit.clip(new, to: max)
            if kept != new { text.wrappedValue = kept }
        }
    }
}
