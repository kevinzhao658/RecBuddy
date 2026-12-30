import SwiftUI

struct WorkoutDetailSheet: View {
    let workout: Workout
    let store: PlanStore
    let unit: Unit
    /// Pre-fetched actual for workouts outside the store's loaded week —
    /// the chat trace passes it so the logged-run section still renders.
    var fetchedActual: WorkoutActual? = nil
    /// Runs after an edit, with the days it touched. Nil hides Edit (from chat).
    var onEdited: ((Set<String>) -> Void)? = nil
    /// The athlete, when a coach opened this from their calendar.
    var athleteName: String? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(SessionStore.self) private var session
    @Environment(CoachSettingsStore.self) private var coachSettings
    @Environment(CelebrationRain.self) private var rain
    @State private var celebrations: CelebrationsStore?
    @State private var logOpen = false
    @State private var editOpen = false
    @State private var busy = false
    @State private var error: String?

    private var live: Workout {
        store.workoutsByDate[workout.date]?.first { $0.id == workout.id } ?? workout
    }
    private var actual: WorkoutActual? { store.actualsByWorkout[workout.id] ?? fetchedActual }

    /// False when a coach opened an athlete's workout from chat: view only.
    private var isMine: Bool { store.canLog(workout) }
    private var athleteFirstName: String? { athleteName?.split(separator: " ").first.map(String.init) }
    /// Hidden while the workout isn't done; they come back when it is.
    private var shownCelebrations: CelebrationsStore? { live.status == "done" ? celebrations : nil }

