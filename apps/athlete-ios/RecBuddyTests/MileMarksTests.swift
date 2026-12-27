import Testing
@testable import RecBuddy

@Suite struct MileMarksTests {
    // Mon 5, Wed 3, Sat 9 = 17 miles
    let week = Week.weekDates(mondayIso: "2026-12-21")
    let planned = ["2026-12-21": 5.0, "2026-12-23": 3, "2026-12-26": 9]
    private func marks(today: String, _ miles: [String: Double]? = nil) -> [MileMark] {
        MileMark.week(week, planned: miles ?? planned, today: today)
    }

    @Test func eachRunDayButTheLastMarksThePlansRunningTotal() {
        #expect(marks(today: "2026-12-23").map(\.miles) == [5, 8])
        #expect(marks(today: "2026-12-23").map(\.isToday) == [false, true])
    }
    @Test func aRestDayStillPointsAtWhereYouShouldBe() {
        #expect(marks(today: "2026-12-25").first { $0.isToday }?.miles == 8)
    }
    @Test func fromTheLastRunOnTheEndOfTheBarIsTheTarget() {
        #expect(marks(today: "2026-12-26").allSatisfy { !$0.isToday })
        #expect(marks(today: "2026-12-27").allSatisfy { !$0.isToday })
        #expect(marks(today: "2026-12-23", ["2026-12-23": 3]).isEmpty)
    }
    @Test func beforeTheFirstRunAndInOtherWeeksNothingIsToday() {
        #expect(marks(today: "2026-12-21", ["2026-12-23": 3]).allSatisfy { !$0.isToday })
        #expect(marks(today: "2027-01-05").allSatisfy { !$0.isToday })
        #expect(marks(today: "2026-12-14").allSatisfy { !$0.isToday })
    }
    @Test func aWeekWithoutRunsHasNone() { #expect(marks(today: "2026-12-23", [:]).isEmpty) }
}
