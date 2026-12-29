import SwiftUI
import Supabase

/// An athlete's coaches. The athlete reaches it from Settings, and a coach
/// from the photo on that athlete's calendar.
struct TeamListView: View {
    let viewerId: String
    /// The athlete's first name, or nil when it's your own team.
    let athleteName: String?
    var onTeamChanged: () async -> Void = {}
    @State private var store: TeamStore

    init(athleteId: String, viewerId: String, athleteName: String?, onTeamChanged: @escaping () async -> Void = {}) {
        self.viewerId = viewerId
        self.athleteName = athleteName
        self.onTeamChanged = onTeamChanged
        _store = State(initialValue: TeamStore(athleteId: athleteId))
    }

    private var isOwn: Bool { athleteName == nil }

    var body: some View {
        ZStack {
            SceneBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if isOwn { CoachRequestsSection { await teamChanged() } }
                    coaches
                    if isOwn { AddCoachSection { await teamChanged() } }
                }
                .padding(20)
            }
        }
        .navigationTitle(athleteName.map { "\($0)'s coaches" } ?? "Coaches")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await store.load() }
    }

    private func teamChanged() async {
        await store.load()
        await onTeamChanged()
    }

    @ViewBuilder private var coaches: some View {
        if store.loaded {
            VStack(alignment: .leading, spacing: 0) {
                if store.listed.isEmpty {
                    Text(isOwn ? "You don't have a coach yet." : "There are no coaches to show.")
                        .font(.subheadline).foregroundStyle(RB.textMute)
                }
                ForEach(store.listed) { member in
                    NavigationLink {
                        CoachDetailView(coachId: member.coachId, viewerId: viewerId, athleteName: athleteName,
                                        store: store, onTeamChanged: onTeamChanged)
                    } label: { row(member) }
                    .buttonStyle(.plain)
                    if member.isHead, store.listed.count > 1 {
                        Rectangle().fill(RB.line).frame(height: 1).padding(.vertical, 8)
                    }
                }
            }
        } else if let error = store.error {
            VStack(alignment: .leading, spacing: 10) {
                Text(error).font(.footnote).foregroundStyle(.red)
                Button("Try again") { Task { await store.load() } }.foregroundStyle(RB.accent)
            }
        } else {
            ProgressView().tint(RB.textMute).frame(maxWidth: .infinity)
        }
    }

    private func row(_ member: TeamMember) -> some View {
        HStack(spacing: 12) {
            PersonAvatar(initials: member.initials, url: member.avatarUrl)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.coachId == viewerId ? "\(member.name) (you)" : member.name)
                    .font(.body).foregroundStyle(.white)
                Text(member.roleName).font(.footnote).foregroundStyle(RB.textMute)
            }
            Spacer(minLength: 8)
            Text(member.permission.capitalized).font(.subheadline).foregroundStyle(RB.textMute)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RB.textFaint).accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Coaches asking to coach you. They see nothing until you accept.
private struct CoachRequestsSection: View {
    let onAccepted: () async -> Void
    @State private var requests: [LinkRequest] = []
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        Group {
            if !requests.isEmpty || error != nil {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Requests").font(.headline).foregroundStyle(.white)
                    Text("Coaches can see your plan, runs, and chat only after you accept them.")
                        .font(.footnote).foregroundStyle(RB.textMute)
                    ForEach(requests) { request in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(LinkRequestText.title(request)).foregroundStyle(.white)
                            HStack(spacing: 10) {
                                Button("Accept") { Task { await respond(request, accept: true) } }
                                    .buttonStyle(VoltButtonStyle())
                                Button("Decline") { Task { await respond(request, accept: false) } }
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(RB.textMute)
                                    .padding(.horizontal, 12)
                            }
                            .disabled(busy)
                        }
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                }
            }
        }
        .task { await load() }
    }

    private func load() async { requests = (try? await LinkRequestsAPI.mine()) ?? requests }

    private func respond(_ request: LinkRequest, accept: Bool) async {
        busy = true; error = nil
        defer { busy = false }
        do {
            try await LinkRequestsAPI.respond(request.id, accept: accept)
            await load()
            if accept { await onAccepted() }
        } catch {
            // The server explains refusals in words meant for people.
            self.error = (error as? PostgrestError)?.message ?? "We couldn't send your answer. Please try again."
            await load()
        }
    }
}

/// Your coach's code, from the + on the Athletes screen.
struct AddCoachSheet: View {
    let onAdded: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                AddCoachSection(showsTitle: false, onAdded: onAdded)
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SceneBackground())
            .navigationTitle("Add a coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct AddCoachSection: View {
    var showsTitle = true
    let onAdded: () async -> Void
    @State private var code = ""
    @State private var busy = false
    @State private var error: String?
    @State private var added = false

    private var trimmed: String { code.trimmingCharacters(in: .whitespaces).uppercased() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsTitle { Text("Add a coach").font(.headline).foregroundStyle(.white) }
            Text("Enter the invite code your coach gave you.")
                .font(.footnote).foregroundStyle(RB.textMute)
            TextField("", text: $code, prompt: Text("Invite code").foregroundStyle(RB.textFaint))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .foregroundStyle(.white)
                .rbField()
                .accessibilityLabel("Invite code")
                .onChange(of: code) { _, new in if !new.isEmpty { error = nil; added = false } }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            if added { Text("Coach added.").font(.footnote).foregroundStyle(RB.accent) }
            Button(busy ? "Adding…" : "Add coach") { Task { await join() } }
                .buttonStyle(VoltButtonStyle())
                .disabled(busy || trimmed.isEmpty)
        }
    }

    private func join() async {
        busy = true; error = nil; added = false
        defer { busy = false }
        do {
            try await Supa.shared.rpc("redeem_invite", params: ["p_code": trimmed]).execute()
            code = ""
            added = true
            await onAdded()
        } catch {
            self.error = InviteErrors.friendly(error)
        }
    }
}
