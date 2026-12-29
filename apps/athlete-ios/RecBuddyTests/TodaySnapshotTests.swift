import Testing
import Foundation
@testable import RecBuddy

@Suite struct TodaySnapshotTests {
    func w(_ id: String, type: String = "easy", dist: Double? = 5, status: String = "planned", est: Int? = nil) -> Workout {
        Workout(id: id, planId: "p", athleteId: "a", date: "2026-08-19", type: type,
                title: "T-\(id)", dist: dist, pace: "9:00/mi", estMinutes: est,
                dur: nil, note: nil, sets: [], status: status)
    }

    @Test func buildsToDosFirstAndExcludesRest() {
        let snap = TodaySnapshot(day: "2026-08-19",
                                 workouts: [w("done1", status: "done"), w("rest1", type: "rest", dist: nil), w("todo1")], unit: .mi)
        #expect(snap.entries.map(\.id) == ["todo1", "done1"])   // to-dos first, rest gone
        #expect(snap.entries.map(\.done) == [false, true])
    }
    @Test func theBoltLightsUpWithEachWorkoutDone() {
        func progress(_ list: [Workout]) -> Double { TodaySnapshot(day: "2026-08-19", workouts: list, unit: .mi).progress }
        #expect(progress([w("a"), w("b")]) == 0)
        #expect(progress([w("a", status: "done"), w("b")]) == 0.5)
        #expect(progress([w("a", status: "done"), w("b", status: "done")]) == 1)
        #expect(progress([]) == 0)                                 // a rest day has nothing to complete
        #expect(progress([w("r", type: "rest", dist: nil)]) == 0)
    }
    @Test func showsDistanceInThePersonsUnitOrElseTime() {
        func detail(_ workout: Workout, _ unit: RecBuddy.Unit) -> String? {
            TodaySnapshot(day: "2026-08-19", workouts: [workout], unit: unit).entries.first?.detail
        }
        #expect(detail(w("a", dist: 6), .mi) == "6 mi")
        #expect(detail(w("a", dist: 6), .km) == "9.7 km")
        #expect(detail(w("a", type: "cross", dist: nil, est: 45), .mi) == "45m")
    }
}

@Suite struct WidgetPlanTests {
    private func day(_ iso: String) -> TodaySnapshot { TodaySnapshot(day: iso, entries: []) }

    @Test func findsEachDayAndNothingElse() {
        let plan = WidgetPlan(days: [day("2026-08-19"), day("2026-08-20")])
        #expect(plan.day("2026-08-20")?.day == "2026-08-20")
        #expect(plan.day("2026-08-21") == nil)   // unknown is not a rest day
    }
    @Test func roundTripsThroughJSON() throws {
        let entry = TodaySnapshot.Entry(id: "1", title: "Tempo", detail: "6 mi", done: true)
        let plan = WidgetPlan(days: [TodaySnapshot(day: "2026-08-19", entries: [entry])])
        #expect(try JSONDecoder().decode(WidgetPlan.self, from: JSONEncoder().encode(plan)) == plan)
    }
    @Test func readsWhatTheLastVersionSaved() {
        let old = Data(#"{"day":"2026-08-19","entries":[{"id":"1","title":"Tempo","type":"tempo","dist":6,"done":false}]}"#.utf8)
        #expect(WidgetPlan.decode(new: nil, old: old)?.day("2026-08-19")?.entries.first?.title == "Tempo")
    }
    @Test func sharesTodayOnwardAndStopsAtTheFirstUnknownDay() {
        let known: Set = ["2026-08-18", "2026-08-19", "2026-08-20", "2026-08-22"]
        #expect(PlanStore.daysToShare(today: "2026-08-19") { known.contains($0) } == ["2026-08-19", "2026-08-20"])
        #expect(PlanStore.daysToShare(today: "2026-08-21") { known.contains($0) } == [])
        #expect(PlanStore.daysToShare(today: "2026-08-19") { _ in true }.count == 14)
    }
}
