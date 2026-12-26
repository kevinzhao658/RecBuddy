import SwiftUI

/// One workout, large, with a glass tab below for each of the others. Pressing
/// a tab brings that workout to the top. Finishing one fades it, then the next
/// moves up.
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

    /// Just finished: keeps its place until the fade is over.
    @State private var fading: String?
    /// The tab that was pressed.
    @State private var front: String?
    @ScaledMetric(relativeTo: .largeTitle) private var nameSize: CGFloat = 46
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let day = DayFocus.ordered(workouts, holding: fading)
        let stack = DayFocus.stack(day.map(DayItem.workout) + extras.map(DayItem.extra), front: front)
        VStack(alignment: .leading, spacing: 16) {
            if let top = stack.first {
                hero(top, in: day).id(top.id).transition(.opacity)
                if stack.count > 1 {
                    VStack(spacing: 8) {
                        ForEach(stack.dropFirst()) { item in tab(item).transition(.opacity) }
                    }
                }
            } else { empty }
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: stack.map { "\($0.id)\($0.isDone)" })
    }

    // MARK: - Pieces

    @ViewBuilder private func hero(_ item: DayItem, in day: [Workout]) -> some View {
        switch item {
        case .workout(let w):
            hero(item, label: DayFocus.label(w, in: day, isToday: isToday),
                 stats: DayFocus.stats(w, actual: actuals[w.id], unit: unit)) { onOpen(w) }
        case .extra(let a):
            hero(item, label: "Completed", stats: DayFocus.stats(a, unit: unit)) { onOpenExtra(a) }
        }
    }

    private func hero(_ item: DayItem, label: String, stats: [DayFocus.Stat], open: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        icon(item)
                        Text(label).foregroundStyle(.white.opacity(0.9))
                    }
                    .font(.footnote.weight(.medium))
                    Text(item.title)
                        .font(.system(size: nameSize, weight: .semibold)).tracking(-1.2)
                        .foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.55)
                        .multilineTextAlignment(.leading)
                    if !stats.isEmpty {
                        HStack(alignment: .top, spacing: 22) {
                            ForEach(stats, id: \.label) { s in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.value).font(.title3.weight(.semibold)).foregroundStyle(.white)
                                    Text(s.label).font(.caption).foregroundStyle(.white.opacity(0.75))
                                }
                            }
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(item.isDone ? 0.55 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            circle(item, size: 26)
        }
    }

    /// Icon and title. Pressing it brings the workout to the top.
    private func tab(_ item: DayItem) -> some View {
        HStack(spacing: 4) {
            Button { front = item.id } label: {
                HStack(spacing: 12) {
                    icon(item).frame(width: 22)
                    Text(item.title).font(.callout.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .opacity(item.isDone ? 0.55 : 1)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.title)
            .accessibilityHint("Shows this workout at the top")
            circle(item, size: 22)
        }
        .padding(.leading, 14)
        .glassCard()
    }

    private func icon(_ item: DayItem) -> some View {
        switch item {
        case .workout(let w): Image(systemName: TypeBadge.symbol(for: w.type)).foregroundStyle(TypeBadge.tint(for: w.type))
        case .extra(let a): Image(systemName: a.activitySymbol).foregroundStyle(Color.green)
        }
    }

    @ViewBuilder private func circle(_ item: DayItem, size: CGFloat) -> some View {
        switch item {
        case .workout(let w): circle(w, size: size)
        case .extra: mark(done: true, size: size).accessibilityElement().accessibilityLabel("Completed")
        }
    }

    /// Tap to finish. Once done it opens the workout, where it can be undone.
    @ViewBuilder private func circle(_ w: Workout, size: CGFloat) -> some View {
        let done = w.status == "done"
        if canFinish(w) {
            Button { done ? onOpen(w) : finish(w) } label: { mark(done: done, size: size) }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? "\(w.title), completed" : "Mark \(w.title) as done")
        } else {
            mark(done: done, size: size).accessibilityElement().accessibilityLabel(done ? "Completed" : "To do")
        }
    }

    /// Small to look at, but always a full-size target.
    private func mark(done: Bool, size: CGFloat) -> some View {
        ZStack {
            Circle().strokeBorder(done ? RB.accent : .white.opacity(0.8), lineWidth: 1.5)
            if done {
                Circle().fill(RB.accent)
                Image(systemName: "checkmark").font(.system(size: size * 0.46, weight: .heavy)).foregroundStyle(RB.onAccent)
            }
        }
        .frame(width: size, height: size)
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
            front = nil   // the next one to do takes over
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
                    .font(.system(size: nameSize, weight: .semibold)).tracking(-1.2)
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
