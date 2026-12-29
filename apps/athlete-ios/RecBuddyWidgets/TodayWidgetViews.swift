import WidgetKit
import SwiftUI

// Widget-local tokens (RB lives in the app target; keep the palette in sync).
private let accent = Color(red: 0.678, green: 1.0, blue: 0.184)   // #ADFF2F

/// The day's workouts, with the bolt beside them: its outline lights up as they get done.
struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    private var bolt: CGFloat { family == .systemMedium ? 76 : isLockScreen ? 34 : 30 }
    private var isLockScreen: Bool { family == .accessoryRectangular }

    var body: some View {
        HStack(spacing: family == .systemMedium ? 18 : 9) {
            Bolt(progress: entry.snapshot?.progress ?? 0, isLockScreen: isLockScreen, lineWidth: family == .systemMedium ? 3.5 : 2)
                .frame(width: bolt, height: bolt * 45 / 49)
            if let snapshot = entry.snapshot {
                WorkoutList(entries: snapshot.entries, family: family)
            } else {
                Text("Open RecBuddy to load your workouts")
                    .font(isLockScreen ? .caption : .subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "recbuddy://today"))
    }
}

/// Each workout leads with its distance (or time), the largest text on the row.
private struct WorkoutList: View {
    let entries: [TodaySnapshot.Entry]
    let family: WidgetFamily

    private var shown: ArraySlice<TodaySnapshot.Entry> { entries.prefix(family == .systemMedium ? 3 : 2) }
    private var isSingle: Bool { entries.count == 1 }

    private var sizes: (metric: CGFloat, title: CGFloat) {
        switch family {
        case .systemMedium: isSingle ? (42, 20) : entries.count == 2 ? (28, 18) : (23, 16)
        case .accessoryRectangular: isSingle ? (20, 14) : (15, 14)
        default: isSingle ? (30, 16) : (21, 14)
        }
    }
    /// One line each on the medium and Lock Screen widgets when there are several.
    private var isInline: Bool { family != .systemSmall && !isSingle }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if entries.isEmpty {
                Text("Rest day").font(.system(size: family == .systemMedium ? 28 : 18, weight: .semibold)).foregroundStyle(.white)
            } else if isInline {
                VStack(alignment: .leading, spacing: family == .systemMedium ? 6 : 1) {
                    ForEach(shown) { e in
                        HStack(alignment: .firstTextBaseline, spacing: family == .systemMedium ? 12 : 6) {
                            // As wide as the widest one, so the titles line up.
                            ZStack(alignment: .leading) {
                                ForEach(shown) { metric($0.detail ?? "-").hidden() }
                                metric(e.detail ?? "-")
                            }
                            .fixedSize()
                            title(e, lines: 1)
                        }
                        .overlay {
                            if e.done { // through the middle of the small letters
                                Capsule().frame(height: family == .systemMedium ? 2 : 1.5).offset(y: sizes.metric * 0.09)
                            }
                        }
                        .modifier(Row(entry: e, isFaded: isFaded(e)))
                    }
                }
            } else {
                ForEach(shown) { e in
                    VStack(alignment: .leading, spacing: 0) {
                        if let detail = e.detail { metric(detail).strikethrough(e.done).minimumScaleFactor(0.7) }
                        title(e, lines: family == .accessoryRectangular || entries.count > 2 ? 1 : isSingle ? 4 : 2)
                            .strikethrough(e.done)
                    }
                    .modifier(Row(entry: e, isFaded: isFaded(e)))
                }
            }
            if entries.count > shown.count, family != .accessoryRectangular {
                Text("\(entries.count - shown.count) more").font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Finished ones are crossed out, and step back while others are still to do.
    private func isFaded(_ e: TodaySnapshot.Entry) -> Bool { e.done && !entries.allSatisfy(\.done) }

    private func metric(_ text: String) -> some View {
        Text(text).font(.system(size: sizes.metric, weight: .bold)).monospacedDigit().lineLimit(1)
    }
    private func title(_ e: TodaySnapshot.Entry, lines: Int) -> some View {
        Text(e.title).font(.system(size: sizes.title, weight: .medium)).lineLimit(lines).minimumScaleFactor(0.8)
            .foregroundStyle(.white.opacity(0.85))
    }

    private struct Row: ViewModifier {
        let entry: TodaySnapshot.Entry
        let isFaded: Bool
        func body(content: Content) -> some View {
            content
                .foregroundStyle(.white)
                .opacity(isFaded ? 0.5 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([entry.title, entry.detail, entry.done ? "done" : "to do"].compactMap { $0 }.joined(separator: ", "))
        }
    }
}

/// The logo's outline. It lights up with each workout done, and all the way around
/// once they all are, like the app icon.
private struct Bolt: View {
    let progress: Double
    /// The Lock Screen has no color or glow, so there a finished day fills in instead.
    let isLockScreen: Bool
    let lineWidth: CGFloat

    private var lit: Color { isLockScreen ? .white : accent }

    var body: some View {
        ZStack {
            if progress < 1 { BoltShape().stroke(.white.opacity(0.4), style: line) }
            if progress >= 1, isLockScreen {
                BoltShape().fill(lit)
            } else if progress > 0 {
                BoltShape().trim(from: 0, to: progress).stroke(lit, style: line)
                    .shadow(color: lit.opacity(isLockScreen ? 0 : 0.7), radius: lineWidth)
                    .shadow(color: lit.opacity(isLockScreen ? 0 : 0.3), radius: lineWidth * 2.5)
                    .widgetAccentable()
            }
        }
        .accessibilityHidden(true) // each workout already says whether it's done
    }

    private var line: StrokeStyle { StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round) }
}

private struct BoltShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width / 49, rect.height / 45)
        return Path(NeonBolt.path).applying(CGAffineTransform(translationX: rect.midX - 24.5 * s, y: rect.midY - 22.5 * s).scaledBy(x: s, y: s))
    }
}
