import SwiftUI

/// The emojis coaches sent, stacked with counts, and who sent them.
struct CelebrationBadges: View {
    let items: [Celebration]
    @State private var expanded = false

    var body: some View {
        let stack = BadgeStack(items)
        VStack(alignment: .leading, spacing: 8) {
            FlowRow(spacing: 8) {
                ForEach(expanded ? stack.all : stack.shown) { badge in
                    HStack(spacing: 5) {
                        Text(badge.emoji).font(.system(size: 18))
                        if badge.count > 1 { count(badge.count) }
                    }
                    .modifier(BadgeShape())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(badge.count > 1 ? "\(badge.emoji), sent by \(badge.count) coaches" : badge.emoji)
                }
                if stack.hiddenCount > 0 {
                    Button { expanded.toggle() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: expanded ? "xmark" : "ellipsis").font(.system(size: 13, weight: .semibold))
                            if !expanded { count(stack.hiddenCount) }
                        }
                        .foregroundStyle(RB.textMute)
                        .modifier(BadgeShape())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? "Show fewer emojis" : "Show \(stack.hiddenCount) more")
                }
            }
            Text("From \(Celebration.names(items))")
                .font(.footnote).foregroundStyle(RB.textMute)
        }
    }

    private func count(_ n: Int) -> some View {
        Text("\(n)").font(.footnote.weight(.semibold)).foregroundStyle(.white).monospacedDigit()
    }

    private struct BadgeShape: ViewModifier {
        func body(content: Content) -> some View {
            content.padding(.horizontal, 10).frame(minWidth: 40, minHeight: 36)
                .background(RB.surface2, in: Capsule())
                .contentShape(Capsule())
        }
    }
}

/// Lays views out in a row and wraps to the next line when they don't fit.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + line))
    }
}
