import Foundation

enum EmojiText {
    /// Exactly one emoji as people see it, so flags, skin tones, and families
    /// count as one. Plain digits, #, and * don't. The server checks again.
    static func isEmoji(_ text: String) -> Bool {
        guard text.count == 1, let first = text.unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation
            || (first.properties.isEmoji && text.unicodeScalars.contains { $0.value == 0xFE0F })
    }
}
