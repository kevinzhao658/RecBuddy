import SwiftUI

/// The Chat tab: a Messages-style inbox. The athlete's team chat is pinned
/// first, then 1:1s and groups by recency. Tapping a row pushes ChatView.
struct ChatsView: View {
    let profile: Profile
    /// For the race goal in Settings.
    let ownPlan: PlanStore
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = ConversationsStore()
    @State private var path: [String] = []          // thread ids
    @State private var query = ""
    @State private var composing = false
    @State private var settingsOpen = false
    @State private var openError: String?
    private let router = AppRouter.shared

    private var filtered: [Conversation] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.conversations }
        return store.conversations.filter { c in
            c.displayTitle.lowercased().contains(q) || c.members.contains { $0.name.lowercased().contains(q) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                SceneBackground(tab: .chat)
                switch InboxDisplay.state(loaded: store.loaded, error: store.error, count: store.conversations.count) {
                case .error: withHeader(errorState)
                case .empty: withHeader(emptyState)
                case .loading, .list: list
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { threadId in
                ChatView(profile: profile, threadId: threadId,
                         conversation: store.conversations.first { $0.id == threadId })
                    .id(threadId)   // swapping the open thread must not reuse the old chat's state
                    .toolbar(.hidden, for: .navigationBar)
                    .swipeToGoBack()
            }
        }
        .task { await store.load(); await store.subscribe(me: profile.id) }
        .onChange(of: session.hasCoach) { Task { await store.load() } }
        // Unread counts and previews missed while in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.load() } }
        }
        .onChange(of: path) {
            router.setPushed(!path.isEmpty, on: .chat)
            if path.isEmpty { Task { await store.load() } }  // unread refresh on return
        }
        // Push tap → open that thread.
        .onChange(of: router.openThreadId, initial: true) { _, id in
            guard let id else { return }
            settingsOpen = false; composing = false   // the chat opens under a sheet otherwise
            path = [id]
            router.openThreadId = nil
        }
        // "Message coach about this" → open the team chat; ChatView attaches the workout.
        .onChange(of: router.pendingWorkoutQuote, initial: true) { _, q in
            guard let q else { return }
            Task { await openTeamChat(athleteId: q.athleteId) }
        }
        .alert(openError ?? "", isPresented: Binding(get: { openError != nil }, set: { if !$0 { openError = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .sheet(isPresented: $settingsOpen, onDismiss: { Task { await ownPlan.refresh() } }) {
            SettingsView(profile: profile, plan: ownPlan.plan)
        }
        .sheet(isPresented: $composing) {
            NewMessageView(store: store, me: profile.id) { threadId in
                composing = false
                path = [threadId]
            }
        }
    }

    private func openTeamChat(athleteId: String) async {
        if let team = store.conversations.first(where: { $0.isTeam && $0.teamAthleteId == athleteId }) {
            path = [team.id]
        } else if let id = try? await ChatShare.teamThreadId(athleteId: athleteId) {
            path = [id]
        } else {
            // Don't leave the workout queued for whichever chat opens next.
            router.pendingWorkoutQuote = nil
            openError = "Couldn't open the team chat. Try again."
        }
    }

    // ── List ──────────────────────────────────────────────────────────────

    private var header: some View {
        let count = store.conversations.count
        return ScreenHeader(initials: profile.initials, avatarUrl: profile.avatarUrl, photoLabel: "Settings",
                            onPhoto: { settingsOpen = true }, title: "Chats",
                            subtitle: store.loaded ? "\(count) \(count == 1 ? "chat" : "chats")" : nil) {
            HeaderButton(icon: "square.and.pencil", label: "New message") { composing = true }
        }
    }

    private func withHeader(_ message: some View) -> some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 16)
            message.frame(maxHeight: .infinity)
        }
    }

    private var list: some View {
        List {
            header
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 14, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            TextField("", text: $query, prompt: Text("Search").foregroundStyle(RB.textFaint))
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RB.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .accessibilityLabel("Search chats")
            if let error = store.error {
                Text(error).font(.footnote).foregroundStyle(.red)
                    .listRowBackground(Color.clear)
            }
            ForEach(filtered) { c in
                Button { path.append(c.id) } label: { row(c) }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear.glassCard().padding(.horizontal, 16).padding(.vertical, 4))
                    .listRowInsets(EdgeInsets(top: 8, leading: 28, bottom: 8, trailing: 28))
                    .listRowSeparator(.hidden)
                    .swipeActions(edge: .trailing) {
                        if !c.isTeam {
                            Button("Hide") { Task { try? await store.hide(threadId: c.id) } }
                                .tint(RB.surface2)
                        }
                    }
            }
        }
        .listStyle(.plain)
        .contentMargins(.top, 0, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .refreshable { await store.load() }
    }

    private func row(_ c: Conversation) -> some View {
        HStack(spacing: 12) {
            avatars(c)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(c.displayTitle)
                        .font(.subheadline.weight(c.unread > 0 ? .bold : .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if let at = c.lastAt {
                        Text(Self.timeLabel(at)).font(.caption2).foregroundStyle(.white.opacity(0.65))
                    }
                }
                Text(c.previewLine(me: profile.id))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(c.unread > 0 ? 1 : 0.7))
                    .lineLimit(1)
            }
            if c.unread > 0 {
                Circle().fill(RB.accent).frame(width: 9, height: 9)
                    .accessibilityLabel("\(c.unread) unread")
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(c.isTeam ? "Team chat" : "")
    }

    @ViewBuilder private func avatars(_ c: Conversation) -> some View {
        let people = Array(c.members.prefix(2))
        ZStack {
            if people.count >= 2 {
                avatar(people[0], size: 28).offset(x: -7, y: -7)
                avatar(people[1], size: 28).offset(x: 7, y: 7)
            } else if let p = people.first {
                avatar(p, size: 42)
            } else {
                Circle().fill(RB.surface2).frame(width: 42, height: 42)
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private func avatar(_ m: ConversationMember, size: CGFloat) -> some View {
        ZStack {
            Circle().fill(RB.surface2)
            if let url = m.avatarUrl.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: {
                    Text(m.initials).font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                Text(m.initials).font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(RB.bg, lineWidth: 2))
    }

    private var errorState: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 34)).foregroundStyle(RB.textFaint)
            Text("Couldn't load chats").font(.headline).foregroundStyle(.white)
            Button("Try Again") { Task { await store.load() } }
                .buttonStyle(.borderedProminent).tint(RB.accent).foregroundStyle(.black)
        }
        .padding(.horizontal, 40)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                .font(.system(size: 34)).foregroundStyle(RB.textFaint)
            Text("No chats yet").font(.headline).foregroundStyle(.white)
            Text("Chat opens once you're connected to a coach. Add one with an invite code in Settings → Coaches.")
                .font(.subheadline).foregroundStyle(RB.textMute).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
    }

    // ── Time label: 2:16 PM · Yesterday · Thu · Oct 12 ───────────────────

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let isoBasic = ISO8601DateFormatter()

    static func timeLabel(_ s: String, now: Date = Date()) -> String {
        guard let d = iso.date(from: s) ?? isoBasic.date(from: s) else { return "" }
        let cal = Calendar.current
        let f = DateFormatter()
        if cal.isDateInToday(d) { f.dateFormat = "h:mm a" }
        else if cal.isDateInYesterday(d) { return "Yesterday" }
        else if let days = cal.dateComponents([.day], from: d, to: now).day, days < 7 { f.dateFormat = "EEE" }
        else { f.dateFormat = "MMM d" }
        return f.string(from: d)
    }
}
