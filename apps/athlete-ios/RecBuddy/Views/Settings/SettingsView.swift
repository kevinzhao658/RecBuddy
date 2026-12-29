import SwiftUI

enum SettingsPage: String, Hashable, Identifiable {
    case profile, raceGoal, coaches, background, accessibility, preferences, notifications, appsAndDevices, privacy, account, coachSettings, helpAndLegal
    var id: String { rawValue }

    struct Group: Equatable { var title: String?; let pages: [SettingsPage] }

    static func groups(isCoach: Bool) -> [Group] {
        [Group(pages: [.profile, .raceGoal, .coaches]),
         Group(title: "Personalization", pages: [.background, .accessibility, .preferences, .notifications]),
         Group(pages: [.appsAndDevices, .privacy, .account] + (isCoach ? [.coachSettings] : []) + [.helpAndLegal])]
    }

    var title: String {
        switch self {
        case .profile: return "Profile"
        case .raceGoal: return "Race goal"
        case .coaches: return "Coaches"
        case .preferences: return "Units and storage"
        case .background: return "Background"
        case .accessibility: return "Accessibility"
        case .notifications: return "Notifications"
        case .appsAndDevices: return "Apps and devices"
        case .privacy: return "Privacy"
        case .account: return "Account"
        case .coachSettings: return "Coach settings"
        case .helpAndLegal: return "Help and legal"
        }
    }
}

/// One settings list for everyone. Only coaches see Coach settings.
struct SettingsView: View {
    /// The profile from when the sheet opened. `me` is the live one.
    let profile: Profile
    let plan: Plan?
    @Environment(SessionStore.self) private var session
    @Environment(HealthSyncService.self) private var health
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pushEnabled") private var pushEnabled = false
    @AppStorage(AppScene.storageKey) private var scene = AppScene.aurora
    @AppStorage("unit") private var unit = "mi"
    @State private var coachCount: Int?

    private var me: Profile { session.profile ?? profile }

    var body: some View {
        NavigationStack {
            SettingsPageScaffold(title: "Settings") {
                HStack(spacing: 14) {
                    PersonAvatar(initials: me.initials, url: me.avatarUrl, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(me.name).font(.title3.weight(.bold)).foregroundStyle(.white)
                        Text(me.email).font(.subheadline).foregroundStyle(RB.textMute).lineLimit(1).truncationMode(.middle)
                    }
                }
                .accessibilityElement(children: .combine)
                .padding(.bottom, 16)

                ForEach(Array(SettingsPage.groups(isCoach: me.coachAccess).enumerated()), id: \.offset) { i, group in
                    if let title = group.title {
                        Text(title).font(.footnote).foregroundStyle(RB.textMute)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 20)
                    } else if i > 0 {
                        Color.clear.frame(height: 20)
                    }
                    ForEach(group.pages) { page in
                        NavigationLink(value: page) { SettingsRow(title: page.title, value: value(page)) }
                    }
                }
                Button { Task { await session.signOut(); dismiss() } } label: {
                    Text("Sign out").foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                }
            }
            .navigationDestination(for: SettingsPage.self) { destination($0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
            .onAppear { Task { await countCoaches() } }
        }
        .presentationDragIndicator(.visible)
    }

    private func value(_ page: SettingsPage) -> String? {
        switch page {
        case .raceGoal:
            let parts = [plan?.goalRace, plan?.goalDate.map(Week.fmtShortDate)].compactMap { $0 }.filter { !$0.isEmpty }
            return parts.isEmpty ? "Not set" : parts.joined(separator: ", ")
        case .coaches: return coachCount.map { $0 == 0 ? "None" : "\($0)" }
        case .background: return scene.available(hasPhoto: OwnBackground.shared.image != nil).title
        case .preferences: return unit == "km" ? "Kilometers" : "Miles"
        case .notifications: return pushEnabled ? "On" : "Off"
        case .appsAndDevices: return health.state.connected ? "Apple Health" : nil
        default: return nil
        }
    }

    @ViewBuilder private func destination(_ page: SettingsPage) -> some View {
        switch page {
        case .profile: NameProfileView(profile: me)
        case .raceGoal: GoalSettingsView(profile: me, plan: plan)
        case .coaches:
            TeamListView(athleteId: me.id, viewerId: me.id, athleteName: nil) { await session.refreshProfile() }
        case .preferences: PreferencesPage()
        case .background: BackgroundPage()
        case .accessibility: AccessibilityPage()
        case .notifications: SettingsPageScaffold(title: page.title) { NotificationsSection() }
        case .appsAndDevices:
            SettingsPageScaffold(title: page.title) {
                if me.athleteAccess {
                    ConnectedServicesSection(athleteId: me.id)
                } else {
                    Text("Add a workout to your own calendar first. Then you can connect Apple Health here.")
                        .font(.subheadline).foregroundStyle(RB.textMute)
                }
            }
        case .privacy: PrivacyPage(profile: me)
        case .account: AccountPage(profile: me)
        case .coachSettings: CoachSettingsPage(profile: me)
        case .helpAndLegal: HelpPage()
        }
    }

    private func countCoaches() async {
        guard let team = try? await TeamAPI.team(athleteId: me.id) else { return }
        coachCount = TeamStore.listed(team, athleteId: me.id).count
    }
}
