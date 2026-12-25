import SwiftUI

/// The calendar everyone sees, for any person. It only knows how to show and
/// pick days. Whatever belongs to your own account (Apple Health, the widget,
/// coach requests) lives in OwnCalendarScreen and must stay out of this file,
/// so opening an athlete's calendar can never touch it.
struct PersonCalendarView<Trailing: View, Banners: View>: View {
    let person: CalendarPerson
    let store: PlanStore
    /// When the ring turns green; nil means never.
    let windowWeeks: Int?
    var emptyWeekText = "No workouts this week."
    let onPhoto: (() -> Void)?
    var onBack: (() -> Void)? = nil
    let refresh: () async -> Void
    /// Runs in place of `refresh` after adding or editing a workout.
    var onSaved: (() async -> Void)? = nil
    /// A workout to open once its week has loaded. Cleared when it opens.
    var openWorkout: Binding<Workout?> = .constant(nil)
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let banners: Banners

    @State private var selected: Workout?
    @State private var adding = false
    @State private var selectedExtra: WorkoutActual?
    // Which volume the weekly mileage gauge shows (chip only appears when the
    // week has any cross volume).
    @State private var showCrossMileage = false
    // The week strip's selected day (today when the week contains it).
    @State private var selectedDate: String = Week.todayISO()
    @AppStorage("unit") private var unitRaw = "mi"
    private var unit: Unit { Unit(rawValue: unitRaw) ?? .mi }

    private enum Mode { case month, week }
    @State private var mode: Mode = .week
    @State private var monthAnchor: String = Week.todayISO()

    // The headliner shows the SELECTED day (today by default) — the week
    // columns pilot it. selectedDate is always inside the displayed week.
    private var todayWorkouts: [Workout] {
        (store.workoutsByDate[selectedDate] ?? [])
            .filter { $0.type != "rest" && $0.status != "rest" }
    }

    private var todayExtras: [WorkoutActual] {
        store.standaloneByDate[selectedDate] ?? []
    }

