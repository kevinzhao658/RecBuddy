import SwiftUI
import Supabase

/// A coach in search results.
struct CoachHit: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let initials: String
    let avatarUrl: String?
    let organization, bio, website: String?
    let specialties: [String]
    /// Your request, while it waits for their answer.
    let requestId: String?
    let connected: Bool
    enum CodingKeys: String, CodingKey {
        case id, name, initials, organization, bio, website, specialties, connected
        case avatarUrl = "avatar_url"
        case requestId = "request_id"
    }

    /// "Harbor Tri Club, Running, Biking"
    var line: String { [organization, Specialty.text(specialties)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ") }
}

@MainActor @Observable final class CoachSearch {
    private(set) var hits: [CoachHit] = []
    /// What the results are for, so "no match" never shows for a search still running.
    private(set) var searched = ""
    private(set) var error: String?
    private(set) var busy = false
    private let find: (String) async throws -> [CoachHit]

    init(find: @escaping (String) async throws -> [CoachHit] = {
        try await Supa.shared.rpc("find_coaches", params: ["p_query": $0]).execute().value
    }) { self.find = find }

    func search(_ query: String) async {
        guard query.count >= 2 else { hits = []; searched = ""; error = nil; return }
        do {
            let found = try await find(query)
            guard !Task.isCancelled else { return }   // a newer search is on its way
            hits = found; searched = query; error = nil
        } catch {
            if !Task.isCancelled { self.error = "We couldn't search. Check your connection and try again." }
        }
    }

    func request(_ coach: CoachHit) async {
        await change { try await Supa.shared.rpc("request_coach", params: ["p_coach_id": coach.id]).execute() }
    }
    func takeBack(_ requestId: String) async {
        await change { try await Supa.shared.rpc("cancel_link_request", params: ["p_id": requestId]).execute() }
    }

    private func change(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        var problem: String?
        do { try await work() } catch {
            // The server explains refusals in words meant for people.
            problem = (error as? PostgrestError).map { $0.message.prefix(1).uppercased() + $0.message.dropFirst() }
                ?? "We couldn't do that. Please try again."
        }
        await search(searched)   // shows where things really stand
        if let problem { error = problem }
    }
}

/// Search for a coach and ask them, or enter a code from one you know.
struct FindCoachesSheet: View {
    /// Set for someone who doesn't coach yet. Called as this closes.
    var onStartCoaching: (() -> Void)?
    let onAdded: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var store = CoachSearch()
    @State private var query = ""
    @FocusState private var focused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("", text: $query, prompt: Text("Name or organization").foregroundStyle(RB.textFaint))
                        .limit($query, to: TextLimit.personName)
                        .autocorrectionDisabled()
                        .foregroundStyle(.white)
                        .rbField()
                        .focused($focused)
                        .accessibilityLabel("Coach's name or organization")
                    if let error = store.error { Text(error).font(.footnote).foregroundStyle(.red) }
                    if !store.hits.isEmpty {
                        VStack(spacing: 0) { ForEach(store.hits) { row($0) } }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .glassCard()
                    } else if !store.searched.isEmpty, store.searched == trimmed {
                        Text("No coaches match \"\(trimmed)\". If yours isn't listed, ask them for an invite code.")
                            .font(.subheadline).foregroundStyle(RB.textMute)
                    }
                    Text("A coach sees your plan and workouts only after they accept.")
                        .font(.footnote).foregroundStyle(RB.textMute)
                    NavigationLink { AddCoachPage(onAdded: onAdded) } label: {
                        HStack {
                            Text("I have an invite code").foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RB.textFaint)
                        }
                        .padding(14).contentShape(Rectangle()).rbCard()
                    }
                    .buttonStyle(.plain)
                    if let onStartCoaching {
                        Button { onStartCoaching(); dismiss() } label: {
                            (Text("Coach others? ").foregroundStyle(RB.textMute)
                             + Text("Start coaching").foregroundStyle(.white.opacity(0.85)).underline())
                                .font(.footnote)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start coaching")
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(SceneBackground())
            .navigationTitle("Find coaches")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
            .navigationDestination(for: String.self) { FoundCoachPage(coachId: $0, store: store) }
        }
        .onAppear { if query.isEmpty { focused = true } }
        .task(id: trimmed) {
            try? await Task.sleep(for: .milliseconds(300))   // wait for a pause in typing
            if !Task.isCancelled { await store.search(trimmed) }
        }
    }

    private func row(_ coach: CoachHit) -> some View {
        HStack(spacing: 8) {
            NavigationLink(value: coach.id) {
                HStack(spacing: 12) {
                    PersonAvatar(initials: coach.initials, url: coach.avatarUrl)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(coach.name).font(.body).foregroundStyle(.white)
                        if !coach.line.isEmpty { Text(coach.line).font(.footnote).foregroundStyle(RB.textMute) }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows more about this coach")
            RequestCoachButton(coach: coach, store: store)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 9)
    }
}

/// Request, then Requested (tap to take it back), then Your coach.
private struct RequestCoachButton: View {
    let coach: CoachHit
    let store: CoachSearch

    var body: some View {
        if coach.connected {
            Text("Your coach").foregroundStyle(RB.textMute)
        } else if let id = coach.requestId {
            Menu {
                Button("Take back request", role: .destructive) { Task { await store.takeBack(id) } }
            } label: { Text("Requested").foregroundStyle(RB.textMute) }
                .accessibilityLabel("Requested \(coach.name)")
        } else {
            Button("Request") { Task { await store.request(coach) } }
                .foregroundStyle(RB.accent)
                .disabled(store.busy)
                .accessibilityLabel("Request \(coach.name)")
        }
    }
}

/// A coach's bio and website, before asking them.
private struct FoundCoachPage: View {
    let coachId: String
    let store: CoachSearch
    @State private var reporting: ReportSheet.Target?

    var body: some View {
        ScrollView {
            if let coach = store.hits.first(where: { $0.id == coachId }) {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 14) {
                        PersonAvatar(initials: coach.initials, url: coach.avatarUrl, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(coach.name).font(.title3.weight(.bold)).foregroundStyle(.white)
                            if let organization = coach.organization { Text(organization).font(.subheadline).foregroundStyle(.white.opacity(0.85)) }
                            Text(Specialty.text(coach.specialties)).font(.subheadline).foregroundStyle(RB.textMute)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if let bio = coach.bio { Text(bio).foregroundStyle(.white) }
                    if let website = coach.website, let url = URL(string: website) {
                        Link(url.host() ?? website, destination: url).foregroundStyle(RB.accent)
                    }
                    if let error = store.error { Text(error).font(.footnote).foregroundStyle(.red) }
                    RequestCoachButton(coach: coach, store: store).font(.body.weight(.semibold))
                    Button("Report or block") { reporting = .init(userId: coach.id, userName: coach.name) }
                        .font(.footnote).foregroundStyle(RB.textMute)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
        }
        .background(SceneBackground())
        .navigationTitle("Coach")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(item: $reporting) { ReportSheet(target: $0) { await store.search(store.searched) } }
    }
}
