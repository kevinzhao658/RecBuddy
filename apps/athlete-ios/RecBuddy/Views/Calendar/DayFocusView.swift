import SwiftUI

/// The day's workouts in full, centered, with a short line between them and their
/// done circles in one column on the left. A workout on its own is larger.
/// A finished one keeps its place until its miles have gone in, then fades to the end.
struct DayFocusView: View {
    let workouts: [Workout]
    let extras: [WorkoutActual]
    let actuals: [String: WorkoutActual]
    /// Just finished, with the animation still to play.
    let holding: Set<String>
    let isToday: Bool
    let isLoading: Bool
    let emptyText: String
    let unit: Unit
    let canFinish: (Workout) -> Bool
    let onOpen: (Workout) -> Void
    let onOpenExtra: (WorkoutActual) -> Void
    let onFinish: (Workout) async -> Void

    private let circleSize: CGFloat = 24
    @ScaledMetric(relativeTo: .largeTitle) private var soloSize: CGFloat = 44
    @ScaledMetric(relativeTo: .title) private var listSize: CGFloat = 28
    @ScaledMetric(relativeTo: .callout) private var columnWidth: CGFloat = 74
    @Environment(\.dynamicTypeSize) private var textSize
    @LessMotion private var reduceMotion
    @HighContrast private var highContrast

    var body: some View {
        let items = DayFocus.ordered(workouts, holding: holding).map(DayItem.workout) + extras.map(DayItem.extra)
        Group {
            if items.isEmpty { empty } else {
                WorkoutColumn {
                    ForEach(items) { item in
                        circle(item).transition(.opacity)
                        details(item, alone: items.count == 1).transition(.opacity)
                        Rectangle().fill(.white.opacity(0.35))
                            .opacity(item.id == items.last?.id ? 0 : 1)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: items.map { "\($0.id)\($0.isDone)\(holding.contains($0.id))" })
    }

    // MARK: - Pieces

    private func details(_ item: DayItem, alone: Bool) -> some View {
        let size = alone ? soloSize : listSize
        return Button { open(item) } label: {
            VStack(spacing: alone ? 8 : 3) {
                // A long name shrinks to stay on one line. It wraps only at the largest text sizes.
                ViewThatFits(in: .horizontal) {
                    name(item, size: size).lineLimit(1)
                    name(item, size: size * 0.8).lineLimit(1)
                    name(item, size: size * 0.7).lineLimit(textSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.5)
                }
                stats(item, alone: alone)
            }
            .multilineTextAlignment(.center)
            .opacity(item.isDone && !holding.contains(item.id) ? (highContrast ? 0.85 : 0.55) : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The only heavy text up here, so it's what you see first.
    private func name(_ item: DayItem, size: CGFloat) -> some View {
        (Text(symbol(item)).font(.system(size: size * 0.6, weight: .semibold)).baselineOffset(size * 0.07).foregroundColor(tint(item))
            + Text(" \(item.title)").font(.system(size: size, weight: .heavy)).tracking(size * -0.025))
            .foregroundStyle(.white)
    }

    /// Three equal columns, so Time is in the same place under every workout.
    private func stats(_ item: DayItem, alone: Bool) -> some View {
        let stats = switch item {
        case .workout(let w): DayFocus.stats(w, actual: actuals[w.id], unit: unit)
        case .extra(let a): DayFocus.stats(a, unit: unit)
        }
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(stats, id: \.label) { s in
                VStack(spacing: 1) {
                    Text(s.value).font(alone ? .title3 : .callout).foregroundStyle(.white)
                        .accessibilityLabel(s.isMissing ? "None" : s.value)
                    Text(s.label).font(.caption).foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: columnWidth * (alone ? 1.2 : 1))
                .milesSpot(s.label == "Distance" ? item.id : "\(item.id)-\(s.label)")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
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
            Button { if done { onOpen(w) } else { Task { await onFinish(w) } } } label: { mark(done: done) }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? "\(w.title), completed" : "Mark \(w.title) as done")
        } else {
            mark(done: done).accessibilityElement().accessibilityLabel(done ? "Completed" : "To do")
        }
    }

    /// Small to look at, but always a full-size target.
    private func mark(done: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(.white.opacity(done ? 0 : 0.8), lineWidth: 1.5)
            // The ring closes, then the check pops in.
            Circle().inset(by: 1).trim(from: 0, to: done ? 1 : 0)
                .stroke(RB.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: done)
            ZStack {
                Circle().fill(RB.accent)
                Image(systemName: "checkmark").font(.system(size: circleSize * 0.46, weight: .heavy)).foregroundStyle(RB.onAccent)
            }
            .scaleEffect(done ? 1 : 0.01).opacity(done ? 1 : 0)
            .animation(reduceMotion ? nil : done ? .spring(response: 0.3, dampingFraction: 0.55).delay(0.18) : .easeOut(duration: 0.15), value: done)
        }
        .frame(width: circleSize, height: circleSize)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var empty: some View {
        let rest = workouts.first
        Button { if let rest { onOpen(rest) } } label: {
            VStack(spacing: 4) {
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
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(rest != nil)   // a rest day opens like any workout
        .accessibilityRemoveTraits(rest == nil ? .isButton : [])
    }
}

/// Takes a circle, the details, and a line for each workout. Details are centered,
/// circles share a column beside the widest one, and lines fill the gaps.
private struct WorkoutColumn: Layout {
    private let gap: CGFloat = 34, lineHeight: CGFloat = 26
    /// From the details' edge to the circle's center: a 16 point space, then half the circle.
    private let reach: CGFloat = 28

    /// Room for the circle on both sides, so the details stay centered.
    private func detailSizes(_ subviews: Subviews, width: CGFloat?) -> [CGSize] {
        let limit = width.map { max(0, $0 - 2 * (reach + 12)) }
        return stride(from: 1, to: subviews.count, by: 3).map {
            subviews[$0].sizeThatFits(ProposedViewSize(width: limit, height: nil))
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = detailSizes(subviews, width: proposal.width)
        let widest = sizes.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? widest + 2 * (reach + 12),
                      height: sizes.map(\.height).reduce(0, +) + gap * CGFloat(max(0, sizes.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = detailSizes(subviews, width: bounds.width)
        let circleX = bounds.midX - (sizes.map(\.width).max() ?? 0) / 2 - reach
        var y = bounds.minY
        for (i, size) in sizes.enumerated() {
            subviews[i * 3].place(at: CGPoint(x: circleX, y: y + size.height / 2), anchor: .center, proposal: .unspecified)
            subviews[i * 3 + 1].place(at: CGPoint(x: bounds.midX, y: y), anchor: .top, proposal: ProposedViewSize(size))
            y += size.height
            subviews[i * 3 + 2].place(at: CGPoint(x: bounds.midX, y: y + gap / 2), anchor: .center,
                                      proposal: ProposedViewSize(width: 2, height: lineHeight))
            y += gap
        }
    }
}
