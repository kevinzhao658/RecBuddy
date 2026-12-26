import SwiftUI

/// The top of every calendar: photo, then the day, then the race ring.
struct CalendarHeader<Trailing: View>: View {
    let person: CalendarPerson
    let plan: Plan?
    let weekMonday: String
    let date: String
    let windowWeeks: Int?
    /// Nil when the photo has nowhere to go.
    let onPhoto: (() -> Void)?
    var onBack: (() -> Void)? = nil
    @ViewBuilder let trailing: Trailing

    private var countdown: RaceCountdown? {
        RaceCountdown(raceName: plan?.goalRace, raceDate: plan?.goalDate, startDate: plan?.startDate,
                      planWeek: plan?.planWeek, planWeeks: plan?.planWeeks,
                      windowWeeks: windowWeeks, today: Week.todayISO())
    }

    var body: some View {
        // The title IS the selected day: it follows the week and month.
        ScreenHeader(initials: person.initials, avatarUrl: person.avatarUrl,
                     photoLabel: person.isOwn ? "Settings" : "\(person.firstName)'s coaches",
                     onPhoto: onPhoto, onBack: onBack,
                     eyebrow: person.isOwn ? plan.map { Self.weekLabel($0, monday: weekMonday) } : person.name,
                     eyebrowColor: person.isOwn ? RB.accent : .white,
                     title: Week.fmtWeekday(date), subtitle: subtitle) {
            trailing
            if let countdown { RaceRing(countdown: countdown) }
        }
    }

    private var subtitle: String {
        guard !person.isOwn else { return Week.fmtFullDate(date) }
        guard let plan else { return Week.fmtShortDate(date) }
        let week = Self.weekLabel(plan, monday: weekMonday)
        return "\(Week.fmtShortDate(date)), \(week.prefix(1).lowercased() + week.dropFirst())"
    }

    /// "Week 6 of 18", from the training block (start to race) and the week on
    /// screen. Uses the stored counters when no start date is set.
    static func weekLabel(_ plan: Plan, monday: String) -> String {
        if let start = plan.startDate, let goal = plan.goalDate {
            let total = Week.blockWeeks(start: start, goal: goal)
            let w = Week.blockWeek(monday: monday, start: start)
            if w < 1 { return "Starts \(Week.fmtShortDate(start))" }
            return "Week \(min(w, total)) of \(total)"
        }
        return "Week \(plan.planWeek) of \(plan.planWeeks)"
    }
}
