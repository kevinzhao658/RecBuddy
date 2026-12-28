import Testing
@testable import RecBuddy

struct CalendarPersonTests {
    private func person(_ access: CalendarPerson.Access) -> CalendarPerson {
        CalendarPerson(id: "p", name: "Maya Chen", initials: "MC", avatarUrl: nil, access: access)
    }

    @Test func whoCanAddWorkouts() {
        #expect(person(.own).canAdd)
        #expect(person(.coach(permission: "admin")).canAdd)
        #expect(person(.coach(permission: "edit")).canAdd)
        #expect(!person(.coach(permission: "read")).canAdd)
        #expect(!person(.coach(permission: "something new")).canAdd)
    }

    @Test func onlyMyOwnCalendarIsOwn() {
        #expect(person(.own).isOwn)
        #expect(!person(.coach(permission: "admin")).isOwn)
    }

    @Test func firstNameIsForShortLabels() {
        #expect(person(.own).firstName == "Maya")
    }
}
