import Foundation

extension TodaySnapshot {
    /// The same workouts, in the same order, as the calendar shows for the day.
    init(day: String, workouts: [Workout], unit: Unit) {
        self.init(day: day, entries: DayFocus.ordered(workouts).map { w in
            let stats = DayFocus.stats(w, actual: nil, unit: unit).filter { !$0.isMissing }
            let detail = stats.first { $0.label == "Distance" } ?? stats.first { $0.label == "Time" }
            return Entry(id: w.id, title: w.title, type: w.type, detail: detail?.value, done: w.status == "done")
        })
    }
}
