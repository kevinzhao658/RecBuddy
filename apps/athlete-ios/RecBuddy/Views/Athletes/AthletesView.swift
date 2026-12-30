import SwiftUI
import Supabase

/// A coach's calendar tab: themselves, then everyone they coach. Tapping someone
/// opens the same calendar that person sees, and it stays open until they go back.
struct AthletesView: View {
    let profile: Profile
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = AthletesStore()
    /// Your own plan. Loaded here too, so the widget and your row stay current while the list is open.
    let mine: PlanStore
    @State private var path: [CalendarPerson] = []
    @State private var query = ""
    private enum Adding: String, Identifiable { case athlete, coach; var id: String { rawValue } }
    @State private var adding: Adding?
    @State private var requests: [LinkRequest] = []
    @State private var answering = false
    @State private var requestError: String?
    @Environment(SessionStore.self) private var session
    @State private var settingsOpen = false
    @State private var goneNotice: String?
    @State private var router = AppRouter.shared
    @Environment(CoachSettingsStore.self) private var coachSettings
    private var windowWeeks: Int? { coachSettings.settings.raceWindowWeeks }
    private var today: String { DayClock.shared.today }
    private var me: CalendarPerson { CalendarPerson(me: profile) }
    @Environment(HealthSyncService.self) private var health

    /// Whose calendar is open. A tapped celebration is about the coach's own
    /// workout, so it opens theirs whoever was open before.
    static func path(_ current: [CalendarPerson], openWorkoutId: String?, me: CalendarPerson) -> [CalendarPerson] {
        openWorkoutId == nil ? current : [me]
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header.padding(.bottom, 14)
                    if store.athletes.count > 1 { search.padding(.bottom, 10) }
                    if let error = store.error {
                        Text(error).font(.footnote).foregroundStyle(.red).padding(.vertical, 8)
                    }
                    if !requests.isEmpty, query.isEmpty {
                        heading("Requests").padding(.top, 6)
                        VStack(spacing: 10) { ForEach(requests) { requestCard($0) } }.padding(.bottom, 22)
                    }
                    if let requestError { Text(requestError).font(.footnote).foregroundStyle(.red).padding(.bottom, 14) }
                    // You and your athletes are separate cards, so they never read as one list.
                    if query.isEmpty {
                        heading("Your training").padding(.top, 6)
                        meRow.padding(.horizontal, 12).padding(.vertical, 6).glassCard()
                    }
                    // Nobody to list yet: no section. The + in the header adds the first one,
                    // and someone who registered as a coach gets a card that says so.
                    if store.athletes.isEmpty {
                        if store.loaded, profile.registeredAsCoach { emptyState.padding(.top, 28) }
                    } else {
                        if query.isEmpty { heading("Your athletes").padding(.top, 28) }
                        VStack(alignment: .leading, spacing: 0) { athletes }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .glassCard()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 56)
            }
            .boltRefreshable { await reload() }
            .scrollDismissesKeyboard(.immediately)
            .background(SceneBackground(tab: .calendar))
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
        // A coach who also trains: their runs sync without opening their calendar.
        .task(id: profile.athleteAccess) {
            guard profile.athleteAccess else { return }
            health.startObservingIfNeeded(athleteId: profile.id)
            await health.syncNow(athleteId: profile.id)
            await mine.refresh()
        }
        .onChange(of: router.openWorkoutId, initial: true) { _, id in
            guard id != nil else { return }
            settingsOpen = false; adding = nil   // one sheet at a time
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
        .sheet(item: $adding) { kind in
            switch kind {
            case .athlete: InviteAthleteSheet()
            case .coach:
                FindCoachesSheet {
                    await session.refreshProfile()
                    await reload()
                }
            }
        }
        .sheet(isPresented: $settingsOpen, onDismiss: { Task { await reload() } }) {
            SettingsView(profile: profile, plan: mine.plan)
        }
    }

    private func reload() async {
        async let own: Void = mine.refresh()
        async let asking = try? LinkRequestsAPI.forCoach()
        await store.load()
        if store.athletes.count <= 1 { query = "" }   // the search field is hidden too
        requests = await asking ?? requests
        await own
    }

