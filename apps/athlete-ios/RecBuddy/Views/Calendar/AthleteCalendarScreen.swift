import SwiftUI
import Supabase

/// An athlete's calendar, opened by one of their coaches.
struct AthleteCalendarScreen: View {
    let viewerId: String
    let windowWeeks: Int?
    /// The athlete is no longer linked to this coach.
    let onGone: (CalendarPerson) -> Void
    let onAddPeople: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var person: CalendarPerson
    @State private var store: PlanStore
    @State private var teamOpen = false

    init(person: CalendarPerson, viewerId: String, windowWeeks: Int?, onAddPeople: @escaping () -> Void,
         onGone: @escaping (CalendarPerson) -> Void) {
        self.viewerId = viewerId
        self.windowWeeks = windowWeeks
        self.onGone = onGone
        self.onAddPeople = onAddPeople
        _person = State(initialValue: person)
        _store = State(initialValue: PlanStore(athleteId: person.id, isOwn: false))
    }

    var body: some View {
        PersonCalendarView(person: person, store: store, windowWeeks: windowWeeks,
                           onPhoto: { teamOpen = true }, onBack: { dismiss() },
                           refresh: { await store.checkForNews { await refresh(); return true } }, onSaved: refresh,
                           corner: AnyView(PeopleButton(isCoach: true, action: onAddPeople)),
                           trailing: { EmptyView() }, banners: { EmptyView() })
            .task { await refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .swipeToGoBack()
            .sheet(isPresented: $teamOpen) {
                NavigationStack {
                    TeamListView(athleteId: person.id, viewerId: viewerId, athleteName: person.firstName,
                                 onTeamChanged: refresh)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") { teamOpen = false }.foregroundStyle(RB.accent)
                            }
                        }
                }
                .presentationDragIndicator(.visible)
            }
    }

    private func refresh() async {
        // Without a link the server just returns nothing, which would look like
        // an empty plan. So ask about the link itself; a failed request says
        // nothing about it and changes nothing.
        async let link = CoachLink.permission(athleteId: person.id)
        await store.refresh()
        switch await link {
        case .linked(let permission):
            person = CalendarPerson(id: person.id, name: person.name, initials: person.initials,
                                    avatarUrl: person.avatarUrl, access: .coach(permission: permission))
        case .gone:
            teamOpen = false
            onGone(person)
        case .unknown: break
        }
    }
}

/// The signed-in coach's link to one athlete.
enum CoachLink {
    enum Answer: Equatable { case linked(permission: String), gone, unknown }

    static func permission(athleteId: String, client: SupabaseClient = Supa.shared) async -> Answer {
        struct Row: Decodable { let permission: String }
        guard let me = try? await client.auth.session.user.id.uuidString.lowercased(),
              let rows: [Row] = try? await client.from("coach_athlete").select("permission")
                .eq("coach_id", value: me).eq("athlete_id", value: athleteId).execute().value
        else { return .unknown }
        return rows.first.map { .linked(permission: $0.permission) } ?? .gone
    }
}
