import SwiftUI
import Supabase

/// Makes a one-time code that links an athlete to this coach.
struct InviteAthleteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var code: String?
    @State private var busy = false
    @State private var error: String?
    @FocusState private var nameFocused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                if let code { ready(code) } else { form }
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SceneBackground())
            .navigationTitle("Invite an athlete")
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

    @ViewBuilder private var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            RBLabel("Athlete's name")
            TextField("", text: $name)
                .limit($name, to: TextLimit.personName)
                .textContentType(.name).textInputAutocapitalization(.words)
                .foregroundStyle(.white).rbField()
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { Task { await create() } }
                .accessibilityLabel("Athlete's name")
        }
        .onAppear { nameFocused = true }
        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        Button(busy ? "Creating code…" : "Create invite code") { Task { await create() } }
            .buttonStyle(VoltButtonStyle())
            .disabled(busy || trimmed.isEmpty)
            .opacity(trimmed.isEmpty ? 0.5 : 1)
    }

    @ViewBuilder private func ready(_ code: String) -> some View {
        Text("Send this code to \(trimmed). They enter it when they sign up, or in Settings under Coaches.")
            .font(.subheadline).foregroundStyle(RB.textMute)
        Text(code)
            .font(.system(size: 32, weight: .bold, design: .monospaced))
            .foregroundStyle(RB.accent)
            .minimumScaleFactor(0.6).lineLimit(1)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity).padding(.vertical, 22)
            .rbCard()
            .accessibilityLabel("Invite code")
            .accessibilityValue(code.map(String.init).joined(separator: " "))
        ShareLink(item: "Join me on RecBuddy. Your invite code is \(code).") { Text("Share code") }
            .buttonStyle(VoltButtonStyle())
    }

    private func create() async {
        guard !busy, !trimmed.isEmpty else { return }
        busy = true; error = nil; defer { busy = false }
        do {
            code = try await Supa.shared.rpc("create_invite", params: ["p_athlete_name": trimmed]).execute().value
        } catch {
            self.error = "Couldn't create a code. Try again."
        }
    }
}
