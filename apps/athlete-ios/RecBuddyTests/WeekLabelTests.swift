import Foundation
import SwiftUI
import Testing
@testable import RecBuddy

@MainActor struct WeekLabelTests {
    private func label(start: String?, goal: String?) -> String? {
        let plan = Plan(id: "p", athleteId: "a", goalRace: nil, goalDate: goal, goalDistance: nil, goalTime: nil,
                        goalPace: nil, startDate: start, planWeek: 1, planWeeks: 12, status: "On track")
        return CalendarHeader<EmptyView>.weekLabel(plan, monday: "2026-07-06")
    }

    @Test func countsFromTheStartToTheRace() {
        #expect(label(start: "2026-06-08", goal: "2026-08-23") == "Week 5 of 11")
    }

    @Test func saysNothingWithoutBothDates() {
        #expect(label(start: nil, goal: nil) == nil)
        #expect(label(start: nil, goal: "2026-08-23") == nil)
        #expect(label(start: "2026-06-08", goal: nil) == nil)
    }
}

struct PendingNameTests {
    @Test func aLongNameIsShortenedSoSignUpAnswersAreKept() {
        #expect(SessionStore.PendingProfile(name: " " + String(repeating: "x", count: 80) + " ").savedName?.count == 50)
        #expect(SessionStore.PendingProfile(name: "  ").savedName == nil)
        #expect(SessionStore.PendingProfile().savedName == nil)
    }
}
