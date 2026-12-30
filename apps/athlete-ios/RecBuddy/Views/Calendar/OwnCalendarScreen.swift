import SwiftUI

/// Your own calendar: the shared one plus everything tied to your account.
/// Apple Health sync, the widget, confirming activities, and coach requests
/// live only here.
struct OwnCalendarScreen: View {
    let profile: Profile
    /// Set for a coach, who opens this from the athlete list.
    let onBack: (() -> Void)?
    @Environment(SessionStore.self) private var session
    @Environment(HealthSyncService.self) private var health
    @Environment(CoachSettingsStore.self) private var coachSettings
    let store: PlanStore
    @State private var accountOpen = false
    @State private var confirmOpen = false
    @State private var openWorkout: Workout?
    @State private var workoutGone = false
    @State private var router = AppRouter.shared
    @State private var linkRequests: [LinkRequest] = []
    // Drives the sync badge's arrow rotation while a pass runs.
    @State private var syncSpin = false
    @State private var refreshing = false
    @State private var addingCoach = false
    @State private var startingToCoach = false
    @State private var invitingAthlete = false
    /// They chose Start coaching in Find coaches, which closes first.
    @State private var coachNext = false
    /// They just started coaching, so adding an athlete comes next.
    @State private var inviteNext = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("unit") private var unitRaw = "mi"
    private var unit: Unit { Unit(rawValue: unitRaw) ?? .mi }

    init(profile: Profile, store: PlanStore, onBack: (() -> Void)? = nil) {
        self.profile = profile
        self.store = store
        self.onBack = onBack
    }