    var body: some View {
        // NOTE: previously a ZStack with an ignoresSafeArea gradient overlay +
        // .presentationBackground — that combination drove an AttributeGraph
        // update cycle on iOS 17 (body re-evaluated forever; UI froze).
        // ScrollView + safeAreaInset is the idiomatic, cycle-free structure.
        ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Type chip + close button
                    HStack {
                        typeChip
                        Spacer()
                        if isMine, session.hasCoach == true { messageCoachButton }
                        if live.isEditable, onEdited != nil { editButton }
                        closeButton
                    }

                    // Date + title
                    VStack(alignment: .leading, spacing: 6) {
                        Text([athleteName, Week.fmtDayDate(live.date)].compactMap { $0 }.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(RB.textMute)
                        Text(live.title)
                            .font(.largeTitle.bold())
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)   // the whole title, on as many lines as it needs
                        if let line = live.attribution(isOwn: store.isOwn) {
                            Text(line).font(.subheadline).foregroundStyle(RB.textMute)
                        }
                    }

                    if let items = shownCelebrations?.items, !items.isEmpty {
                        CelebrationBadges(items: items)
                    }

                    // Stat tiles
                    statTilesRow

                    // Workout structure
                    if !live.sets.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            RBLabel("Workout structure")
                            structureCard
                        }
                    }

                    // Coach's note (lighter option: text only with "Coach" caption)
                    if let note = live.note, !note.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            RBLabel(live.createdByCoach == false ? "Note" : "Coach's note")
                            noteCard(note)
                        }
                    }

                    // Logged run card
                    if live.status == "done", let a = actual {
                        VStack(alignment: .leading, spacing: 8) {
                            RBLabel(isMine ? "Your logged run" : "Logged run")
                            loggedRunCard(a)
                        }
                    }

                    if let error {
                        Text(error).foregroundStyle(.red).font(.footnote)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 20)
        }
        .background(SceneBackground())
        .safeAreaInset(edge: .bottom) {
            if isMine, live.type != "rest" {
                VStack(spacing: 10) {
                    if live.status == "done" {
                        // Edit in place — no unmark-and-relog needed to fix a note.
                        if actual != nil {
                            Button("Edit activity") { logOpen = true }
                                .buttonStyle(VoltButtonStyle())
                                .disabled(busy)
                        }
                        Button("Mark as not done") { Task { await setStatus("planned") } }
                            .buttonStyle(VoltButtonStyle(prominent: false))
                            .disabled(busy)
                    } else if live.date <= Week.todayISO() {
                        // Completion goes THROUGH the log sheet — one clear entry
                        // point. Only today's and past workouts can be completed.
                        Button("✓ Mark as complete") { logOpen = true }
                            .buttonStyle(VoltButtonStyle())
                            .disabled(busy)
                    } else {
                        Text("Scheduled for \(Week.fmtDayDate(live.date)) — you can log it then.")
                            .font(.footnote)
                            .foregroundStyle(RB.textFaint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .fadeBar()
            } else if !isMine {
                coachBar
            }
        }
        .task(id: live.status) {
            guard live.status == "done", let me = session.profile?.id else { return }
            let store = celebrations ?? CelebrationsStore(workoutId: live.id, me: me)
            celebrations = store
            await store.load()
        }
        .onChange(of: rain.arrivals) { Task { await celebrations?.load() } }
        .presentationDetents([.large])
        .sheet(isPresented: $editOpen) {
            WorkoutFormView(form: WorkoutForm(isOwn: store.isOwn, editing: live)) { days in
                onEdited?(days)
                dismiss() // it may have moved or be gone
            }
        }
        .sheet(isPresented: $logOpen) {
            // Done + actual present -> edit that log; otherwise a fresh completion.
            LogRunSheet(workout: live, store: store, unit: unit,
                        existing: live.status == "done" ? actual : nil,
                        earlier: actual)
        }
    }

    // MARK: - Coach's actions

    @ViewBuilder private var coachBar: some View {
        let celebrate = shownCelebrations.flatMap { $0.loaded ? $0 : nil }
        if athleteFirstName != nil || celebrate != nil {
            VStack(spacing: 14) {
                if let athleteFirstName {
                    Button("Message \(athleteFirstName)") { messageAboutThis() }
                        .buttonStyle(VoltButtonStyle(prominent: false))
                }
                if let celebrate {
                    CelebrateBar(store: celebrate, saved: coachSettings.settings.celebrationEmojis, athlete: athleteFirstName)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .fadeBar()
        }
    }

    // MARK: - Message about this

    /// Opens the athlete's team chat with this workout attached to the composer.
    private func messageAboutThis() {
        AppRouter.shared.pendingWorkoutQuote = WorkoutQuote(
            workoutId: live.id, date: live.date, type: live.type, title: live.title, athleteId: workout.athleteId)
        AppRouter.shared.openChat = true
        dismiss()
    }

    private var messageCoachButton: some View {
        Button(action: messageAboutThis) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .glass(in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Message coach about this workout")
    }

    private var editButton: some View {
        Button { editOpen = true } label: {
            Label("Edit", systemImage: "pencil")
                .font(.footnote.weight(.semibold)).foregroundStyle(RB.accent)
                .padding(.horizontal, 14).frame(height: 36)
                .glass(in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Type Chip

    private var typeChip: some View {
        HStack(spacing: 8) {
            Image(systemName: TypeBadge.symbol(for: live.type))
                .font(.caption.weight(.semibold))
                .foregroundStyle(TypeBadge.tint(for: live.type))
            Text(TypeBadge.name(for: live.type))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glass(in: Capsule())
    }

    // MARK: - Close Button

    private var closeButton: some View {
        Button { dismiss() } label: {
            ZStack {
                Color.clear
                    .frame(width: 32, height: 32)
                    .glass(in: Circle())
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(RB.textMute)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }

    // MARK: - Stat Tiles

    private var statTilesRow: some View {
        HStack(alignment: .top, spacing: 10) {
            if let dist = live.dist {
                statTile(
                    label: "Distance",
                    main: Units.fmtDist(dist, unit),
                    sub: unit.rawValue
                )
            }
            if let pace = live.pace, !pace.isEmpty {
                let formatted = Units.fmtPace(pace, unit)
                let (paceMain, paceSub) = splitPace(formatted)
                statTile(label: "Target pace", main: paceMain, sub: paceSub)
            }
            let est = EstMinutes.compute(
                type: live.type, estMinutes: live.estMinutes,
                dist: live.dist, pace: live.pace, dur: live.dur)
            if est > 0 {
                statTile(label: "Est. time", main: DialMath.timeText(est), sub: "")
            }
        }
    }

    private func statTile(label: String, main: String, sub: String) -> some View {
        VStack(spacing: 6) {
            RBLabel(label)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(main)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                if !sub.isEmpty {
                    Text(sub)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)   // one line at any length, so the tiles match
        .frame(maxWidth: .infinity)
        .padding(12)
        .rbCard()
    }

    /// Split "7:30/mi" into ("7:30", "/mi").
    private func splitPace(_ formatted: String) -> (String, String) {
        if let slashIdx = formatted.firstIndex(of: "/") {
            return (String(formatted[..<slashIdx]),
                    "/" + String(formatted[formatted.index(after: slashIdx)...]))
        }
        return (formatted, "")
    }

    // MARK: - Workout Structure Card

    private var structureCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(live.sets.enumerated()), id: \.offset) { idx, pair in
                if idx > 0 {
                    Divider()
                        .overlay(RB.line)
                }
                HStack(spacing: 12) {
                    // Number chip
                    ZStack {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(RB.fill)
                            .frame(width: 28, height: 28)
                        Text("\(idx + 1)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(pair.first ?? "")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        if pair.count > 1, !pair[1].isEmpty {
                            Text(pair[1])
                                .font(.caption)
                                .foregroundStyle(RB.textMute)
                        }
                    }
                }
                .padding(12)
            }
        }
        .rbCard()
    }

    // MARK: - Coach's Note Card

    private func noteCard(_ note: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if live.createdByCoach != false {
                Text("Coach")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RB.textMute)
            }
            Text(note)
                .font(.body)
                .foregroundStyle(.white)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rbCard()
    }

    // MARK: - Logged Run Card

    private func loggedRunCard(_ a: WorkoutActual) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                loggedStat(label: "Distance", value: "\(Units.fmtDist(a.dist, unit)) \(unit.rawValue)")
                // Rides and swims have none.
                if let pace = a.pace, !pace.isEmpty { loggedStat(label: "Pace", value: Units.fmtPace(pace, unit)) }
                loggedStat(label: "Time", value: a.time)
                if let hr = a.hr {
                    loggedStat(label: "Avg HR", value: "\(hr)")
                }
            }
            if let note = a.note, !note.isEmpty {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(RB.textMute)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rbCard()
    }

    private func loggedStat(label: String, value: String) -> some View {
        VStack(spacing: 4) {
            RBLabel(label)
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func setStatus(_ status: String) async {
        busy = true; error = nil
        do {
            try await store.setStatus(live, to: status)
            await store.refresh() // unlocking it can make it editable again
        }
        catch { self.error = "Couldn't update — try again." }
        busy = false
    }
}
