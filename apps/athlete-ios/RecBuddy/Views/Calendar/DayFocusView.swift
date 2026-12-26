import SwiftUI

/// The day's workouts in full, top to bottom, on a line that joins their done
/// circles. A workout on its own is larger and has no line. Finishing one fades
/// it, then moves it to the end.
struct DayFocusView: View {
    let workouts: [Workout]
    let extras: [WorkoutActual]
    let actuals: [String: WorkoutActual]
    let isToday: Bool
    let isLoading: Bool
    let emptyText: String
    let unit: Unit
    let canFinish: (Workout) -> Bool
    let onOpen: (Workout) -> Void
    let onOpenExtra: (WorkoutActual) -> Void
    let onFinish: (Workout) async -> Void

    private let circleSize: CGFloat = 24
    /// Just finished: keeps its place until the fade is over.
    @State private var fading: String?
    @ScaledMetric(relativeTo: .largeTitle) private var soloSize: CGFloat = 44
    @ScaledMetric(relativeTo: .title) private var listSize: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let items = DayFocus.ordered(workouts, holding: fading).map(DayItem.workout) + extras.map(DayItem.extra)
        Group {
            if items.isEmpty { empty } else {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(items) { row($0, alone: items.count == 1).transition(.opacity) }
                }
                .backgroundPreferenceValue(CircleSpots.self) { spots in
                    GeometryReader { space in line(through: items.compactMap { spots[$0.id].map { space[$0] } }) }
                }
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: items.map { "\($0.id)\($0.isDone)" })
    }

    // MARK: - Pieces

    private func row(_ item: DayItem, alone: Bool) -> some View {
        let size = alone ? soloSize : listSize
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            circle(item)
                .anchorPreference(key: CircleSpots.self, value: .bounds) { [item.id: $0] }
                // Level with the middle of the name, at any text size.
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + size * 0.35 }
            Button { open(item) } label: {
                VStack(alignment: .leading, spacing: alone ? 8 : 3) {
                    // The name is the only heavy text up here, so it's what you see first.
                    (Text(symbol(item)).font(.system(size: size * 0.6, weight: .semibold)).baselineOffset(size * 0.07).foregroundColor(tint(item))
                        + Text(" \(item.title)").font(.system(size: size, weight: .heavy)).tracking(size * -0.025))
                        .foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.6)
                        .multilineTextAlignment(.leading)
                    stats(item, alone: alone)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(item.isDone ? 0.55 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
        .padding(.leading, -10)   // the circle's target is wider than the circle
    }

    @ViewBuilder private func stats(_ item: DayItem, alone: Bool) -> some View {
        let stats = switch item {
        case .workout(let w): DayFocus.stats(w, actual: actuals[w.id], unit: unit)
        case .extra(let a): DayFocus.stats(a, unit: unit)
        }
        if !stats.isEmpty {
            HStack(alignment: .top, spacing: alone ? 22 : 18) {
                ForEach(stats, id: \.label) { s in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.value).font(alone ? .title3 : .callout).foregroundStyle(.white)
                        Text(s.label).font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func line(through circles: [CGRect]) -> some View {
        Path { path in
            for (a, b) in zip(circles, circles.dropFirst()) {
                path.move(to: CGPoint(x: a.midX, y: a.midY + circleSize / 2 + 3))
                path.addLine(to: CGPoint(x: b.midX, y: b.midY - circleSize / 2 - 3))
            }
        }
        .stroke(.white.opacity(0.35), lineWidth: 2)
        .accessibilityHidden(true)
    }

    private func open(_ item: DayItem) {
        switch item {
        case .workout(let w): onOpen(w)
        case .extra(let a): onOpenExtra(a)
        }
    }

    private func symbol(_ item: DayItem) -> Image {
        switch item {
        case .workout(let w): Image(systemName: TypeBadge.symbol(for: w.type))
        case .extra(let a): Image(systemName: a.activitySymbol)
        }
    }

    private func tint(_ item: DayItem) -> Color {
        switch item {
        case .workout(let w): TypeBadge.tint(for: w.type)
        case .extra: .green
        }
    }

    @ViewBuilder private func circle(_ item: DayItem) -> some View {
        switch item {
        case .workout(let w): circle(w)
        case .extra: mark(done: true).accessibilityElement().accessibilityLabel("Completed")
        }
    }

    /// Tap to finish. Once done it opens the workout, where it can be undone.
    @ViewBuilder private func circle(_ w: Workout) -> some View {
        let done = w.status == "done"
        if canFinish(w) {
            Button { done ? onOpen(w) : finish(w) } label: { mark(done: done) }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? "\(w.title), completed" : "Mark \(w.title) as done")
        } else {
            mark(done: done).accessibilityElement().accessibilityLabel(done ? "Completed" : "To do")
        }
    }

    /// Small to look at, but always a full-size target.
    private func mark(done: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(done ? RB.accent : .white.opacity(0.8), lineWidth: 1.5)
            if done {
                Circle().fill(RB.accent)
                Image(systemName: "checkmark").font(.system(size: circleSize * 0.46, weight: .heavy)).foregroundStyle(RB.onAccent)
            }
        }
        .frame(width: circleSize, height: circleSize)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }

    private func finish(_ w: Workout) {
        guard fading == nil else { return }
        fading = w.id
        Task {
            async let saved: Void = onFinish(w)
            try? await Task.sleep(for: .milliseconds(650))
            fading = nil
            await saved
        }
    }

    @ViewBuilder private var empty: some View {
        let rest = workouts.first
        Button { if let rest { onOpen(rest) } } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: rest == nil ? "calendar" : TypeBadge.symbol(for: "rest"))
                    Text(isToday ? "Today" : "Planned")
                }
                .font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.9))
                Text(isLoading ? "Loading" : rest == nil ? "Nothing planned" : "Rest Day")
                    .font(.system(size: soloSize, weight: .heavy)).tracking(-1.1)
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.55)
                    .redacted(reason: isLoading ? .placeholder : [])
                if !isLoading {
                    Text(rest == nil ? emptyText : "Let your legs recover.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(rest != nil)   // a rest day opens like any workout
        .accessibilityRemoveTraits(rest == nil ? .isButton : [])
    }
}

/// Where each workout's done circle is, so the line can join them.
private struct CircleSpots: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}
