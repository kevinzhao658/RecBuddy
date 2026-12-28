import SwiftUI

/// A labeled box showing a value. Tapping it opens the dial that sets it.
struct DialField: View {
    let label: String
    let value: String?
    var placeholder = "None"
    let open: () -> Void

    var body: some View {
        Button(action: open) { ValueBox(label: label, value: value, placeholder: placeholder) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(value ?? placeholder)
    }
}

/// The box on its own, for a value worked out from the others.
struct ValueBox: View {
    let label: String
    let value: String?
    var placeholder = "None"
    var color: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(RB.textMute)
            Text(value ?? placeholder).font(.body.weight(.semibold)).monospacedDigit()
                .foregroundStyle(value == nil ? RB.textFaint : color)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .padding(.vertical, 10).padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FieldBox())
        .accessibilityElement(children: .combine)
    }
}

struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .glassCard(radius: 12)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Boxes side by side, or stacked when large text needs the room.
struct FieldRow<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { content }
            VStack(spacing: 10) { content }
        }
    }
}