    // MARK: - Pieces

    private var header: some View {
        ScreenHeader(initials: profile.initials, avatarUrl: profile.avatarUrl, photoLabel: "Settings",
                     onPhoto: { settingsOpen = true }, title: "Athletes",
                     subtitle: store.athletes.isEmpty ? nil : "\(store.athletes.count) \(store.athletes.count == 1 ? "athlete" : "athletes")") {
            PeopleMenu(label: "Add an athlete or find coaches") {
                Button("Add an athlete") { adding = .athlete }
                Button("Find coaches") { adding = .coach }
            }
        }
    }

    private var search: some View {
        TextField("", text: $query, prompt: Text("Search").foregroundStyle(RB.textFaint))
            .foregroundStyle(.white)
            .autocorrectionDisabled()
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glass(in: RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel("Search athletes")
    }

    private var meRow: some View {
        let myPlan = mine.plan
        let countdown = RaceCountdown(raceName: myPlan?.goalRace, raceDate: myPlan?.goalDate, windowWeeks: windowWeeks, today: today)
        let line = AthleteRow.raceLine(race: myPlan?.goalRace, date: myPlan?.goalDate)
        return Button { path = [me] } label: {
            row(initials: profile.initials, url: profile.avatarUrl, name: profile.name, line: line, unread: false, countdown: countdown)
        }
        .buttonStyle(.plain)
        .accessibilityLabel([profile.name, line, countdown?.spokenText].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Opens your calendar")
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.headline).foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 10)
    }

    @ViewBuilder private var athletes: some View {
        let shown = store.filtered(query)
        if shown.isEmpty {
            Text("No athletes match \"\(query)\".")
                .font(.subheadline).foregroundStyle(RB.textMute)
                .frame(maxWidth: .infinity).padding(.top, 32)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(shown) { a in
                    Button { path = [a.person] } label: {
                        row(initials: a.initials, url: a.avatarUrl, name: a.name, line: a.raceLine, unread: a.unread,
                            countdown: a.countdown(windowWeeks: windowWeeks, today: today))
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
                     unread: Bool, countdown: RaceCountdown?) -> some View {
        HStack(spacing: 12) {
            PersonAvatar(initials: initials, url: url)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(unread ? .bold : .regular))
                Text(line).font(.footnote.weight(unread ? .semibold : .regular))
            }
            .foregroundStyle(.white.opacity(unread ? 1 : 0.85))
            .lineLimit(1)
            Spacer(minLength: 8)
            if let countdown { RaceCountdownLabel(countdown: countdown) }
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    /// An athlete asking for this coach, or a coach inviting them onto a team.
    private func requestCard(_ request: LinkRequest) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PersonAvatar(initials: request.requesterInitials ?? "", url: request.requesterAvatarUrl)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    Text(request.requesterName).font(.body).foregroundStyle(.white)
                    Text(LinkRequestText.coachLine(request)).font(.footnote).foregroundStyle(RB.textMute)
                }
                .accessibilityElement(children: .combine)
                RequestAnswer { accept in Task { await answer(request, accept: accept) } }
                    .disabled(answering)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 4)
        .glassCard()
    }

    private func answer(_ request: LinkRequest, accept: Bool) async {
        answering = true; requestError = nil
        defer { answering = false }
        do { try await LinkRequestsAPI.respond(request.id, accept: accept) } catch {
            // The server explains refusals in words meant for people.
            requestError = (error as? PostgrestError)?.message ?? "We couldn't send your answer. Please try again."
        }
        await reload()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("No athletes yet").font(.headline).foregroundStyle(.white)
            Text("Send an invite code to someone you coach. They appear here once they enter it in RecBuddy.")
                .font(.subheadline).foregroundStyle(RB.textMute).multilineTextAlignment(.center)
            Button("Add an athlete") { adding = .athlete }
                .buttonStyle(VoltButtonStyle())
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .glassCard()
    }
}
