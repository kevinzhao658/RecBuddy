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
        let isMissing: Bool
        init(_ value: String?, _ label: String) { self.value = value ?? "-"; self.label = label; isMissing = value == nil }
    }

    /// The day's workouts with the ones still to do first and finished ones last.
    /// `holding` keeps just-finished ones in place until their animation has played.
    static func ordered(_ day: [Workout], holding: Set<String> = []) -> [Workout] {
        let real = day.filter { $0.type != "rest" && $0.status != "rest" }
        func isDone(_ w: Workout) -> Bool { w.status == "done" && !holding.contains(w.id) }
        return real.filter { !isDone($0) } + real.filter(isDone)
    }

    /// What was logged, or else what was planned. Always distance, pace, and
    /// time, so every workout reads the same way; a dash marks what's missing.
    static func stats(_ w: Workout, actual: WorkoutActual?, unit: Unit) -> [Stat] {
        if w.status == "done", let actual { return stats(actual, unit: unit) }
        // Cross and Other are planned by time only, even if an old row has a distance.
        let timed = w.type == "cross" || w.type == "other"
        let dist = timed ? nil : w.dist.flatMap { $0 > 0 ? $0 : nil }
        let pace = timed ? nil : w.pace.flatMap { $0.isEmpty ? nil : $0 }
        let minutes = EstMinutes.compute(type: w.type, estMinutes: w.estMinutes, dist: dist, pace: pace, dur: w.dur)
        return [Stat(dist.map { "\(Units.fmtDist($0, unit)) \(unit.rawValue)" }, "Distance"),
                Stat(pace.map { Units.fmtPace($0, unit) }, "Pace"),
                Stat(minutes > 0 ? duration(minutes) : nil, "Time")]
    }

    static func stats(_ a: WorkoutActual, unit: Unit) -> [Stat] {
        [Stat(a.dist > 0 ? a.distDisplay(unit: unit) : nil, "Distance"),
         Stat(a.pace.flatMap { $0.isEmpty ? nil : Units.fmtPace($0, unit) }, "Pace"),
         Stat(a.time.isEmpty ? nil : a.time, "Time")]
    }

    /// 123 -> "2h 3m"
    static func duration(_ minutes: Int) -> String {
        let (h, m) = (minutes / 60, minutes % 60)
        return h == 0 ? "\(m)m" : m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}
