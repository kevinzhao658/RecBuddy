import SwiftUI

/// The calendar everyone sees, for any person. It only knows how to show and
/// pick days. Whatever belongs to your own account (Apple Health, the widget,
/// coach requests) lives in OwnCalendarScreen and must stay out of this file,
/// so opening an athlete's calendar can never touch it.
struct PersonCalendarView<Trailing: View, Banners: View>: View {
    let person: CalendarPerson
    let store: PlanStore
    /// When the countdown turns green; nil means never.
    let windowWeeks: Int?
    var emptyWeekText = "No workouts this week."
    let onPhoto: (() -> Void)?
    var onBack: (() -> Void)? = nil
    let refresh: () async -> Void
    /// Runs in place of `refresh` after adding or editing a workout.
    var onSaved: (() async -> Void)? = nil
    /// A workout to open once its week has loaded. Cleared when it opens.
    var openWorkout: Binding<Workout?> = .constant(nil)
    /// Something else is on top, so animations wait.
    var covered = false
    /// In the header's top right corner.
    var corner: AnyView? = nil
    /// Between the day's workouts and the calendar.
    var belowDay: AnyView? = nil
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let banners: Banners

    @State private var selected: Workout?
    @State private var adding = false
    @State private var selectedExtra: WorkoutActual?
    // Always inside the loaded week; today when that week has it.
    @State private var selectedDate: String = Week.todayISO()
    @AppStorage("unit") private var unitRaw = "mi"
    private var unit: Unit { Unit(rawValue: unitRaw) ?? .mi }

    /// The calendar card: one week, or unfolded to `monthAnchor`'s month.
    @State private var monthOpen = false
    @State private var monthAnchor: String = Week.todayISO()
    @State private var finishError: String?
    @State private var pageHeight: CGFloat = 0
    @State private var router = AppRouter.shared
    @State private var clock = DayClock.shared
    @LessMotion private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// Finished workouts whose animation is running, whose miles are in the air, and whose miles are in the bar.
    @State private var playing: Set<String> = []
    @State private var flying: [Workout] = []
    @State private var landed: Set<String> = []
    @State private var landings = 0
    @State private var notice: String?

    /// This day's workouts that were just finished. Only your own calendar has any.
    private var justFinished: Set<String> {
        guard person.isOwn else { return [] }
        return store.finished.ids.intersection(dayWorkouts.filter { $0.status == "done" }.map(\.id))
    }
    private var incomingMiles: Double {
        let waiting = justFinished.subtracting(landed)
        return dayWorkouts.filter { waiting.contains($0.id) }.map(store.runMiles).reduce(0, +)
    }
    /// The calendar is really in view, so nothing plays behind a sheet or another tab.
    private var inView: Bool {
        !covered && selected == nil && !adding && selectedExtra == nil && scenePhase == .active
            && router.tab == .calendar && store.phase != .loading
    }

    private var dayWorkouts: [Workout] { store.workouts(on: selectedDate) }

