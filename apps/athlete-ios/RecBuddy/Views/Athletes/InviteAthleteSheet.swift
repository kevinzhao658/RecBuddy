import SwiftUI
import Supabase

/// Makes a one-time code that links an athlete to this coach, and lists the
/// codes still waiting to be used so none are forgotten.
struct InviteAthleteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var code: String?
    @State private var busy = false
    @State private var error: String?
    @FocusState private var nameFocused: Bool
    @State private var waiting: [WaitingInvite] = []
    @State private var waitingError: String?
    @State private var copied: String?
    @State private var deleting: WaitingInvite?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let code { ready(code) } else {
                        form
                        waitingList
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(SceneBackground())
            .navigationTitle("Add an athlete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            await loadWaiting()
            // The keyboard would cover the waiting codes, so it only opens by itself without any.
            if waiting.isEmpty, waitingError == nil { nameFocused = true }
        }
        .alert(deleting.map { "Delete the code for \($0.name)?" } ?? "",
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { invite in
            Button("Delete", role: .destructive) { Task { await delete(invite) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The code will stop working. You can create a new one anytime.")
        }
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
        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        Button(busy ? "Creating code…" : "Create invite code") { Task { await create() } }
            .buttonStyle(VoltButtonStyle())
            .disabled(busy || trimmed.isEmpty)
    }

    @ViewBuilder private func ready(_ code: String) -> some View {
        Text("Send this code to \(trimmed). They enter it when they sign up, or in Settings under Coaches. It works for 14 days.")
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
        ShareLink(item: WaitingInvite.message(code: code)) { Text("Share code") }
            .buttonStyle(VoltButtonStyle())
        Button { copy(code) } label: {
            Text(copied == code ? "Copied" : "Copy code")
                .font(.subheadline.weight(.semibold)).foregroundStyle(RB.accent)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var waitingList: some View {
        if let waitingError { Text(waitingError).font(.footnote).foregroundStyle(.red) }
        if !waiting.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Waiting to join").font(.headline).foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) { ForEach(waiting) { waitingRow($0) } }
                    .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 4)
                    .glassCard()
            }
            .padding(.top, 10)
        }
    }

    private func waitingRow(_ invite: WaitingInvite) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(invite.name).font(.body).foregroundStyle(.white).lineLimit(1)
                Text(invite.code).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    .foregroundStyle(RB.accent)
                    .accessibilityLabel("Code \(invite.code.map(String.init).joined(separator: " "))")
                if let expiry = invite.expiry() { Text(expiry).font(.footnote).foregroundStyle(RB.textMute) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button { copy(invite.code) } label: {
                Text(copied == invite.code ? "Copied" : "Copy")
                    .font(.footnote.weight(.semibold)).foregroundStyle(RB.accent)
                    .frame(minWidth: 52, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(copied == invite.code ? "Copied" : "Copy code for \(invite.name)")
            Button { deleting = invite } label: {
                Image(systemName: "trash").font(.footnote).foregroundStyle(RB.textMute)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Delete code for \(invite.name)")
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
    }

    private func copy(_ code: String) {
        UIPasteboard.general.string = code
        copied = code
        Task {
            try? await Task.sleep(for: .seconds(2))
            if copied == code { copied = nil }
        }
    }

    private func loadWaiting() async {
        do {
            waiting = try await WaitingInvitesAPI.mine()
            waitingError = nil
        } catch is CancellationError {
        } catch {
            waitingError = "Couldn't load your waiting codes."
        }
    }

    private func delete(_ invite: WaitingInvite) async {
        do {
            try await WaitingInvitesAPI.delete(invite.id)
            waiting.removeAll { $0.id == invite.id }
            waitingError = nil
        } catch {
            waitingError = "Couldn't delete that code. Try again."
        }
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
