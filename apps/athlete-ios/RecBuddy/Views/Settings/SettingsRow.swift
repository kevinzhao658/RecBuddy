import SwiftUI

/// A plain settings row: a name, its current value, and a chevron. No card.
struct SettingsRow: View {
    let title: String
    var value: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(.white)
            Spacer(minLength: 12)
            if let value {
                Text(value).foregroundStyle(RB.textMute).lineLimit(1)
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RB.textFaint).accessibilityHidden(true)
        }
        .font(.body)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The frame every settings page shares.
struct SettingsPageScaffold<Content: View>: View {
    let title: String
    var spacing: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            RB.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: spacing) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
        }
        .buttonStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
