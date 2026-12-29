import WidgetKit
import SwiftUI

// Widget-local tokens (RB lives in the app target; keep the palette in sync).
private let accent = Color(red: 0.678, green: 1.0, blue: 0.184)   // #ADFF2F

/// The day's workouts. Each has its type's icon, then its distance (or time) in bold,
/// then its title. Finished ones are crossed out and their icon lights up.
struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                WorkoutList(entries: snapshot.entries, family: family)
            } else {
                Text("Open RecBuddy to load your workouts")
                    .font(family == .accessoryRectangular ? .caption : .subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "recbuddy://today"))
    }
}

private struct WorkoutList: View {
    let entries: [TodaySnapshot.Entry]
    let family: WidgetFamily

    private var isLockScreen: Bool { family == .accessoryRectangular }
    private var shown: ArraySlice<TodaySnapshot.Entry> { entries.prefix(family == .systemMedium ? 3 : 2) }

    /// The text size, and how many lines each workout may take.
    private var type: (size: CGFloat, lines: Int) {
        let count = max(1, entries.count)
        switch family {
        case .systemMedium: return count == 1 ? (30, 3) : count == 2 ? (23, 2) : (21, 1)
        case .accessoryRectangular: return count == 1 ? (17, 2) : (14, 1)
        default: return count == 1 ? (20, 5) : (16, count == 2 ? 3 : 2)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isLockScreen ? 1 : 8) {
            if entries.isEmpty { row(icon: "rest", isDone: false, Text("Rest day")) }
            ForEach(shown) { e in
                row(icon: e.type, isDone: e.done, isFaded: e.done && !entries.allSatisfy(\.done), line(e))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([e.title, e.detail, e.done ? "done" : "to do"].compactMap { $0 }.joined(separator: ", "))
            }
            if entries.count > shown.count, !isLockScreen {
                Text("\(entries.count - shown.count) more").font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }

    /// "6 mi Tempo Run", all one size, with only the distance or time in bold. The
    /// small widget is too narrow for both, so the title goes on the next line.
    private func line(_ e: TodaySnapshot.Entry) -> Text {
        guard let detail = e.detail else { return Text(e.title) }
        // Its own spaces don't break, so "6 mi" never splits across lines.
        return Text(detail.replacingOccurrences(of: " ", with: "\u{00A0}")).fontWeight(.bold) + Text(family == .systemSmall ? "\n\(e.title)" : " \(e.title)")
    }

    private func row(icon: String, isDone: Bool, isFaded: Bool = false, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: type.size * 0.35) {
            badge(icon, isDone: isDone)
            // Finished ones are crossed out, and step back while others are still to do.
            text.strikethrough(isDone)
                .font(.system(size: type.size))
                .lineLimit(type.lines)
                .minimumScaleFactor(0.8)
                .opacity(isFaded ? 0.5 : 1)
        }
    }

    private func badge(_ type: String, isDone: Bool) -> some View {
        let size = self.type.size * 0.7
        let glow = isDone && !isLockScreen // the Lock Screen has no color
        return Image(systemName: TypeBadge.symbol(for: type))
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(glow ? accent : .white.opacity(isDone ? 1 : 0.5))
            .shadow(color: accent.opacity(glow ? 0.6 : 0), radius: 2)
            .shadow(color: accent.opacity(glow ? 0.3 : 0), radius: 5)
            .frame(width: size * 1.25)
            .widgetAccentable(isDone)
    }
}
