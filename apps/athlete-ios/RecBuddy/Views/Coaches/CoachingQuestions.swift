import SwiftUI
import Supabase

/// What a coach answers at sign-up, when an athlete starts coaching, and in Coach settings.
struct CoachingQuestions: View {
    @Binding var profile: CoachProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                RBLabel("What do you coach? Pick all that apply.")
                LazyVGrid(columns: ChoiceChip.columns, spacing: 10) {
                    ForEach(Specialty.allCases, id: \.self) { s in
                        ChoiceChip(label: s.label, icon: s.icon, isSelected: profile.specialties.contains(s)) {
                            profile.specialties.formSymmetricDifference([s])
                        }
                    }
                }
            }
            field("Organization (optional)", prompt: "Team, club, or gym", text: $profile.organization, max: TextLimit.organization)
                .textContentType(.organizationName)
            field("Website (optional)", prompt: "yourclub.com", text: $profile.website, max: TextLimit.website)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    RBLabel("Bio (optional)")
                    Spacer()
                    Text("\(profile.bio.unicodeScalars.count)/\(TextLimit.bio)")
                        .font(.caption).monospacedDigit().foregroundStyle(RB.textFaint)
                        .accessibilityLabel("\(profile.bio.unicodeScalars.count) of \(TextLimit.bio) characters")
                }
                TextField("", text: $profile.bio, axis: .vertical)
                    .limit($profile.bio, to: TextLimit.bio)
                    .lineLimit(3...8)
                    .foregroundStyle(.white)
                    .rbField()
                    .accessibilityLabel("Bio")
            }
            Toggle(isOn: $profile.listed) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Let athletes find me").foregroundStyle(.white)
                    Text("Your name, photo, and answers here show in Find coaches.")
                        .font(.caption).foregroundStyle(RB.textMute)
                }
            }
            .tint(RB.accent)
            .padding(14)
            .rbCard()
        }
    }

    private func field(_ label: String, prompt: String, text: Binding<String>, max: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RBLabel(label)
            TextField("", text: text, prompt: Text(prompt).foregroundStyle(RB.textFaint))
                .limit(text, to: max)
                .foregroundStyle(.white)
                .rbField()
                .accessibilityLabel(label)
        }
    }
}

/// Adds coaching to an athlete's account, before their first athlete.
struct StartCoachingSheet: View {
    let onDone: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var profile = CoachProfile()
    @State private var token = ""
    @State private var attempt = 0
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Tell athletes what you coach. Your own training stays the same.")
                        .font(.subheadline).foregroundStyle(RB.textMute)
                    CoachingQuestions(profile: $profile)
                    HumanCheck { token = $0 }.id(attempt).frame(height: 70)
                    if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                    Button(busy ? "Setting up…" : "Start coaching ›") { Task { await start() } }
                        .buttonStyle(VoltButtonStyle())
                        .disabled(busy || token.isEmpty || profile.specialties.isEmpty)
                        .accessibilityLabel("Start coaching")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(SceneBackground())
            .navigationTitle("Start coaching")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func start() async {
        error = profile.problem
        guard error == nil else { return }
        busy = true
        defer { busy = false }
        do {
            try await CoachSignup.addCoaching(profile, token: token)
            await onDone()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            token = ""; attempt += 1   // the check only works once
        }
    }
}

/// The same answers, later, in Coach settings.
struct CoachProfilePage: View {
    let profile: Profile
    @Environment(SessionStore.self) private var session
    @State private var draft: CoachProfile
    @State private var busy = false
    @State private var error: String?

    init(profile: Profile) {
        self.profile = profile
        _draft = State(initialValue: CoachProfile(profile))
    }

    var body: some View {
        SettingsPageScaffold(title: "Coach profile", spacing: 20) {
            CoachingQuestions(profile: $draft)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            Button(busy ? "Saving…" : draft == CoachProfile(profile) ? "Saved" : "Save") { Task { await save() } }
                .buttonStyle(VoltButtonStyle())
                .disabled(busy || draft == CoachProfile(profile))
        }
    }

    private struct Patch: Encodable {
        let s: CoachProfile.Saved
        enum CodingKeys: String, CodingKey { case specialties, organization, website, bio, listed_to_athletes }
        // Nulls are sent, so clearing a field clears it.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(s.specialties, forKey: .specialties)
            try c.encode(s.organization, forKey: .organization)
            try c.encode(s.website, forKey: .website)
            try c.encode(s.bio, forKey: .bio)
            try c.encode(s.listed, forKey: .listed_to_athletes)
        }
    }

    private func save() async {
        error = draft.problem
        guard error == nil else { return }
        busy = true
        defer { busy = false }
        do {
            try await Supa.shared.from("profiles").update(Patch(s: draft.saved)).eq("id", value: profile.id).execute()
            await session.refreshProfile()
            if let live = session.profile { draft = CoachProfile(live) }
        } catch {
            // The language filter says what's wrong in words meant for people.
            let said = (error as? PostgrestError)?.message
            self.error = said?.contains("isn't allowed") == true ? said : "We couldn't save that. Please try again."
        }
    }
}
