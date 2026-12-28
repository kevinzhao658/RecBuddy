import SwiftUI

struct BlockedPeoplePage: View {
    @Environment(SessionStore.self) private var session
    @State private var blocked: [BlockedUser] = []
    @State private var loaded = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        SettingsPageScaffold(title: "Blocked people", spacing: 16) {
            Text("People you block can't message you, see your chat, or rejoin your team.")
                .font(.footnote).foregroundStyle(RB.textMute)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            if !loaded, error == nil { ProgressView().tint(RB.textMute).frame(maxWidth: .infinity) }
            if loaded, blocked.isEmpty {
                Text("You haven't blocked anyone.").foregroundStyle(.white)
            }
            ForEach(blocked) { user in
                HStack(spacing: 12) {
                    PersonAvatar(initials: user.initials, url: user.avatarUrl)
                    Text(user.name).foregroundStyle(.white)
                    Spacer()
                    Button("Unblock") { Task { await unblock(user) } }
                        .foregroundStyle(RB.accent)
                        .disabled(busy)
                        .accessibilityLabel("Unblock \(user.name)")
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do { blocked = try await Moderation.blockedUsers(); loaded = true } catch {
            if !Task.isCancelled { self.error = "We couldn't load this list. Please try again." }
        }
    }

    /// Unblocking restores the connection: a former coach is back on the team.
    private func unblock(_ user: BlockedUser) async {
        busy = true; error = nil
        defer { busy = false }
        do {
            try await Moderation.unblock(userId: user.userId)
            await load()
            await session.refreshProfile()
        } catch {
            self.error = "We couldn't unblock \(user.name). Please try again."
        }
    }
}
