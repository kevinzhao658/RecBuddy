import WidgetKit
import SwiftUI

// Widget-local tokens (RB lives in the app target; keep the palette in sync).
private let accent = Color(red: 0.678, green: 1.0, blue: 0.184)   // #ADFF2F

/// The day's workouts, with the bolt beside them: its outline lights up as they get done.
struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    private var bolt: CGFloat { family == .systemMedium ? 88 : isLockScreen ? 34 : 30 }
    private var isLockScreen: Bool { family == .accessoryRectangular }

    var body: some View {
        HStack(spacing: family == .systemMedium ? 20 : 9) {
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

private struct WorkoutList: View {
    let entries: [TodaySnapshot.Entry]
    let family: WidgetFamily

    private var maxRows: Int { family == .systemMedium ? 3 : 2 }
    /// A single name gets as much room as it needs. Titles stop at 35 characters.
    private var isLong: Bool { (entries.first?.title.count ?? 0) > 18 }
    private var titleSize: CGFloat {
        switch family {
        case .systemMedium: entries.count == 1 ? (isLong ? 24 : 30) : entries.count == 2 ? 23 : 20
        case .accessoryRectangular: entries.count == 1 ? 17 : 14
        default: entries.count == 1 ? (isLong ? 17 : 21) : 16
        }
    }
    /// Beside the title only where there's room for both.
    private var isWide: Bool { family == .systemMedium && entries.count > 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .accessoryRectangular ? 1 : 8) {
            if entries.isEmpty {
                Text("Rest day").font(.system(size: titleSize, weight: .semibold)).foregroundStyle(.white)
            }
            ForEach(entries.prefix(maxRows)) { row($0) }
            if entries.count > maxRows {
                Text("\(entries.count - maxRows) more").font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ e: TodaySnapshot.Entry) -> some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                            : AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
        // Finished ones step back while others are still to do.
        let faded = e.done && !entries.allSatisfy(\.done)
        return layout {
            Text(e.title)
                .font(.system(size: titleSize, weight: .semibold))
                .lineLimit(family == .accessoryRectangular ? 1 : entries.count == 1 ? 4 : family == .systemSmall ? 2 : 1)
                .minimumScaleFactor(0.8)
            if isWide { Spacer(minLength: 0) }
            // Two workouts fill the Lock Screen by name alone.
            if let detail = e.detail, family != .accessoryRectangular || entries.count == 1 {
                Text(detail)
                    .font(.system(size: max(13, titleSize * 0.66)))
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize()
            }
        }
        .foregroundStyle(.white)
        .opacity(faded ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([e.title, e.detail, e.done ? "done" : "to do"].compactMap { $0 }.joined(separator: ", "))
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