    // Today's stack order: still-to-do workouts first (in plan order), completed
    // ones sink to the bottom.
    private var uncompletedToday: [Workout] { todayWorkouts.filter { $0.status != "done" } }
    private var orderedToday: [Workout] { uncompletedToday + todayWorkouts.filter { $0.status == "done" } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CalendarHeader(person: person, plan: store.plan, weekMonday: store.weekMonday,
                               date: selectedDate, windowWeeks: windowWeeks,
                               onPhoto: onPhoto, onBack: onBack) { trailing }
                    .padding(.top, 12)

                banners

                // Always present: an unplanned week just reads zero.
                mileageBlock

                // The selected day's activities as a to-do list, one row per
                // activity, key figure emphasized.
                headlinerSection

                addRow

                modeToggle

                if mode == .week { weekSection } else { monthSection }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 56) // clears the tab bar so the month legend is fully visible
        }
        // In its own task: SwiftUI cancels a pull to refresh when the screen
        // redraws, and loading redraws it right away.
        .refreshable { await Task { await refresh() }.value }
        .background(RB.bg.ignoresSafeArea())
        .task(id: monthAnchor) { await store.loadMonth(anchor: monthAnchor) }
        .sheet(item: $selected) { w in
            WorkoutDetailSheet(workout: w, store: store, unit: unit, onEdited: showSaved,
                               athleteName: person.isOwn ? nil : person.name)
        }
        .sheet(isPresented: $adding) {
            WorkoutFormView(form: WorkoutForm(athleteId: person.id, isOwn: person.isOwn, day: selectedDate),
                            onDone: showSaved)
        }
        .sheet(item: $selectedExtra) { a in
            ExtraActivitySheet(actual: a, store: store, unit: unit)
        }
        .onChange(of: openWorkout.wrappedValue, initial: true) { _, workout in
            guard let workout else { return }
            openWorkout.wrappedValue = nil
            Task { await show(day: workout.date); selected = workout }
        }
        .onChange(of: store.weekMonday) { _, _ in
            selectedDate = WeekStripLogic.defaultSelection(weekDates: store.weekDates,
                                                           today: Week.todayISO())
        }
    }

    // MARK: - Weekly Mileage Block

    private var mileageBlock: some View {
        // Run and cross volumes never mix — the chip swaps which one the gauge
        // shows. Pure runners never see the chip (zero added chrome). Cross is
        // DONE-ONLY (no projected total — the athlete picks the sport): an
        // icon + total per sport, all in the standard accent, mirroring the
        // coach's cross mileage row. Swims read in meters.
        let cross = showCrossMileage && store.weekHasCrossVolume
        let planned = store.weekPlannedRunMiles
        let done = store.weekDoneRunMiles
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                RBLabel("WEEKLY MILEAGE")
                if store.weekHasCrossVolume {
                    mileageModeToggle
                }
                Spacer()
                if !cross {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(fmtMiles(done))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(RB.accent)
                        Text("/ \(fmtMiles(planned)) mi")
                            .font(.subheadline)
                            .foregroundStyle(RB.textMute)
                    }
                }
            }
            if cross {
                let s = store.weekCrossDoneBySport
                if s.ride > 0 || s.swim > 0 || s.run > 0 {
                    HStack(spacing: 16) {
                        if s.ride > 0 { crossTotal("bicycle", "\(fmtMiles(s.ride)) mi") }
                        if s.swim > 0 { crossTotal("figure.pool.swim", SportMetrics.metersText(miles: s.swim)) }
                        if s.run > 0 { crossTotal("figure.run", "\(fmtMiles(s.run)) mi") }
                    }
                } else {
                    Text("No cross logged yet")
                        .font(.caption)
                        .foregroundStyle(RB.textFaint)
                }
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(RB.surface2)
                        let frac = planned > 0 ? min(done / planned, 1.0) : 0.0
                        Capsule()
                            .fill(RB.accent)
                            .frame(width: proxy.size.width * CGFloat(frac))
                    }
                }
                .frame(height: 6)
                if planned > 0 {
                    Text("\(fmtMiles(max(planned - done, 0))) mi to go this week")
                        .font(.caption)
                        .foregroundStyle(RB.textFaint)
                } else {
                    // Done volume with nothing planned (e.g. off-plan extras only).
                    Text("No runs planned this week")
                        .font(.caption)
                        .foregroundStyle(RB.textFaint)
                }
            }
        }
    }

    /// Icon + distance for one cross sport — sized so all three fit one line.
    private func crossTotal(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(RB.accent)
            Text(text)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    /// Tiny Run/Cross swap beside the gauge label.
    private var mileageModeToggle: some View {
        HStack(spacing: 2) {
            mileageChip("Run", isCross: false)
            mileageChip("Cross", isCross: true)
        }
        .padding(2)
        .background(RB.surface2)
        .clipShape(Capsule())
    }

    private func mileageChip(_ label: String, isCross: Bool) -> some View {
        let selected = showCrossMileage == isCross
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { showCrossMileage = isCross }
        } label: {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(selected ? RB.accent : RB.textFaint)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(selected ? RB.accent.opacity(0.12) : .clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) mileage")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - TODAY Headliner Stack

    /// The headliner deck (verbatim), overlaid with the Today chip when
    /// navigated off today. An empty/rest selected day shows
    /// a quiet placeholder card instead of nothing.
    private var headlinerSection: some View {
        ZStack(alignment: .topTrailing) {
            if !orderedToday.isEmpty || !todayExtras.isEmpty {
                dayRowsPanel
            } else {
                emptyDayCard
            }
            if selectedDate != Week.todayISO() {
                todayChip
                    .offset(x: -6, y: -9)
                    .zIndex(10)
            }
        }
    }

    /// The selected day as a to-do list: one CARD per activity (to-dos first,
    /// completed sink and fade), extras appended — distinct items with air
    /// between them. Each row: type tile, title, a quiet key-figure subtitle
    /// (distance · pace for runs, total time for cross/other, logged actuals
    /// once done), and the bubble/checkmark status on the right. Tapping a
    /// row opens the detail sheet.
    private var dayRowsPanel: some View {
        VStack(spacing: 8) {
            ForEach(orderedToday, id: \.id) { w in
                workoutRow(w)
            }
            ForEach(todayExtras, id: \.id) { a in
                extraRow(a)
            }
        }
    }

    private func workoutRow(_ w: Workout) -> some View {
        let isDone = w.status == "done"
        return Button { selected = w } label: {
            HStack(spacing: 12) {
                iconTile(type: w.type, size: 38, cornerRadius: 10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(w.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let sub = rowSubtitle(w) {
                        Text(sub)
                            .font(.footnote)
                            .foregroundStyle(RB.textMute)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                statusMark(done: isDone)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(RB.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            // Today's activities carry a white outline — other days' rows
            // stay on the quiet hairline.
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(selectedDate == Week.todayISO() ? Color.white.opacity(0.7) : RB.line,
                        lineWidth: selectedDate == Week.todayISO() ? 1.5 : 1))
            .contentShape(Rectangle())
            .opacity(isDone ? 0.6 : 1)
        }
        .buttonStyle(.plain)
    }

    /// The row's completion affordance: an empty bubble while pending; a
    /// filled accent checkmark once done. No labels — the bubble IS the state.
    private func statusMark(done: Bool) -> some View {
        Group {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(RB.accent)
            } else {
                Circle()
                    .stroke(RB.textFaint, lineWidth: 1.5)
                    .frame(width: 19, height: 19)
            }
        }
        // Fixed width keeps every bubble on the same center line.
        .frame(width: 24)
        .accessibilityLabel(done ? "Completed" : "To do")
    }

    private func extraRow(_ a: WorkoutActual) -> some View {
        Button { selectedExtra = a } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(RB.surface2)
                        .frame(width: 38, height: 38)
                    Image(systemName: a.activitySymbol)
                        .font(.subheadline)
                        .foregroundStyle(RB.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(a.extraTitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(a.distDisplay(unit: unit)) · \(a.time)")
                        .font(.footnote)
                        .foregroundStyle(RB.textMute)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                statusMark(done: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(RB.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            // Today's activities carry a white outline — other days' rows
            // stay on the quiet hairline.
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(selectedDate == Week.todayISO() ? Color.white.opacity(0.7) : RB.line,
                        lineWidth: selectedDate == Week.todayISO() ? 1.5 : 1))
            .contentShape(Rectangle())
            .opacity(0.6)
        }
        .buttonStyle(.plain)
    }

    /// The row's key figure. Logged results win (sport-aware: meters for
    /// swims, elapsed time when there's no pace); otherwise the prescription —
    /// distance · pace for runs, apostrophe minutes for time-based types.
    private func rowSubtitle(_ w: Workout) -> String? {
        if w.status == "done", let a = store.actualsByWorkout[w.id] {
            if let pace = a.pace {
                return "\(a.distDisplay(unit: unit)) · \(Units.fmtPace(pace, unit))"
            }
            return "\(a.distDisplay(unit: unit)) · \(a.time)"
        }
        if w.type == "cross" || w.type == "other" {
            let mins = EstMinutes.compute(type: w.type, estMinutes: w.estMinutes,
                                          dist: nil, pace: nil, dur: w.dur)
            return mins > 0 ? "\(mins)' total" : nil
        }
        if let d = w.dist {
            var sub = "\(Units.fmtDist(d, unit)) \(unit.rawValue)"
            if let p = w.pace, !p.isEmpty { sub += " · \(Units.fmtPace(p, unit))" }
            return sub
        }
        if let mins = w.estMinutes ?? w.dur { return "\(mins)' total" }
        return nil
    }

    /// Unified day selection — the headliner follows, the week navigates
    /// beneath when the picked day lives outside the loaded week, and the
    /// month grid re-centers when the pick crosses months. Shared by the week
    /// strip, the month grid, and the Today chip.
    private func pickDay(_ date: String) {
        if mode == .month, Week.firstOfMonth(date) != Week.firstOfMonth(monthAnchor) {
            monthAnchor = date
        }
        if store.weekDates.contains(date) {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                selectedDate = date
            }
        } else {
            Task { await show(day: date) }
        }
    }

    private func show(day: String) async {
        store.weekMonday = Week.mondayOf(day)
        await store.refresh()
        selectedDate = day
    }

    private var todayChip: some View {
        Button {
            pickDay(Week.todayISO())
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.left")
                    .font(.system(size: 9, weight: .bold))
                Text("Today")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.white)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to today")
    }

    private var emptyDayCard: some View {
        let rest = WeekStripLogic.isRestOnly(workouts: store.workoutsByDate[selectedDate] ?? [],
                                             extras: todayExtras)
        // A rest day is a workout too: open it to change or delete it.
        let restWorkout = rest ? store.workoutsByDate[selectedDate]?.first : nil
        return Button { selected = restWorkout } label: { emptyDayLabel(rest: rest) }
            .buttonStyle(.plain)
            .allowsHitTesting(restWorkout != nil)
            .accessibilityRemoveTraits(restWorkout == nil ? .isButton : [])
    }

    private func emptyDayLabel(rest: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: rest ? TypeBadge.symbol(for: "rest") : "calendar")
                .foregroundStyle(RB.textFaint)
            Text(rest ? "Rest day" : "Nothing scheduled")
                .font(.footnote)
                .foregroundStyle(RB.textMute)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(RB.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(RB.line, lineWidth: 1))
    }

    // MARK: - Adding

    @ViewBuilder private var addRow: some View {
        if person.canAdd {
            Button { adding = true } label: { DashedAdd("Add workout") }.buttonStyle(.plain)
        } else {
            Text("You can view this athlete's plan but not change it.")
                .font(.footnote).foregroundStyle(RB.textMute)
                .frame(maxWidth: .infinity)
        }
    }

    /// Reload, and go to the workout if it isn't on the day being shown.
    private func showSaved(_ days: Set<String>) {
        Task {
            if let onSaved { await onSaved() } else { await refresh() }
            if !days.contains(selectedDate), let first = days.min() { pickDay(first) }
        }
    }

    // MARK: - Mode Toggle

    private var modeToggle: some View {
        HStack(spacing: 0) {
            modeButton("Month", .month)
            modeButton("Week", .week)
        }
        .background(RB.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func modeButton(_ label: String, _ m: Mode) -> some View {
        Button {
            // Month opens centered on the week view's selected day — the two
            // views share one selection.
            if m == .month { monthAnchor = selectedDate }
            mode = m
        } label: {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(mode == m ? .white : RB.textMute)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(mode == m ? RB.surface2 : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(3)
                .contentShape(Rectangle()) // inactive segment (clear bg) stays tappable
        }
        .buttonStyle(.plain)
    }

    // MARK: - Week Section

    private var weekSection: some View {
        VStack(spacing: 10) {
            // Nav row
            HStack {
                Button { Task { await store.goToWeek(offset: -1) } } label: {
                    Image(systemName: "chevron.left")
                        .foregroundStyle(RB.textMute)
                        .frame(width: 44, height: 44) // forgiving hit target
                        .contentShape(Rectangle())
                }
                Spacer()
                Text("\(Week.fmtShortDate(store.weekMonday)) – \(Week.fmtShortDate(Week.addDays(store.weekMonday, 6)))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button { Task { await store.goToWeek(offset: 1) } } label: {
                    Image(systemName: "chevron.right")
                        .foregroundStyle(RB.textMute)
                        .frame(width: 44, height: 44) // forgiving hit target
                        .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)

            let weekIsEmpty = store.weekDates.allSatisfy {
                (store.workoutsByDate[$0] ?? []).isEmpty && (store.standaloneByDate[$0] ?? []).isEmpty
            }

            if weekIsEmpty && store.phase == .loading {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 16)
                        .fill(RB.surface)
                        .frame(height: 64)
                        .redacted(reason: .placeholder)
                }
            } else {
                WeekGlanceStrip(
                    dates: store.weekDates,
                    selected: selectedDate,
                    today: Week.todayISO(),
                    pairsFor: { date in
                        WeekStripLogic.pairs(workouts: store.workoutsByDate[date] ?? [],
                                             extras: store.standaloneByDate[date] ?? [],
                                             unit: unit)
                    },
                    restFor: { date in
                        WeekStripLogic.isRestOnly(workouts: store.workoutsByDate[date] ?? [],
                                                  extras: store.standaloneByDate[date] ?? [])
                    },
                    onPick: { date in pickDay(date) },
                    onSwipeWeek: { offset in
                        Task { await store.goToWeek(offset: offset) }
                    }
                )
                if weekIsEmpty && store.phase == .idle {
                    Text(emptyWeekText)
                        .font(.footnote)
                        .foregroundStyle(RB.textMute)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 16)
                }
                // Same type legend the month view shows — the strip's icons
                // deserve the decoder too.
                TypeLegend()
                    .padding(.top, 4)
            }

            if case .error(let msg) = store.phase {
                Label(msg, systemImage: "wifi.exclamationmark")
                    .foregroundStyle(.red)
                    .font(.footnote)
            }
        }
    }

    // MARK: - Month Section

    private var monthSection: some View {
        VStack(spacing: 12) {
            MonthGridView(anchor: $monthAnchor, workouts: store.monthWorkouts,
                          isSelected: { $0 == selectedDate }, onPick: pickDay)
            TypeLegend()
        }
    }

    // MARK: - Shared Helpers

    private func iconTile(type: String, size: CGFloat, cornerRadius: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(RB.surface2)
                .frame(width: size, height: size)
            TypeBadge(type: type)
                .font(.body)
        }
    }

    /// Format mileage: always 1 decimal (e.g. "4.5", "28.0") to match reference.
    private func fmtMiles(_ v: Double) -> String {
        String(format: "%.1f", v)
    }
}
