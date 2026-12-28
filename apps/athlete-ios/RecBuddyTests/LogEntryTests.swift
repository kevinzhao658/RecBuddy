import Foundation
import Testing
@testable import RecBuddy

struct LogEntryTests {
    @Test func aRunsTimeComesFromDistanceAndPace() {
        var e = LogEntry(activity: "run", miles: 8, paceSeconds: 540)
        #expect(e.totalSeconds == 72 * 60)
        #expect(e.pace == "9:00/mi")
        #expect(e.isComplete)
        e.paceSeconds = nil
        #expect(!e.isComplete && !e.isEmpty)
    }

    @Test func rideAndSwimTimesAreChosen() {
        let e = LogEntry(activity: "ride", miles: 20, paceSeconds: 540, seconds: 3661)
        #expect(e.totalSeconds == 3661)
        #expect(e.pace == nil)
        #expect(!LogEntry(activity: "ride", miles: 20, seconds: 0).isComplete)
        #expect(!LogEntry(activity: "swim", miles: 0, seconds: 60).isComplete)
    }

    @Test func switchingSportCarriesTheTimeAndKeepsTheDistance() {
        var e = LogEntry(activity: "run", miles: 6, paceSeconds: 600)
        e.setActivity("ride")
        #expect(e.seconds == 3600)
        e.setActivity("swim")
        #expect(e.miles == 6)
        // A time already chosen stays.
        var chosen = LogEntry(activity: "run", miles: 6, paceSeconds: 600, seconds: 100)
        chosen.setActivity("ride")
        #expect(chosen.seconds == 100)
    }

    @Test func aSwimKeepsItsMetersUntilItIsSaved() {
        var e = LogEntry(activity: "swim")
        e.meters = 1500
        #expect(e.meters == 1500)
        #expect(e.savedMiles == 0.93)   // stored to the hundredth, as always
    }

    @Test func onlyRidesSavePower() {
        #expect(LogEntry(activity: "ride", watts: 210).savedWatts == 210)
        #expect(LogEntry(activity: "run", watts: 210).savedWatts == nil)
    }

    @Test func numbersOutsideTheDialAreStillOnIt() {
        #expect(DialMath.steps(40...220, by: 1, including: nil).count == 181)
        #expect(DialMath.steps(25...100, by: 25, including: 60) == [25, 50, 60, 75, 100])
        #expect(DialMath.steps(25...100, by: 25, including: 50) == [25, 50, 75, 100])
        #expect(DialMath.steps(25...100, by: 25, including: 1000).last == 1000)
    }

    @Test func clockTextShowsSecondsOnlyInTheTimeItself() {
        #expect(DialMath.hms(3661) == (1, 1, 1))
        #expect(DialMath.seconds(h: 1, m: 1, s: 1) == 3661)
    }
}

@MainActor struct DayClockTests {
    @Test func theClockChangesOnlyWithTheDay() {
        let clock = DayClock(today: "2026-12-26")
        clock.tick(to: "2026-12-27")
        #expect(clock.today == "2026-12-27")
    }
}
