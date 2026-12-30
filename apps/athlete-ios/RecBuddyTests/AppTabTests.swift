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

    /// Coaches find their athletes inside the calendar tab, so everyone has the same two.
    @Test func everyoneHasTheSameTwoTabs() {
        #expect(AppTab.allCases == [.calendar, .chat])
    }

    @Test func landing() {
        #expect(AppTab.landing(target: nil) == .calendar)
        // A tapped notification wins over the landing tab.
        #expect(AppTab.landing(target: .chat) == .chat)
    }

    @Test func coachOnlyAccountSignsIn() throws {
        let coach = try profile(coach: true, athlete: false)
        #expect(SessionStore.State(profile: coach) == .signedIn(coach))
        #expect(coach.coachAccess)
        #expect(try !profile(coach: false, athlete: true).coachAccess)
        #expect(try !profile(coach: nil, athlete: nil).coachAccess)
    }

    @Test func onlyAConversationTurnsOffSwiping() {
        let r = AppRouter()
        r.tab = .chat
        #expect(!r.inConversation)
        r.setPushed(true, on: .chat)
        #expect(r.inConversation)
        // An open athlete doesn't: you can swipe to Chat and come back to them.
        r.tab = .calendar
        r.setPushed(true, on: .calendar)
        #expect(!r.inConversation)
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

    /// Only someone who chose coaching at sign-up is prompted to add athletes.
    @Test func addingCoachingLaterIsNotRegisteringAsACoach() throws {
        #expect(try profile(coach: true, athlete: false).registeredAsCoach)
        let row = #"{"id":"p1","role":"athlete","is_coach":true,"is_athlete":true,"name":"Dani","email":"d@example.com","initials":"DB"}"#
        let added = try JSONDecoder().decode(Profile.self, from: Data(row.utf8))
        #expect(added.coachAccess && !added.registeredAsCoach)
    }

    /// For a coach that means their own calendar, whoever was open before.
    @Test func aCelebrationOpensACoachsOwnCalendar() throws {
        let dani = try profile(coach: true, athlete: true)
        let me = CalendarPerson(me: dani)
        let maya = CalendarPerson(id: "p2", name: "Maya Chen", initials: "MC", avatarUrl: nil, access: .coach(permission: "edit"))
        #expect(AthletesView.path([], openWorkoutId: "w1", me: me) == [me])
        #expect(AthletesView.path([maya], openWorkoutId: "w1", me: me) == [me])
        #expect(AthletesView.path([maya], openWorkoutId: nil, me: me) == [maya])
    }
}
