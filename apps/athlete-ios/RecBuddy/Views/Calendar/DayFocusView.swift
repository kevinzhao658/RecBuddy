import SwiftUI

/// The day's next workout, large, with anything else that day in rows below.
/// Finishing one fades it, then the next moves up.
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
    @ScaledMetric(relativeTo: .largeTitle) private var nameSize: CGFloat = 46
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let day = DayFocus.ordered(workouts, holding: fading)
        VStack(alignment: .leading, spacing: 16) {
            if let lead = day.first {
                hero(icon: TypeBadge.symbol(for: lead.type), tint: TypeBadge.tint(for: lead.type),
                     label: DayFocus.label(day, isToday: isToday), name: lead.title,
                     stats: DayFocus.stats(lead, actual: actuals[lead.id], unit: unit),
                     done: lead.status == "done", open: { onOpen(lead) }) { circle(lead, size: 26) }
                    .id(lead.id).transition(.opacity)
                VStack(spacing: 8) {
                ForEach(day.dropFirst()) { w in
                    row(icon: TypeBadge.symbol(for: w.type), tint: TypeBadge.tint(for: w.type), name: w.title,
                        stats: DayFocus.stats(w, actual: actuals[w.id], unit: unit),
                        done: w.status == "done", open: { onOpen(w) }) { circle(w, size: 22) }
                }
                ForEach(extras) { extraRow($0) }
                }
            } else if let lead = extras.first {
                hero(icon: lead.activitySymbol, tint: .green, label: "Completed", name: lead.extraTitle,
                     stats: DayFocus.stats(lead, unit: unit), done: true, open: { onOpenExtra(lead) }) { mark(done: true, size: 26) }
                ForEach(extras.dropFirst()) { extraRow($0) }
            } else { empty }
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: day.map { $0.id + $0.status })
    }

    // MARK: - Pieces

    private func hero(icon: String, tint: Color, label: String, name: String, stats: [DayFocus.Stat], done: Bool,
                      open: @escaping () -> Void, @ViewBuilder mark: () -> some View) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: icon).foregroundStyle(tint)
                        Text(label).foregroundStyle(.white.opacity(0.9))
                    }
                    .font(.footnote.weight(.medium))
                    Text(name)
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
                .opacity(done ? 0.55 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            mark()
        }
    }

    private func row(icon: String, tint: Color, name: String, stats: [DayFocus.Stat], done: Bool,
                     open: @escaping () -> Void, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 4) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Image(systemName: icon).foregroundStyle(tint).frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.callout.weight(.semibold)).foregroundStyle(.white)
                        if !stats.isEmpty {
                            Text(stats.map(\.value).joined(separator: ", "))
                                .font(.footnote).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .opacity(done ? 0.55 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            mark()
        }
        .padding(.leading, 14).padding(.vertical, 8)
        .glassCard()
    }

    private func extraRow(_ a: WorkoutActual) -> some View {
        row(icon: a.activitySymbol, tint: .green, name: a.extraTitle, stats: DayFocus.stats(a, unit: unit),
            done: true, open: { onOpenExtra(a) }) { mark(done: true, size: 22) }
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
