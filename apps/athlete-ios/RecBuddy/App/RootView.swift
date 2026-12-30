import SwiftUI
import UserNotifications

struct RootView: View {
    @Environment(SessionStore.self) private var session
    @State private var introDone = false

    private var showsSplash: Bool {
        SplashView.isShowing(loading: session.state == .loading, introDone: introDone)
    }

    var body: some View {
        ZStack {
            // Building the tabs is heavy main-thread work; doing it under the
            // splash stalls the opening, so it waits until that has played.
            if introDone { content } else { RB.bg.ignoresSafeArea() }
            if showsSplash {
                SplashView { introDone = true }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.35), value: showsSplash)
    }

    @ViewBuilder private var content: some View {
        switch session.state {
        case .loading:
            RB.bg.ignoresSafeArea() // under the splash
        case .networkError:
            VStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark").font(.largeTitle).foregroundStyle(.secondary)
                Text("Can't reach the server").font(.headline)
                Button("Retry") { Task { await session.refreshProfile() } }
                Button("Sign out") { Task { await session.signOut() } }
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(32)
        case .signedOut:
            AuthFlowView()
        case .registering(let profile):
            SignUpView(finishing: profile)
        case .signedIn(let profile):
            MainTabs(profile: profile)
        }
    }
}

struct MainTabs: View {
    let profile: Profile
    @Environment(SessionStore.self) private var session
    @Environment(HealthSyncService.self) private var health
    @LessMotion private var reduceMotion
    @State private var router = AppRouter.shared
    @State private var coachSettings: CoachSettingsStore
    /// Your own plan, shared by both tabs. It also keeps the widget up to date.
    @State private var ownPlan: PlanStore
    @AppStorage("unit") private var unitRaw = "mi"
    @AppStorage("pushEnabled") private var pushEnabled = false
    @AppStorage("askedStartupPermissions") private var askedStartupPermissions = false

    init(profile: Profile) {
        self.profile = profile
        _coachSettings = State(initialValue: CoachSettingsStore(coachId: profile.id))
        _ownPlan = State(initialValue: PlanStore(athleteId: profile.id) { days in
            let unit = Unit(rawValue: UserDefaults.standard.string(forKey: "unit") ?? "") ?? .mi
            WidgetPlan(days: days.map { TodaySnapshot(day: $0.day, workouts: $0.workouts, unit: unit) }).write()
        })
    }

    private let tabs = AppTab.allCases

    /// The landing tab is chosen once, before the pages build, so the app never
    /// opens on one tab and jumps to another.
    @State private var landed = false

    var body: some View {
        Group {
            if landed { pager } else { Color.clear }
        }
        .celebrationRain(athleteId: profile.id)
        .onChange(of: unitRaw) { ownPlan.shareDays() } // the widget shows distances too
        .environment(coachSettings)
        .task(id: profile.coachAccess) { if profile.coachAccess { await coachSettings.load() } }
        .onAppear {
            guard !landed else { return }
            router.tab = AppTab.landing(target: router.target)
            landed = true
        }
        .background(
            ZStack { // metal treatment: near-black base + ambient lime radial
                RB.bg
                RB.bgGlow
            }
            .ignoresSafeArea()
        )
    }

    private var pager: some View {
        TabPager(tabs: tabs, tab: $router.tab, canSwipe: !router.inConversation) { tab in
            switch tab {
            case .calendar:
                if profile.coachAccess, session.opensOnAthletes {
                    AthletesView(profile: profile, mine: ownPlan)
                } else {
                    OwnCalendarScreen(profile: profile, store: ownPlan)
                }
            case .chat: ChatsView(profile: profile, ownPlan: ownPlan)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !router.inConversation { RBTabBar(tabs: tabs, tab: router.tab, onPick: pick) }
        }
        .onAppear { Task { await PushRegistrar.reregisterIfEnabled() } }
        .task { await askPermissionsOnce() }
        .onChange(of: router.openChat, initial: true) { _, open in
            if open {
                go(.chat)
                router.openChat = false
            }
        }
        // The calendar picks the workout up from there.
        .onChange(of: router.openWorkoutId, initial: true) { _, id in if id != nil { go(.calendar) } }
        .alert("Couldn't use your invite code", isPresented: Binding(
            get: { session.redeemNotice != nil }, set: { if !$0 { session.clearRedeemNotice() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.redeemNotice ?? "")
        }
        .alert("Coaching isn't set up yet", isPresented: Binding(
            get: { session.coachingNotice != nil }, set: { if !$0 { session.clearCoachingNotice() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(session.coachingNotice ?? "") You can try again: tap the add-person icon on your calendar, then Start coaching.")
        }
    }

    private func pick(_ tab: AppTab) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { router.pick(tab) }
    }

    private func go(_ tab: AppTab) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { router.tab = tab }
    }
}

extension MainTabs {
    /// The first time the tabs open on this device, ask for notifications and
    /// then Apple Health, so pushes and run sync work without a trip to
    /// Settings. Notifications are asked only if iOS never has: someone who
    /// allowed them but switched RecBuddy's toggle off keeps it off.
    func askPermissionsOnce() async {
        guard !askedStartupPermissions else { return }
        askedStartupPermissions = true
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if status == .notDetermined { pushEnabled = await PushRegistrar.enable() }
        if profile.athleteAccess, !health.state.connected { await health.connect(athleteId: profile.id) }
    }
}

/// Floating capsule dock — modern/minimal: inactive tabs are bare icons, the
/// active tab is a sliding lime pill (spring matchedGeometryEffect) with label.
struct RBTabBar: View {
    let tabs: [AppTab]
    let tab: AppTab
    let onPick: (AppTab) -> Void
    @LessMotion private var reduceMotion
    @Namespace private var pill
    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs, id: \.self) { tabButton($0) }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: tab) // follows a swipe too
        .padding(5)
        .glass(in: Capsule())
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity) // centered, floating — content shows around it
    }
    private func tabButton(_ t: AppTab) -> some View {
        Button {
            onPick(t)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: t.icon).font(.system(size: 15, weight: .semibold))
                if tab == t {
                    Text(t.label).font(.footnote.weight(.semibold))
                        .transition(.opacity)
                }
            }
            .foregroundStyle(tab == t ? RB.onAccent : RB.textMute)
            .padding(.horizontal, tab == t ? 18 : 15)
            .padding(.vertical, 10)
            .background {
                if tab == t {
                    Capsule().fill(RB.accent)
                        .matchedGeometryEffect(id: "activePill", in: pill)
                        .shadow(color: RB.accent.opacity(0.35), radius: 10, y: 2)
                }
            }
            .contentShape(Capsule()) // inactive tab (no bg) stays tappable
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.label)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }
}
