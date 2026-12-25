import SwiftUI

struct CelebrationEmojisPage: View {
    @Environment(CoachSettingsStore.self) private var store
    @State private var picking = false

    private var emojis: [String] { store.settings.celebrationEmojis }

    var body: some View {
        SettingsPageScaffold(title: "Celebration emojis", spacing: 14) {
            HStack(spacing: 12) {
                ForEach(emojis, id: \.self) { emoji in
                    if emojis.count == 1 {
                        circle(emoji)
                    } else {
                        Button { Task { await store.update { $0.removeEmoji(emoji) } } } label: { circle(emoji) }
                            .accessibilityLabel("Remove \(emoji)")
                    }
                }
                if emojis.count < CoachSettings.maxEmojis {
                    Button { picking.toggle() } label: {
                        Image(systemName: "plus").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(RB.accent)
                            .frame(width: 52, height: 52)
                            .background(Circle().strokeBorder(RB.line, style: StrokeStyle(lineWidth: 1.5, dash: [4])))
                            .contentShape(Circle())
                    }
                    .accessibilityLabel("Add an emoji")
                    .background(EmojiField(active: $picking) { emoji in
                        Task { await store.update { $0.addEmoji(emoji) } }
                    })
                }
            }
            .disabled(store.saving)
            Text(emojis.count == 1
                 ? "You can save up to four emojis. Tap + to add one."
                 : "You can save up to four emojis. Tap + to add one, or tap an emoji to remove it.")
                .font(.footnote).foregroundStyle(RB.textMute)
            CoachSettingsError()
        }
    }

    private func circle(_ emoji: String) -> some View {
        Text(emoji).font(.system(size: 26))
            .frame(width: 52, height: 52)
            .background(RB.surface2, in: Circle())
    }
}
