import SwiftUI

/// A month of days with a dot per planned workout and a check per finished one.
struct MonthGridView: View {
    @Binding var anchor: String
    let workouts: [String: [Workout]]
    /// Choosing days fills each one; the calendar only outlines the day it shows.
    var fillsSelection = false
    let isSelected: (String) -> Bool
    let onPick: (String) -> Void

    var body: some View {
        VStack(spacing: 12) {
            // Month nav row
            HStack {
                Button {
                    anchor = Week.addMonths(Week.firstOfMonth(anchor), -1)
                } label: {
                    Image(systemName: "chevron.left").foregroundStyle(RB.textMute).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                Spacer()
                Text(Week.fmtMonthYear(anchor))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    anchor = Week.addMonths(Week.firstOfMonth(anchor), 1)
                } label: {
                    Image(systemName: "chevron.right").foregroundStyle(RB.textMute).frame(width: 44, height: 44).contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)

            // Calendar grid card
            VStack(spacing: 8) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 4) {
                    // Weekday headers (Mon-first to match week math)
                    ForEach(0..<7, id: \.self) { i in
                        Text(["M", "T", "W", "T", "F", "S", "S"][i])
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(RB.textFaint)
                            .frame(maxWidth: .infinity)
                    }
                    // Day cells
                    ForEach(Week.monthGridDates(anchor: anchor), id: \.self) { date in
                        monthDayCell(date: date)
                    }
                }
            }
            .padding(12)
            .rbCard()
        }
    }

    private func monthDayCell(date: String) -> some View {
        let currentMonth = Week.firstOfMonth(date) == Week.firstOfMonth(anchor)
        let isToday = date == Week.todayISO()
        let selected = isSelected(date)
        let dayWorkouts = workouts[date] ?? []
        let dayNum = String(Int(date.suffix(2)) ?? 0)

        return Button {
            onPick(date)
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    if fillsSelection, selected {
                        Circle()
                            .fill(RB.accent)
                            .frame(width: 28, height: 28)
                    } else if isToday {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 28, height: 28)
                    } else if selected {
                        Circle()
                            .stroke(RB.accent, lineWidth: 1.5)
                            .frame(width: 28, height: 28)
                    }
                    Text(dayNum)
                        .font(.caption.weight(isToday || selected ? .bold : .regular))
                        .foregroundStyle(
                            fillsSelection && selected ? RB.onAccent :
                            isToday ? Color.black :
                            selected ? RB.accent :
                            currentMonth ? Color.white : RB.textFaint
                        )
                }
                .frame(height: 28)

                // One dot per workout in accent (a checkmark once done),
                // up to three, then "+N".
                if !dayWorkouts.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(dayWorkouts.prefix(3)) { w in
                            if w.status == "done" {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(TypeBadge.tint(for: w.type))
                            } else {
                                Circle()
                                    .fill(TypeBadge.tint(for: w.type))
                                    .frame(width: 5, height: 5)
                            }
                        }
                        if dayWorkouts.count > 3 {
                            Text("+\(dayWorkouts.count - 3)")
                                .font(.system(size: 8))
                                .foregroundStyle(RB.textFaint)
                        }
                    }
                    .frame(height: 6)
                } else {
                    Color.clear.frame(width: 4, height: 4)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenDay(date, dayWorkouts))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func spokenDay(_ date: String, _ list: [Workout]) -> String {
        let titles = list.map { $0.status == "done" ? "\($0.title), done" : $0.title }
        return ([Week.fmtDayDate(date)] + titles).joined(separator: ", ")
    }
}

/// What each workout icon and color means, under both the week and the month.
struct TypeLegend: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                legendItem("easy", "Easy")
                legendItem("long", "Long")
                legendItem("speed", "Intervals")
                legendItem("tempo", "Tempo")
            }
            HStack(spacing: 14) {
                legendItem("recovery", "Recovery")
                legendItem("cross", "Cross")
                legendItem("rest", "Rest")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)   // larger sizes break the words apart
    }

    private func legendItem(_ type: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: TypeBadge.symbol(for: type))
                .font(.caption2)
                .foregroundStyle(TypeBadge.tint(for: type))
            Text(label)
                .font(.caption)
                .foregroundStyle(RB.textMute)
        }
    }
}