    var body: some View {
        PersonCalendarView(
            person: CalendarPerson(me: profile), store: store,
            windowWeeks: profile.coachAccess ? coachSettings.settings.raceWindowWeeks : 2,
            emptyWeekText: session.hasCoach == true ? "Your coach hasn't built your plan yet." : "No workouts this week.",
            onPhoto: { accountOpen = true }, onBack: onBack, refresh: checkForNews,
            onSaved: {
                // A coach's first workout of their own makes them an athlete too.
                if !profile.athleteAccess { await session.refreshProfile() }
                await syncAndRefresh()
            },
            openWorkout: $openWorkout, covered: accountOpen || confirmOpen || addingCoach || startingToCoach || invitingAthlete,
            corner: onBack == nil ? AnyView(peopleButton) : nil,
            // Until a coach is linked. Coaches don't need the nudge.
            belowDay: session.hasCoach == false && !profile.coachAccess ? AnyView(findCoachesButton) : nil
        ) {
            if health.state.connected { healthSyncBadge }
        } banners: {
            linkRequestBanner
            confirmBanner
        }
        .task(id: profile.athleteAccess) {
            // Someone who only coaches hasn't been asked for Health access.
            if profile.athleteAccess { health.startObservingIfNeeded(athleteId: profile.id) }
            await syncAndRefresh()
        }
        .task { await loadLinkRequests() }
        .onChange(of: store.finished.ids) { _, ids in loadIfSynced(ids) }
        .onChange(of: router.openWorkoutId, initial: true) { _, id in
            guard let id else { return }
            router.openWorkoutId = nil
            accountOpen = false; confirmOpen = false; addingCoach = false; startingToCoach = false; invitingAthlete = false   // one sheet at a time
            Task {
                do {
                    openWorkout = try await store.ownWorkout(id: id)
                    workoutGone = openWorkout == nil
                } catch {}   // offline: the calendar already says so
            }
        }
        .alert("That workout was removed from your plan.", isPresented: $workoutGone) {
            Button("OK", role: .cancel) {}
        }
        .sheet(isPresented: $accountOpen, onDismiss: {
            Task { await loadLinkRequests() }
            Task { await store.refresh() }   // the race may have changed in there
        }) {
            SettingsView(profile: profile, plan: store.plan)
        }
        .sheet(isPresented: $startingToCoach, onDismiss: {
            if inviteNext { inviteNext = false; invitingAthlete = true }
        }) {
            StartCoachingSheet { await session.refreshProfile(); inviteNext = true }
        }
        .sheet(isPresented: $invitingAthlete) { InviteAthleteSheet() }
        // A new coach moves to the athlete list once someone joins or asks.
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await lookForAthletes() } } }
        .sheet(isPresented: $addingCoach, onDismiss: {
            if coachNext { coachNext = false; startingToCoach = true }
        }) {
            FindCoachesSheet(onStartCoaching: profile.coachAccess ? nil : { coachNext = true }) {
                await session.refreshProfile()
                await store.refresh()   // the invite can fill in the race
            }
        }
        .sheet(isPresented: $confirmOpen) {
            ConfirmActivitySheet(store: store, unit: unit)
        }
    }

    /// A refresh the person asked for, which says so when nothing was new.
    private func checkForNews() async {
        await store.checkForNews {
            let last = health.state.lastSync
            await syncAndRefresh()
            guard profile.athleteAccess, health.state.connected, health.state.autoSyncEnabled else { return true }
            // Not if Health couldn't be read, or a run is waiting to be confirmed.
            return health.state.lastSync != last && health.state.pending.isEmpty
        }
    }

    private func syncAndRefresh() async {
        refreshing = true
        defer { refreshing = false }
        if profile.athleteAccess { await health.syncNow(athleteId: profile.id) }
        await store.refresh()
        await lookForAthletes()
        // Only today's runs still play; older ones from a first sync just show as done.
        let today = Week.todayISO()
        if store.phase == .idle, store.weekDates.contains(today) {
            store.finished.keep(only: Set((store.workoutsByDate[today] ?? []).map(\.id)))
        }
    }

    /// Health can finish a workout on its own while the calendar is open.
    private func loadIfSynced(_ finished: Set<String>) {
        let known = Set(store.workoutsByDate.values.joined().filter { $0.status == "done" }.map(\.id))
        if !refreshing, !finished.isSubset(of: known) { Task { await store.refresh() } }
    }

    private func loadLinkRequests() async {
        linkRequests = (try? await LinkRequestsAPI.mine()) ?? []
    }

    private func lookForAthletes() async {
        if onBack == nil, profile.coachAccess { await session.checkForAthletes(profile) }
    }

    /// An athlete goes straight to Find coaches. Only a coach has two things to choose from.
    @ViewBuilder private var peopleButton: some View {
        if profile.coachAccess {
            PeopleMenu(label: "Add an athlete or find coaches") {
                Button("Add an athlete") { invitingAthlete = true }
                Button("Find coaches") { addingCoach = true }
            }
        } else {
            Button { addingCoach = true } label: { PeopleIcon() }
                .buttonStyle(.plain)
                .accessibilityLabel("Find coaches")
        }
    }

    private var findCoachesButton: some View {
        Button("Find coaches") { addingCoach = true }.buttonStyle(VoltButtonStyle())
    }

    // MARK: - Banners

    @ViewBuilder private var linkRequestBanner: some View {
        if let line = LinkRequestText.banner(linkRequests) {
            Button { accountOpen = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.badge.plus").foregroundStyle(RB.accent)
                    Text(line).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Spacer()
                    Text("Review").font(.footnote.weight(.semibold)).foregroundStyle(RB.accent)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .rbCard(highlighted: true)
            .accessibilityHint("Opens Settings to accept or decline")
        }
    }

    @ViewBuilder private var confirmBanner: some View {
        if !health.state.pending.isEmpty {
            Button { confirmOpen = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "heart.text.square.fill").foregroundStyle(RB.accent)
                    Text("\(health.state.pending.count) \(health.state.pending.count == 1 ? "activity" : "activities") to confirm")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(RB.textFaint)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .rbCard(highlighted: true)
        }
    }

    // MARK: - Health sync

    /// Apple Health sync badge left of the race countdown. Synced = arrows with a
    /// checkmark in the open center. Tapping it (or pull-to-refresh — both run
    /// the same pass) hides the check and spins the arrows until the sync
    /// completes, which reveals the checkmark again. Hidden until Health is
    /// connected so non-Health users never see it.
    private var healthSyncBadge: some View {
        Button {
            Task {
                await checkForNews()
            }
        } label: {
            ZStack {
                Color.clear
                    .frame(width: 40, height: 40)
                    .glass(in: Circle())
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(health.isSyncing || health.state.lastSync != nil ? RB.accent : RB.textMute)
                    .rotationEffect(.degrees(syncSpin ? 360 : 0))
                // The check lives in the arrows' open center once synced;
                // it disappears while a pass runs and pops back on completion.
                if !health.isSyncing, health.state.lastSync != nil {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(RB.accent)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(health.isSyncing)
        .accessibilityLabel(syncBadgeLabel)
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: health.isSyncing)
        .onChange(of: health.isSyncing) { _, syncing in
            if syncing {
                withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { syncSpin = true }
            } else {
                withAnimation(.easeOut(duration: 0.2)) { syncSpin = false }
            }
        }
    }

    /// "Apple Health synced 5 min. ago" — the badge's VoiceOver + long-press label.
    private var syncBadgeLabel: String {
        guard let last = health.state.lastSync else { return "Sync Apple Health" }
        let rel = RelativeDateTimeFormatter()
        rel.unitsStyle = .abbreviated
        return "Apple Health synced \(rel.localizedString(for: last, relativeTo: Date()))"
    }
}