    var body: some View {
        ScrollViewReader { page in
        ScrollView {
            // 24 points between sections, and 40 around the day's workouts so they stand apart.
            VStack(alignment: .leading, spacing: 24) {
                CalendarHeader(person: person, plan: store.plan, weekMonday: store.weekMonday,
                               date: selectedDate, windowWeeks: windowWeeks, notice: notice,
                               onPhoto: onPhoto, onBack: onBack, corner: corner) { trailing }
                banners
                WeeklyMileageBar(store: store, unit: unit, incoming: incomingMiles, glowing: !landed.isEmpty)
                // Adding belongs with the day it adds to, so it sits closer.
                VStack(spacing: 16) {
                    DayFocusView(workouts: dayWorkouts, extras: store.standaloneByDate[selectedDate] ?? [],
                                 actuals: store.actualsByWorkout, holding: justFinished, isToday: selectedDate == clock.today,
                                 isLoading: store.phase == .loading && dayWorkouts.isEmpty && !store.knows(selectedDate), emptyText: emptyDayText,
                                 unit: unit, canFinish: { store.canFinish($0, today: clock.today) }, onOpen: { selected = $0 },
                                 onOpenExtra: { selectedExtra = $0 }, onFinish: finish)
                        .id(selectedDate)   // another day starts fresh
                    addRow
                }
                .padding(.vertical, 16)
                belowDay
                FoldingCalendar(store: store, selected: selectedDate, unit: unit, open: $monthOpen, month: $monthAnchor,
                                onPick: pickDay, onToday: goToToday,
                                onStepWeek: stepWeek,
                                onReveal: { reveal(page) })
                if case .error(let msg) = store.phase {
                    Label(msg, systemImage: "wifi.exclamationmark").foregroundStyle(.red).font(.footnote)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 56) // clears the tab bar
            .frame(minHeight: pageHeight, alignment: .top)
            .overlayPreferenceValue(MilesSpots.self) { spots in milesInFlight(spots) }
            .id(Self.pageId)
        }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height - $0.safeAreaInsets.top - $0.safeAreaInsets.bottom } action: { pageHeight = $0 }
        .boltRefreshable { await refresh() }
        .safeAreaInset(edge: .top, spacing: 0) { if !person.isOwn { AthleteBar(name: person.name) } }
        .background(SceneBackground(tab: .calendar, vignette: true))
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
        // Left open overnight: a calendar showing today moves on to the new day.
        .onChange(of: clock.today) { old, new in if selectedDate == old { pickDay(new) } }
        .onChange(of: inView ? justFinished.subtracting(playing) : [], initial: true) { _, new in
            if !new.isEmpty { playing.formUnion(new); Task { await play(new) } }
        }
        .sensoryFeedback(.success, trigger: landings)
        .onChange(of: store.upToDateAt) { _, at in if let at { showUpToDate(at) } }
        // Tapping the Calendar tab again.
        .onChange(of: router.todayRequests) { goToToday() }
        .alert(finishError ?? "", isPresented: Binding(get: { finishError != nil }, set: { if !$0 { finishError = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .onChange(of: store.weekMonday) { _, _ in
            guard !store.weekDates.contains(selectedDate) else { return }
            selectedDate = WeekStripLogic.defaultSelection(weekDates: store.weekDates,
                                                           today: clock.today)
        }
    }

    // MARK: - Days

    private var emptyDayText: String {
        let weekIsEmpty = store.weekDates.allSatisfy {
            store.workouts(on: $0).isEmpty && (store.standaloneByDate[$0] ?? []).isEmpty
        }
        return weekIsEmpty ? emptyWeekText : "Enjoy the day off."
    }

    /// Shows the day and folds the calendar to its week.
    private func pickDay(_ date: String) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
            monthOpen = false
            selectedDate = date
        }
        if !store.weekDates.contains(date) { Task { await show(day: date) } }
    }

    private func stepWeek(_ by: Int) {
        store.showWeek(offset: by)
        selectedDate = WeekStripLogic.defaultSelection(weekDates: store.weekDates, today: clock.today)
        Task { await store.refresh() }
    }

    private static var pageId: String { "page" }

    /// Scrolls to the end, where the calendar is, once it has its new height.
    private func reveal(_ page: ScrollViewProxy) {
        Task { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { page.scrollTo(Self.pageId, anchor: .bottom) } }
    }

    private func goToToday() { pickDay(clock.today) }

    private func show(day: String) async {
        selectedDate = day   // first, so the new week doesn't pick its own
        store.weekMonday = Week.mondayOf(day)
        await store.refresh()
    }

    private func finish(_ workout: Workout) async {
        do { try await store.setStatus(workout, to: "done") }
        catch { finishError = "Couldn't mark this as done. Try again." }
    }

    // MARK: - Finishing

    /// The check, then the miles fly into the weekly bar, then the workout fades
    /// to the end. Without a distance, it only fades.
    private func play(_ ids: Set<String>) async {
        try? await Task.sleep(for: .milliseconds(350))
        let runs = dayWorkouts.filter { ids.contains($0.id) && store.runMiles($0) > 0 }
        if !reduceMotion, !runs.isEmpty {
            flying += runs
            try? await Task.sleep(for: .seconds(FlyingMiles.seconds - 0.1))
            landings += 1
            withAnimation(.easeOut(duration: 0.6)) { landed.formUnion(ids) }
            try? await Task.sleep(for: .milliseconds(700))
            flying.removeAll { ids.contains($0.id) }
        } else {
            try? await Task.sleep(for: .milliseconds(300))
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) {
            store.finished.remove(ids)
            landed.subtract(ids)
        }
        playing.subtract(ids)
    }

    private func milesInFlight(_ spots: [String: Anchor<CGRect>]) -> some View {
        GeometryReader { page in
            if let bar = spots[MilesSpots.bar].map({ page[$0] }) {
                let planned = store.weekPlannedRunMiles
                let filled = planned > 0 ? min(store.weekDoneRunMiles / planned, 1) : 0
                ForEach(flying) { run in
                    if let start = spots[run.id].map({ page[$0] }) {
                        FlyingMiles(text: "+\(Units.fmtDist(store.runMiles(run), unit)) \(unit.rawValue)",
                                    from: CGPoint(x: start.midX, y: start.minY + start.height * 0.3),
                                    to: CGPoint(x: min(max(bar.minX + bar.width * filled, bar.minX + 24), bar.maxX - 24), y: bar.midY))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Up to date

    private func showUpToDate(_ at: Date) {
        let text = "Up to date, \(at.formatted(date: .omitted, time: .shortened))"
        notice = text
        AccessibilityNotification.Announcement(text).post()
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if store.upToDateAt == at { notice = nil }   // a newer one stays its full time
        }
    }

    // MARK: - Adding

    @ViewBuilder private var addRow: some View {
        if person.canAdd {
            Button { adding = true } label: { Label("Add workout", systemImage: "plus")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(RB.accent)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .glassCard().contentShape(Rectangle()) }.buttonStyle(.plain)
        } else {
            Text("You can view this athlete's plan but not change it.")
                .font(.footnote).foregroundStyle(.white.opacity(0.8))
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
}
