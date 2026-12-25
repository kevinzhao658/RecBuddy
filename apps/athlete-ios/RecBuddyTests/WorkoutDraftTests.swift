import Testing
import Foundation
import Supabase
@testable import RecBuddy

struct WorkoutDraftTests {
    private func workout(type: String = "easy", title: String = "Easy Run", dist: Double? = nil, pace: String? = nil,
                         est: Int? = nil, dur: Int? = nil, note: String? = nil, sets: [[String]] = []) -> Workout {
        Workout(id: "w", planId: "p", athleteId: "a", date: "2026-12-24", type: type, title: title, dist: dist,
                pace: pace, estMinutes: est, dur: dur, note: note, sets: sets, status: "planned")
    }

    // MARK: Title

    @Test func theTitleFollowsTheTypeUntilTypedOver() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        #expect(d.title == "Easy Run")
        d.setType("tempo"); #expect(d.title == "Tempo Run")
        d.setType("speed"); #expect(d.title == "Intervals")
        d.setTitle("Hill Repeats")
        d.setType("long"); #expect(d.title == "Hill Repeats")
    }

    @Test func clearingTheTitleRestoresTheDefault() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.setTitle("Hill Repeats"); d.setTitle("  ")
        #expect(d.fields["title"] == .string("Easy Run"))
        d.setType("recovery"); #expect(d.title == "Recovery Run")
    }

    @Test func customAndRaceTitlesSurviveATypeChange() {
        var d = WorkoutDraft(editing: workout(type: "race", title: "Harbor City Half"))
        #expect(d.type == "race")
        d.setType("long"); #expect(d.title == "Harbor City Half")
    }

    @Test func everyTypeHasTheWebsitesDefault() {
        let expected = ["easy": "Easy Run", "long": "Long Run", "speed": "Intervals", "tempo": "Tempo Run",
                        "recovery": "Recovery Run", "cross": "Cross Training", "rest": "Rest Day", "other": "Other"]
        #expect(WorkoutDraft.types.count == 8)
        for t in WorkoutDraft.types { #expect(WorkoutDraft.defaultTitle(t) == expected[t]) }
    }

    // MARK: Two of three (same cases as WorkoutFields.test.tsx)

    @Test func distanceAndTimeGiveThePace() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.setMiles(5); d.setMinutes(50)
        #expect(d.paceSeconds == 600)
    }

    @Test func paceAndTimeGiveTheDistance() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.setPace(600); d.setMinutes(60)
        #expect(d.miles == 6)
    }

    @Test func theLastTwoTouchedWin() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.setMiles(4); d.setPace(540)
        #expect(d.minutes == 36)
        d.setMinutes(45)
        #expect(d.miles == 5)
        #expect(d.paceSeconds == 540)
    }

    @Test func editingStartsFromTheDistanceAndPaceItHas() {
        var d = WorkoutDraft(editing: workout(dist: 5, pace: "9:00/mi", est: 45))
        d.setMiles(10)
        #expect(d.minutes == 90)
        #expect(d.paceSeconds == 540)
    }

    @Test func clearingAValueNeverDividesByIt() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.setMiles(5); d.setMinutes(50); d.setMiles(0)
        #expect(d.miles == nil)
        #expect(d.paceSeconds == 600)
    }

    @Test func crossAndOtherSaveNoDistanceOrPace() {
        var d = WorkoutDraft(editing: workout(dist: 5, pace: "9:00/mi", est: 45))
        for t in ["cross", "other"] {
            d.setType(t)
            #expect(!d.hasDistance)
            #expect(d.fields["dist"] == .null)
            #expect(d.fields["pace"] == .null)
            #expect(d.fields["est_minutes"] == .integer(45))
        }
        d.setType("easy")   // landing on Cross by accident loses nothing
        #expect(d.miles == 5)
        #expect(d.paceSeconds == 540)
    }

    // MARK: Leaving things alone

    @Test func anUntouchedWorkoutSavesExactlyWhatItHad() {
        let d = WorkoutDraft(editing: workout(dist: 13.11, pace: "8:03/mi", est: nil, dur: 30, note: "Relax", sets: [["Main", "3 x 1 mi"]]))
        #expect(d.fields["dist"] == .double(13.11))
        #expect(d.fields["pace"] == .string("8:03/mi"))
        #expect(d.fields["est_minutes"] == .null)
        #expect(d.fields["dur"] == .integer(30))
        #expect(d.fields["note"] == .string("Relax"))
        #expect(d.fields["sets"] == .array([.array([.string("Main"), .string("3 x 1 mi")])]))
    }

    @Test func aPaceItCannotReadIsKept() {
        var d = WorkoutDraft(editing: workout(dist: 5, pace: "conversational"))
        #expect(d.fields["pace"] == .string("conversational"))
        d.setPace(500)
        #expect(d.fields["pace"] == .string("8:20/mi"))
    }

    @Test func blankStepsAndNotesAreNotSaved() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.steps = [["", " "], ["Warm-up", ""]]; d.note = "  "
        #expect(d.fields["sets"] == .array([.array([.string("Warm-up"), .string("")])]))
        #expect(d.fields["note"] == .null)
    }

    // MARK: Days

    @Test func theLastDayStays() {
        var d = WorkoutDraft(newOn: "2026-12-24")
        d.toggleDay("2026-12-24"); #expect(d.days == ["2026-12-24"])
        d.toggleDay("2026-12-26"); d.toggleDay("2026-12-24")
        #expect(d.days == ["2026-12-26"])
    }

    @Test func noMoreDaysThanTheServerTakes() {
        var d = WorkoutDraft(newOn: "2026-01-01")
        for i in 1..<80 { d.toggleDay(Week.addDays("2026-01-01", i)) }
        #expect(d.days.count == WorkoutDraft.maxDays)
    }
}
