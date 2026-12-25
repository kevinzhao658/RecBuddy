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
        HStack(spacing: 12) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to athletes")
                .padding(.trailing, -6)
            }
            Button { onPhoto?() } label: {
                PersonAvatar(initials: person.initials, url: person.avatarUrl)
            }
            .buttonStyle(.plain)
            .disabled(onPhoto == nil)
            .accessibilityLabel(person.isOwn ? "Settings" : "\(person.firstName)'s coaches")
            .accessibilityHidden(onPhoto == nil)

            VStack(alignment: .leading, spacing: 2) {
                if !person.isOwn {
                    Text(person.name).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                } else if let plan {
                    Text(Self.weekLabel(plan, monday: weekMonday))
                        .font(.footnote.weight(.semibold)).foregroundStyle(RB.accent)
                }
                // The title IS the selected day: it follows the week and month.
                Text(Week.fmtWeekday(date))
                    .font(.title.bold())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(RB.textMute)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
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
