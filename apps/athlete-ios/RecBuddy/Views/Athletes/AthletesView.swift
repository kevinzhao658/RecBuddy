import SwiftUI
import Supabase

/// A coach's calendar tab: themselves, then everyone they coach. Tapping someone
/// opens the same calendar that person sees, and it stays open until they go back.
struct AthletesView: View {
    let profile: Profile
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = AthletesStore()
    /// Loaded here too, so the widget and "Me" stay current while the list is open.
    @State private var mine: PlanStore
    @State private var path: [CalendarPerson] = []
    @State private var query = ""
    @State private var inviting = false
    @State private var settingsOpen = false
    @State private var goneNotice: String?
    @State private var router = AppRouter.shared
    @Environment(CoachSettingsStore.self) private var coachSettings
    private var windowWeeks: Int? { coachSettings.settings.raceWindowWeeks }
    private var today: String { Week.todayISO() }
    private var me: CalendarPerson { CalendarPerson(me: profile) }
    @Environment(HealthSyncService.self) private var health

    init(profile: Profile) {
        self.profile = profile
        _mine = State(initialValue: OwnCalendarScreen.ownStore(profile))
    }

    /// Whose calendar is open. A tapped celebration is about the coach's own
    /// workout, so it opens theirs whoever was open before.
    static func path(_ current: [CalendarPerson], openWorkoutId: String?, me: CalendarPerson) -> [CalendarPerson] {
        openWorkoutId == nil ? current : [me]
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header.padding(.top, 12).padding(.bottom, 14)
                    if store.athletes.count > 1 { search.padding(.bottom, 10) }
                    if query.isEmpty {
                        meRow
                        Rectangle().fill(RB.line).frame(height: 1).padding(.vertical, 8)
                    }
                    if let error = store.error {
                        Text(error).font(.footnote).foregroundStyle(.red).padding(.vertical, 8)
                    }
                    athletes
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 56)
            }
            // In its own task: SwiftUI cancels a pull to refresh when the screen
            // redraws, and loading redraws it right away.
            .refreshable { await Task { await reload() }.value }
            .scrollDismissesKeyboard(.immediately)
            .background(RB.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CalendarPerson.self) { person in
                if person.isOwn {
                    OwnCalendarScreen(profile: profile, store: mine) { path = [] }
                        .toolbar(.hidden, for: .navigationBar)
                        .swipeToGoBack()
                } else {
                    AthleteCalendarScreen(person: person, viewerId: profile.id, windowWeeks: windowWeeks) { gone in
                        path = []
                        Task {
                            // An alert that opens mid-transition stops the calendar from closing.
                            try? await Task.sleep(for: .milliseconds(600))
                            goneNotice = "You no longer coach \(gone.firstName)."
                        }
                    }
                }
            }
        }
        .task { await reload() }
        // A coach who also trains: their runs sync without opening "Me".
        .task(id: profile.athleteAccess) {
            guard profile.athleteAccess else { return }
            health.startObservingIfNeeded(athleteId: profile.id)
            await health.syncNow(athleteId: profile.id)
            await mine.refresh()
        }
        .onChange(of: router.openWorkoutId, initial: true) { _, id in
            guard id != nil else { return }
            settingsOpen = false; inviting = false   // one sheet at a time
            path = Self.path(path, openWorkoutId: id, me: me)
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await reload() } } }
        // Coming back from a chat or a calendar: unread names and races may have changed.
        .onChange(of: router.tab) { _, tab in if tab == .calendar, path.isEmpty { Task { await reload() } } }
        .onChange(of: path) {
            router.setPushed(!path.isEmpty, on: .calendar)
            if path.isEmpty { Task { await reload() } }
        }
        .alert(goneNotice ?? "", isPresented: Binding(get: { goneNotice != nil }, set: { if !$0 { goneNotice = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .sheet(isPresented: $inviting) { InviteAthleteSheet() }
        .sheet(isPresented: $settingsOpen, onDismiss: { Task { await reload() } }) {
            SettingsView(profile: profile, plan: mine.plan)
        }
    }

    private func reload() async {
        async let own: Void = mine.refresh()
        await store.load()
        await own
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 12) {
            Button { settingsOpen = true } label: {
                PersonAvatar(initials: profile.initials, url: profile.avatarUrl)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
            VStack(alignment: .leading, spacing: 2) {
                Text("Athletes").font(.title.bold()).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                if store.loaded {
                    Text("\(store.athletes.count) \(store.athletes.count == 1 ? "athlete" : "athletes")")
                        .font(.footnote).foregroundStyle(RB.textMute)
                }
            }
            Spacer(minLength: 0)
            Button { inviting = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(RB.accent)
                    .frame(width: 40, height: 40)
                    .background(RB.surface2, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Invite an athlete")
        }
    }

    private var search: some View {
        TextField("", text: $query, prompt: Text("Search").foregroundStyle(RB.textFaint))
            .foregroundStyle(.white)
            .autocorrectionDisabled()
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RB.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel("Search athletes")
    }

    private var meRow: some View {
        let myPlan = mine.plan
        let ring = RaceCountdown(raceName: myPlan?.goalRace, raceDate: myPlan?.goalDate, startDate: myPlan?.startDate,
                                 planWeek: myPlan?.planWeek, planWeeks: myPlan?.planWeeks,
                                 windowWeeks: windowWeeks, today: today)
        let line = AthleteRow.raceLine(race: myPlan?.goalRace, date: myPlan?.goalDate)
        return Button { path = [me] } label: {
            row(initials: profile.initials, url: profile.avatarUrl, name: "Me", line: line, unread: false, ring: ring)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(["Me", line, ring?.spokenText].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Opens your calendar")
    }

    @ViewBuilder private var athletes: some View {
        let shown = store.filtered(query)
        if store.loaded, store.athletes.isEmpty {
            emptyState
        } else if store.loaded, shown.isEmpty {
            Text("No athletes match \"\(query)\".")
                .font(.subheadline).foregroundStyle(RB.textMute)
                .frame(maxWidth: .infinity).padding(.top, 32)
        } else if !store.loaded, store.error == nil {
            ProgressView().tint(RB.textMute).frame(maxWidth: .infinity).padding(.top, 32)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(shown) { a in
                    Button { path = [a.person] } label: {
                        row(initials: a.initials, url: a.avatarUrl, name: a.name, line: a.raceLine, unread: a.unread,
                            ring: a.countdown(windowWeeks: windowWeeks, today: today))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(a.spokenText(today: today))
                }
            }
        }
    }

    /// Unread is bold AND white against gray: with the iPhone's Bold Text
    /// setting on, weight alone would say nothing.
    private func row(initials: String, url: String?, name: String, line: String,
                     unread: Bool, ring: RaceCountdown?) -> some View {
        HStack(spacing: 12) {
            PersonAvatar(initials: initials, url: url)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(unread ? .bold : .regular))
                Text(line).font(.footnote.weight(unread ? .semibold : .regular))
            }
            .foregroundStyle(unread ? .white : RB.textMute)
            .lineLimit(1)
            Spacer(minLength: 8)
            if let ring { RaceRing(countdown: ring) }
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("No athletes yet").font(.headline).foregroundStyle(.white)
            Text("Send an invite code to someone you coach. They appear here once they enter it in RecBuddy.")
                .font(.subheadline).foregroundStyle(RB.textMute).multilineTextAlignment(.center)
            Button("Invite an athlete") { inviting = true }
                .buttonStyle(VoltButtonStyle())
                .padding(.top, 6)
        }
        .padding(.horizontal, 12).padding(.top, 40)
    }
}
