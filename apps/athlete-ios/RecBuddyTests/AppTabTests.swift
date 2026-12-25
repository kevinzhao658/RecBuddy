import Testing
import Foundation
@testable import RecBuddy

@MainActor
struct AppTabTests {
    private func profile(coach: Bool?, athlete: Bool?) throws -> Profile {
        var row: [String: Any] = ["id": "p1", "role": coach == true ? "coach" : "athlete", "name": "Dani", "email": "d@example.com", "initials": "DB"]
        if let coach { row["is_coach"] = coach }
        if let athlete { row["is_athlete"] = athlete }
        return try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: row))
    }

    @Test func coachesGetAnAthletesTab() {
        #expect(AppTab.available(isCoach: true) == [.calendar, .athletes, .chat])
        #expect(AppTab.available(isCoach: false) == [.calendar, .chat])
    }

    @Test func landing() {
        #expect(AppTab.landing(isCoach: true, target: nil) == .athletes)
        #expect(AppTab.landing(isCoach: false, target: nil) == .calendar)
        // A tapped notification wins over the landing tab.
        #expect(AppTab.landing(isCoach: true, target: .chat) == .chat)
        #expect(AppTab.landing(isCoach: false, target: .chat) == .chat)
    }

    @Test func neighborsStopAtBothEnds() {
        let coach = AppTab.available(isCoach: true), athlete = AppTab.available(isCoach: false)
        #expect(AppTab.calendar.neighbor(1, in: coach) == .athletes)
        #expect(AppTab.chat.neighbor(-1, in: coach) == .athletes)
        #expect(AppTab.calendar.neighbor(1, in: athlete) == .chat)
        #expect(AppTab.calendar.neighbor(-1, in: coach) == nil)
        #expect(AppTab.chat.neighbor(1, in: athlete) == nil)
    }

    @Test func coachOnlyAccountSignsIn() throws {
        let coach = try profile(coach: true, athlete: false)
        #expect(SessionStore.State(profile: coach) == .signedIn(coach))
        #expect(coach.coachAccess)
        #expect(try !profile(coach: false, athlete: true).coachAccess)
        #expect(try !profile(coach: nil, athlete: nil).coachAccess)
    }

    @Test func pushedScreensTurnOffSwipingOnlyOnTheirTab() {
        let r = AppRouter()
        r.tab = .chat
        #expect(r.atTabRoot)
        r.setPushed(true, on: .chat)
        #expect(!r.atTabRoot)
        r.tab = .calendar
        #expect(r.atTabRoot)
    }

    @Test @MainActor func aCelebrationOpensItsWorkoutAndAMessageOpensItsChat() {
        let router = AppRouter()
        #expect(router.target == nil)
        router.open(notification: ["workout_id": "w1"])
        #expect(router.openWorkoutId == "w1")
        #expect(!router.openChat)
        #expect(router.target == .calendar)

        let other = AppRouter()
        other.open(notification: ["thread_id": "t1", "message_id": "m1"])
        #expect(other.openThreadId == "t1")
        #expect(other.openChat)
        #expect(other.openWorkoutId == nil)
        #expect(other.target == .chat)
    }

    @Test func aCoachWhoTapsACelebrationLandsOnTheirCalendar() {
        #expect(AppTab.landing(isCoach: true, target: .calendar) == .calendar)
    }
}
