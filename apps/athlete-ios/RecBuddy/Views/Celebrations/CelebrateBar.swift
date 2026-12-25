import SwiftUI

/// A coach's emojis for a completed workout, spread across the width.
struct CelebrateBar: View {
    let store: CelebrationsStore
    let saved: [String]
    /// "Maya", when known.
    let athlete: String?
    @State private var picking = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                let slots = store.slots(saved: saved)
                ForEach(Array(slots.enumerated()), id: \.offset) { i, slot in
                    if i > 0 { Spacer(minLength: 4) }
                    circle(slot)
                }
            }
            if let error = store.error {
                Text(error).font(.footnote).foregroundStyle(.red)
            } else if !store.mine.isEmpty {
                Text(athlete.map { "Sent to \($0)" } ?? "Sent").font(.footnote).foregroundStyle(RB.textMute)
            }
        }
        .sensoryFeedback(.success, trigger: store.mine.count) { old, new in new > old }
    }

    @ViewBuilder private func circle(_ slot: CelebrationsStore.Slot) -> some View {
        switch slot {
        case .emoji(let emoji, sent: true):
            face(emoji).opacity(0.45).accessibilityLabel("\(emoji) sent")
        case .emoji(let emoji, sent: false):
            Button { Task { await store.send(emoji) } } label: { face(emoji) }
                .buttonStyle(.plain)
                .disabled(store.isFull)
                .accessibilityLabel("Celebrate with \(emoji)")
        case .more:
            Button { picking.toggle() } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(RB.textMute)
                    .frame(width: 48, height: 48)
                    .background(RB.surface2, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(store.isFull)
            .accessibilityLabel("Choose another emoji")
            .background(EmojiField(active: $picking) { emoji in Task { await store.send(emoji) } })
        }
    }

    private func face(_ emoji: String) -> some View {
        Text(emoji).font(.system(size: 24))
            .frame(width: 48, height: 48)
            .background(RB.surface2, in: Circle())
            .contentShape(Circle())
    }
}
