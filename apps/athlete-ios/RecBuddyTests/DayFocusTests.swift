import Testing
import UIKit
@testable import RecBuddy

@Suite struct DayFocusTests {
    private func workout(_ id: String, type: String = "easy", status: String = "planned", dist: Double? = 5,
                         pace: String? = "9:00/mi", estMinutes: Int? = nil) -> Workout {
        Workout(id: id, planId: "p", athleteId: "a", date: "2026-12-26", type: type, title: id, dist: dist,
                pace: pace, estMinutes: estMinutes, dur: nil, note: nil, sets: [], status: status)
    }
    private func actual(dist: Double = 6.2, pace: String? = "8:30/mi", activity: String = "run") throws -> WorkoutActual {
        let paceJSON = pace.map { "\"\($0)\"" } ?? "null"
        return try JSONDecoder().decode(WorkoutActual.self, from: Data("""
        {"id":"x","workout_id":"w","athlete_id":"a","dist":\(dist),"pace":\(paceJSON),"time":"52:42","hr":null,
         "feel":null,"note":null,"source":"manual","source_id":null,
         "recorded_at":"2026-12-26T16:00:00+00:00","activity":"\(activity)"}
        """.utf8))
    }

    // Which workout leads the day
    @Test func theFirstUnfinishedWorkoutLeads() {
        let day = [workout("a", status: "done"), workout("b"), workout("c")]
        #expect(DayFocus.ordered(day).map(\.id) == ["b", "c", "a"])
    }
    @Test func finishedWorkoutsKeepTheirOrder() {
        let day = [workout("a", status: "done"), workout("b", status: "done")]
        #expect(DayFocus.ordered(day).map(\.id) == ["a", "b"])
    }
    @Test func restIsNeverTheFocus() {
        #expect(DayFocus.ordered([workout("r", type: "rest"), workout("a")]).map(\.id) == ["a"])
    }

    @Test func aFinishingWorkoutKeepsItsPlaceWhileItFades() {
        let day = [workout("a", status: "done"), workout("b")]
        #expect(DayFocus.ordered(day, holding: "a").map(\.id) == ["a", "b"])
        #expect(DayFocus.ordered(day).map(\.id) == ["b", "a"])
    }

    // The figures under it
    @Test func aRunShowsDistancePaceAndTime() {
        #expect(DayFocus.stats(workout("a", dist: 14, pace: "8:45/mi"), actual: nil, unit: .mi)
                == [.init("14 mi", "Distance"), .init("8:45/mi", "Pace"), .init("2h 3m", "Time")])
    }
    @Test func timeBasedWorkoutsShowOnlyTime() {
        #expect(DayFocus.stats(workout("a", type: "cross", dist: 4, estMinutes: 45), actual: nil, unit: .mi)
                == [.init("45m", "Time")])
    }
    @Test func whatIsMissingIsLeftOut() {
        #expect(DayFocus.stats(workout("a", dist: 5, pace: nil), actual: nil, unit: .mi) == [.init("5 mi", "Distance")])
        #expect(DayFocus.stats(workout("a", dist: nil, pace: nil), actual: nil, unit: .mi).isEmpty)
    }
    @Test func aLoggedWorkoutShowsWhatHappened() throws {
        let stats = DayFocus.stats(workout("a", status: "done"), actual: try actual(), unit: .mi)
        #expect(stats.map(\.label) == ["Distance", "Pace", "Time"])
        #expect(stats.last?.value == "52:42")
    }
    @Test func aLoggedRideHasNoPace() throws {
        let stats = DayFocus.stats(workout("a", type: "cross", status: "done"),
                                   actual: try actual(pace: nil, activity: "ride"), unit: .mi)
        #expect(stats.map(\.label) == ["Distance", "Time"])
    }
    @Test func hoursAndMinutes() {
        #expect(DayFocus.duration(45) == "45m")
        #expect(DayFocus.duration(60) == "1h")
        #expect(DayFocus.duration(123) == "2h 3m")
    }
}

