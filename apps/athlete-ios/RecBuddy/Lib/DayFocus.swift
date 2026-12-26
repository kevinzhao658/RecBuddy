import Foundation

/// Something on a day: a workout from the plan, or an activity logged outside it.
enum DayItem: Identifiable {
    case workout(Workout)
    case extra(WorkoutActual)
    var id: String {
        switch self {
        case .workout(let w): w.id
        case .extra(let a): "extra-\(a.id)"
        }
    }
    var title: String {
        switch self {
        case .workout(let w): w.title
        case .extra(let a): a.extraTitle
        }
    }
    var isDone: Bool {
        switch self {
        case .workout(let w): w.status == "done"
        case .extra: true
        }
    }
}

/// What the top of the calendar says about the day being shown.
enum DayFocus {
    struct Stat: Equatable {
        let value: String
        let label: String
        init(_ value: String, _ label: String) { self.value = value; self.label = label }
    }

    /// The day's workouts with the next one to do first and finished ones last.
    /// `holding` keeps a workout in place while it fades after being finished.
    static func ordered(_ day: [Workout], holding: String? = nil) -> [Workout] {
        let real = day.filter { $0.type != "rest" && $0.status != "rest" }
        func isDone(_ w: Workout) -> Bool { w.status == "done" && w.id != holding }
        return real.filter { !isDone($0) } + real.filter(isDone)
    }

    /// The pressed one first, the rest in their usual order.
    static func stack<Item: Identifiable>(_ items: [Item], front: Item.ID?) -> [Item] {
        guard let front, let i = items.firstIndex(where: { $0.id == front }) else { return items }
        var rest = items
        return [rest.remove(at: i)] + rest
    }

    /// The line above the workout on top. `day` is in its usual order.
    static func label(_ shown: Workout, in day: [Workout], isToday: Bool) -> String {
        if shown.status == "done" { return "Completed" }
        guard isToday else { return "Planned" }
        let isNext = day.first { $0.status != "done" }?.id == shown.id
        return isNext && day.contains { $0.status == "done" } ? "Up next" : "Today's workout"
    }

    /// What was logged, or else what was planned. Anything unknown is left out.
    static func stats(_ w: Workout, actual: WorkoutActual?, unit: Unit) -> [Stat] {
        if w.status == "done", let actual { return stats(actual, unit: unit) }
        // Cross and Other are planned by time only, even if an old row has a distance.
        let timed = w.type == "cross" || w.type == "other"
        var out: [Stat] = []
        if !timed, let d = w.dist, d > 0 { out.append(Stat("\(Units.fmtDist(d, unit)) \(unit.rawValue)", "Distance")) }
        if !timed, let p = w.pace, !p.isEmpty { out.append(Stat(Units.fmtPace(p, unit), "Pace")) }
        let minutes = EstMinutes.compute(type: w.type, estMinutes: w.estMinutes,
                                         dist: timed ? nil : w.dist, pace: timed ? nil : w.pace, dur: w.dur)
        if minutes > 0 { out.append(Stat(duration(minutes), "Time")) }
        return out
    }

    static func stats(_ a: WorkoutActual, unit: Unit) -> [Stat] {
        var out = [Stat(a.distDisplay(unit: unit), "Distance")]
        if let p = a.pace, !p.isEmpty { out.append(Stat(Units.fmtPace(p, unit), "Pace")) }
        if !a.time.isEmpty { out.append(Stat(a.time, "Time")) }
        return out
    }

    /// 123 -> "2h 3m"
    static func duration(_ minutes: Int) -> String {
        let (h, m) = (minutes / 60, minutes % 60)
        return h == 0 ? "\(m)m" : m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}
