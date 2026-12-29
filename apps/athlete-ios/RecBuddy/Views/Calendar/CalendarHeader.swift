import SwiftUI

/// The top of every calendar: photo, then the day, then the race countdown.
struct CalendarHeader<Trailing: View>: View {
    let person: CalendarPerson
    let plan: Plan?
    let weekMonday: String
    let date: String
    let windowWeeks: Int?
    var notice: String? = nil
    /// Nil when the photo has nowhere to go.
    let onPhoto: (() -> Void)?
    var onBack: (() -> Void)? = nil
    /// Sits in the top right corner, above the countdown.
    var corner: AnyView? = nil
    @ViewBuilder let trailing: Trailing

    private var countdown: RaceCountdown? {
        RaceCountdown(raceName: plan?.goalRace, raceDate: plan?.goalDate, windowWeeks: windowWeeks, today: DayClock.shared.today)
    }

    var body: some View {
        // The title IS the selected day: it follows the week and month.
        ScreenHeader(initials: person.initials, avatarUrl: person.avatarUrl,
                     photoLabel: person.isOwn ? "Settings" : "\(person.firstName)'s coaches",
                     onPhoto: onPhoto, onBack: onBack,
                     eyebrow: person.isOwn ? plan.flatMap { Self.weekLabel($0, monday: weekMonday) } : person.name,
                     eyebrowColor: person.isOwn ? RB.accent : .white,
                     title: Week.fmtWeekday(date), subtitle: subtitle, notice: notice) {
            trailing
            if corner != nil || countdown != nil {
                VStack(alignment: .trailing, spacing: 6) {
                    corner
                    if let countdown { RaceCountdownLabel(countdown: countdown) }
                }
            }
        }
    }

    private var subtitle: String {
        guard !person.isOwn else { return Week.fmtFullDate(date) }
        guard let plan, let week = Self.weekLabel(plan, monday: weekMonday) else { return Week.fmtShortDate(date) }
        return "\(Week.fmtShortDate(date)), \(week.prefix(1).lowercased() + week.dropFirst())"
    }

    /// "Week 6 of 18", from the training block (start to race) and the week on
    /// screen. Nil without both dates: the stored counters are only defaults,
    /// so showing them would make up a training week.
    static func weekLabel(_ plan: Plan, monday: String) -> String? {
        guard let start = plan.startDate, let goal = plan.goalDate else { return nil }
        let total = Week.blockWeeks(start: start, goal: goal)
        let w = Week.blockWeek(monday: monday, start: start)
        if w < 1 { return "Starts \(Week.fmtShortDate(start))" }
        return "Week \(min(w, total)) of \(total)"
    }
}