@Suite struct CalendarFoldTests {
    @Test func headingNamesTheWeekOrTheMonth() {
        #expect(CalendarFold.heading(open: false, monday: "2026-12-21", month: "2026-12-26") == "Dec 21 – 27")
        #expect(CalendarFold.heading(open: false, monday: "2026-12-28", month: "2026-12-28") == "Dec 28 – Jan 3")
        #expect(CalendarFold.heading(open: true, monday: "2026-12-21", month: "2026-12-26") == "December 2026")
    }
    @Test func aQuarterOfTheWayIsEnoughToSwitch() {
        #expect(CalendarFold.settlesOpen(progress: 0.3, flick: 0, from: false))
        #expect(!CalendarFold.settlesOpen(progress: 0.2, flick: 0, from: false))
        #expect(!CalendarFold.settlesOpen(progress: 0.7, flick: 0, from: true))
        #expect(CalendarFold.settlesOpen(progress: 0.8, flick: 0, from: true))
    }
    @Test func aFlickWinsOverDistance() {
        #expect(CalendarFold.settlesOpen(progress: 0.1, flick: 120, from: false))
        #expect(!CalendarFold.settlesOpen(progress: 0.95, flick: -120, from: true))
    }

    // The month unrolls around the week: 5 rows of 46, week 100 tall, 4th row
    private let fold = FoldGeometry(rows: 5, focus: 3, rowHeight: 46, weekHeight: 100)
    @Test func foldedShowsExactlyTheWeek() {
        #expect(fold.height(at: 0) == 100)
        #expect(fold.top(of: 3, at: 0) == 0)
        #expect(fold.top(of: 2, at: 0) == -46)     // tucked just above
        #expect(fold.top(of: 4, at: 0) == 100)     // and just below
    }
    @Test func openShowsEveryRowInPlace() {
        #expect(fold.height(at: 1) == 230)
        #expect((0..<5).map { fold.top(of: $0, at: 1) } == [0, 46, 92, 138, 184])
        #expect(fold.height(of: 3, at: 1) == 46)
    }
    @Test func rowsNeverSeparateOnTheWay() {
        for p in [0.2, 0.5, 0.8] {
            for i in 0..<4 { #expect(abs(fold.top(of: i, at: p) + fold.height(of: i, at: p) - fold.top(of: i + 1, at: p)) < 0.001) }
        }
    }
    @Test func sidewaysDragsStep() {
        #expect(CalendarFold.step(sideways: -80, vertical: 10) == 1)
        #expect(CalendarFold.step(sideways: 80, vertical: 10) == -1)
        #expect(CalendarFold.step(sideways: 20, vertical: 0) == nil)
        #expect(CalendarFold.step(sideways: 80, vertical: 90) == nil)
    }
    @Test func theMonthIsSplitIntoWeeks() {
        let rows = CalendarFold.rows(month: "2026-12-26")
        #expect(rows.count == 5)
        #expect(rows[3].first == "2026-12-21")
        #expect(CalendarFold.rows(month: "2026-08-15").count == 6)
    }
}

@Suite struct SceneTests {
    @Test func theFirstFrameIsAlwaysThereAndTheRestStayInRange() {
        for t in stride(from: 0.0, through: 200, by: 3.7) {
            #expect(AppScene.strength(frame: 0, at: t) == 1)
            for f in 1...2 { #expect((0...1).contains(AppScene.strength(frame: f, at: t))) }
        }
    }
    @Test func everyFrameExists() {
        for name in AppScene.northernLights.frames { #expect(UIImage(named: name) != nil) }
    }
}

@Suite @MainActor struct TodayRequestTests {
    @Test func tappingTheOpenCalendarTabAsksForToday() {
        let router = AppRouter()
        router.pick(.calendar)
        #expect(router.todayRequests == 1)
    }
    @Test func switchingTabsKeepsTheDay() {
        let router = AppRouter()
        router.pick(.chat); router.pick(.chat); router.pick(.calendar)
        #expect(router.todayRequests == 0)
        #expect(router.tab == .calendar)
    }
}
