import SwiftUI

/// Accept and Decline for a coaching request, kept small so the person asking stands out.
struct RequestAnswer: View {
    let onAnswer: (_ accept: Bool) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button { onAnswer(true) } label: {
                Text("Accept").foregroundStyle(RB.accent)
                    .padding(.horizontal, 16).padding(.vertical, 7)
                    .glass(in: Capsule())
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            Button { onAnswer(false) } label: {
                Text("Decline").foregroundStyle(RB.textMute)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .font(.footnote.weight(.semibold))
    }
}
