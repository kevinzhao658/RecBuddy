import SwiftUI
import Supabase

/// Permanent account deletion. The person re-verifies first: their password,
/// or, for an account without one (or with Apple linked), a fresh Apple or
/// Google sign-in. The delete-account Edge Function checks that again
/// server-side, revokes Apple tokens when it gets an Apple code, then cascades
/// deletion of the auth user, profile, plans, logs, and chat history.
struct DeleteAccountView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var showConfirmAlert = false
    @State private var identities: [UserIdentity]?

    private var verification: SignInMethods.Verification? {
        identities.map(SignInMethods.deletionVerification)
    }

    var body: some View {
        ZStack {
            RB.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                    // ── Warning card ───────────────────────────────────────
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.red)
                            Text("This action is permanent")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            bulletPoint("Your profile and all training data will be permanently deleted.")
                            bulletPoint("You will be unlinked from all coaches.")
                            bulletPoint("All training logs and chat history will be removed.")
                            bulletPoint("This cannot be undone.")
                        }
                    }
                    .padding(16)
                    .background(Color.red.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.red.opacity(0.25), lineWidth: 1)
                    )

                    // ── Re-verification ────────────────────────────────────
                    switch verification {
                    case .password:
                        VStack(alignment: .leading, spacing: 8) {
                            RBLabel("CURRENT PASSWORD")
                            SecureField("Enter your password to confirm", text: $password)
                                .textContentType(.password)
                                .foregroundStyle(.white)
                                .rbField()
                                .accessibilityLabel("Current password")
                        }
                    case .provider(let p):
                        Text("To confirm it's you, you'll sign in with \(p.label) once more before the account is deleted.")
                            .font(.footnote)
                            .foregroundStyle(RB.textMute)
                    case nil:
                        ProgressView().tint(RB.textMute).frame(maxWidth: .infinity)
                    }

                    if let error {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    // ── Confirm button ─────────────────────────────────────
                    Button {
                        showConfirmAlert = true
                    } label: {
                        Text(busy ? "Deleting…" : "Delete my account")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.red.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || verification == nil || (verification == .password && password.isEmpty))
                    .accessibilityLabel("Delete account")
                    .alert("Delete your account?", isPresented: $showConfirmAlert) {
                        Button("Cancel", role: .cancel) {}
                        Button("Delete permanently", role: .destructive) {
                            Task { await deleteAccount() }
                        }
                    } message: {
                        Text("This is permanent and cannot be undone.")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("Delete account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await loadIdentities() }
    }

    // MARK: – Helpers

    private func bulletPoint(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .font(.footnote)
                .foregroundStyle(Color.red.opacity(0.7))
            Text(text)
                .font(.footnote)
                .foregroundStyle(RB.textMute)
        }
    }

    private func loadIdentities() async {
        do { identities = try await ProviderAuth.identities() }
        catch {
            // Offline or similar: fall back to the password, as before.
            identities = []
        }
    }

    // MARK: – Action

    private func deleteAccount() async {
        busy = true; error = nil
        defer { busy = false }
        var body: [String: String] = [:]
        switch verification {
        case .password:
            body["password"] = password
        case .provider(let p):
            let me = Supa.shared.auth.currentUser?.id
            let hint = identities?.first { $0.provider == p.rawValue }?.identityData?["email"]?.stringValue
            do {
                if let code = try await ProviderAuth.reverify(p, hint: hint) {
                    body["apple_authorization_code"] = code
                }
            } catch {
                if !ProviderAuth.isCancel(error) {
                    self.error = "Couldn't confirm with \(p.label). Nothing was deleted."
                }
                return
            }
            // A different Google account signs in as a different person; never
            // delete that one by mistake.
            guard Supa.shared.auth.currentUser?.id == me else {
                self.error = "That \(p.label) account belongs to a different RecBuddy account. Nothing was deleted."
                return
            }
        case nil:
            return
        }
        do {
            try await Supa.shared.functions.invoke(
                "delete-account",
                options: FunctionInvokeOptions(body: body)
            )
            await session.signOut()
        } catch let FunctionsError.httpError(_, data) {
            let serverMsg = (try? JSONDecoder().decode([String: AnyJSON].self, from: data))?["error"]?.stringValue
            error = serverMsg ?? "Incorrect password — please try again."
        } catch {
            self.error = "Could not delete account — check your connection and try again."
        }
    }
}
