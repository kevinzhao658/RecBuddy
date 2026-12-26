import SwiftUI

/// One calendar: this week's workouts, which unfold into the whole month.
struct FoldingCalendar: View {
    let store: PlanStore
    let selected: String
    let unit: Unit
    @Binding var open: Bool
    @Binding var month: String
    let onPick: (String) -> Void
    let onToday: () -> Void
    /// Folded, a sideways swipe changes the week.
    let onStepWeek: (Int) -> Void
    /// The whole card should be on screen: it just opened, or was pushed up while folded.
    let onReveal: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var today: String { Week.todayISO() }

    var body: some View {
        VStack(spacing: 6) {
            heading
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["M", "T", "W", "T", "F", "S", "S"][i]).frame(maxWidth: .infinity)
                }
            }
            .font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.65))
            .accessibilityHidden(true)
            VStack(spacing: 2) {
                ForEach(open ? CalendarFold.rows(month: month) : [store.weekDates], id: \.first) { row in
                    HStack(alignment: .top, spacing: 2) {
                        ForEach(row, id: \.self) { date in
                            if open { monthDay(date) } else { weekDay(date) }
                        }
                    }
                    .transition(.opacity)
                }
            }
            .clipped()
            Capsule().fill(.white.opacity(0.35)).frame(width: 32, height: 4)
                .frame(maxWidth: .infinity, minHeight: 20)
                .contentShape(Rectangle())
                .onTapGesture { setOpen(!open) }
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10).padding(.top, 4)
        .glassCard()
        .contentShape(Rectangle())
        // Before the page's own scrolling and the swipe between tabs.
        .highPriorityGesture(DragGesture(minimumDistance: 16).onEnded { g in
            if let by = CalendarFold.step(sideways: g.translation.width, vertical: g.translation.height) { step(by) }
            else if !open, g.translation.height < 0 { onReveal() }
            else { setOpen(CalendarFold.isOpen(afterDragging: g.translation.height, sideways: g.translation.width, from: open)) }
        })
        .accessibilityAction(named: open ? "Next month" : "Next week") { step(1) }
        .accessibilityAction(named: open ? "Previous month" : "Previous week") { step(-1) }
    }

    private var heading: some View {
        HStack(spacing: 4) {
            Button { setOpen(!open) } label: {
                Text(CalendarFold.heading(open: open, monday: store.weekMonday, month: month))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityHint(open ? "Shows one week" : "Shows the whole month")
            if selected != today || !(open ? sameMonth(today) : store.weekDates.contains(today)) {
                Button(action: onToday) {
                    Text("Today").font(.footnote.weight(.semibold)).foregroundStyle(RB.accent)
                        .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Back to today")
                .transition(.opacity)
            }
            if open {
                arrow("chevron.left", "Previous month", -1)
                arrow("chevron.right", "Next month", 1)
            }
            Button { setOpen(!open) } label: {
                Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 180 : 0))
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 32, height: 44).contentShape(Rectangle())
            }
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .padding(.leading, 6)
    }

    private func arrow(_ icon: String, _ label: String, _ by: Int) -> some View {
        Button { step(by) } label: {
            Image(systemName: icon).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                .frame(width: 32, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func sameMonth(_ date: String) -> Bool { Week.firstOfMonth(date) == Week.firstOfMonth(month) }

    private func setOpen(_ now: Bool) {
        guard now != open else { return }
        if now { month = selected }
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
            open = now
            if now { onReveal() }
        }
    }

    private func step(_ by: Int) {
        if open { month = Week.addMonths(Week.firstOfMonth(month), by) } else { onStepWeek(by) }
    }

    // MARK: - Days

    private func number(_ date: String) -> some View {
        Text(String(Int(date.suffix(2)) ?? 0))
            .font(.subheadline.weight(date == today || date == selected ? .bold : .medium))
            .foregroundStyle(date == today ? RB.accent : .white)
    }

    private func dayButton(_ date: String, spoken: [String], @ViewBuilder label: () -> some View) -> some View {
        Button { onPick(date) } label: {
            label()
                .frame(maxWidth: .infinity)
                .background(date == selected ? Color.white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(date == selected ? 0.8 : 0), lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(([Week.fmtDayDate(date)] + spoken).joined(separator: ", "))
        .accessibilityAddTraits(date == selected ? .isSelected : [])
    }

    private func weekDay(_ date: String) -> some View {
        let workouts = store.workoutsByDate[date] ?? [], extras = store.standaloneByDate[date] ?? []
        let pairs = WeekStripLogic.capped(WeekStripLogic.pairs(workouts: workouts, extras: extras, unit: unit))
        return dayButton(date, spoken: MonthMarks.spoken(workouts)) {
            VStack(spacing: 8) {
                number(date)
                if WeekStripLogic.isRestOnly(workouts: workouts, extras: extras) {
                    pair(TypeBadge.symbol(for: "rest"), .white.opacity(0.6), "Rest")
                }
                ForEach(Array(pairs.shown.enumerated()), id: \.offset) { _, p in
                    switch p.icon {
                    case .type(let t): pair(TypeBadge.symbol(for: t), TypeBadge.tint(for: t), p.text)
                    case .sport(let s): pair(s == "ride" ? "bicycle" : s == "swim" ? "figure.pool.swim" : "figure.run", .green, p.text)
                    }
                }
                if pairs.overflow > 0 { Text("+\(pairs.overflow)").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.7)) }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 88)
        }
    }

    private func pair(_ icon: String, _ tint: Color, _ text: String?) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(tint).frame(height: 16)
            Text(text ?? " ").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func monthDay(_ date: String) -> some View {
        let workouts = store.monthWorkouts[date] ?? []
        return dayButton(date, spoken: MonthMarks.spoken(workouts)) {
            VStack(spacing: 4) { number(date); MonthMarks(workouts: workouts) }
                .padding(.vertical, 5)
                .frame(minHeight: 43)
                .opacity(sameMonth(date) ? 1 : 0.4)
        }
    }
}
