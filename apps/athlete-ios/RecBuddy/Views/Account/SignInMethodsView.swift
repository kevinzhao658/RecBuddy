import SwiftUI
import Supabase

/// Every way into this account: email and password, Apple, Google. Any of
/// them opens the same profile. Connecting here covers what automatic linking
/// by email misses, like Apple's Hide My Email addresses.
struct SignInMethodsView: View {
    let profile: Profile

    @State private var identities: [UserIdentity]?
    @State private var enabled: [SignInProvider] = []
    @State private var pending: String?
    @State private var message: (ok: Bool, text: String)?

    var body: some View {
        ZStack {
            RB.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let identities {
                        passwordRow(SignInMethods.hasPassword(identities))
                        // A provider the backend has off can't be connected; a linked
                        // one stays listed so it can still be disconnected.
                        let linked = SignInMethods.linked(identities)
                        ForEach(SignInProvider.allCases.filter { linked.contains($0) || enabled.contains($0) }) { p in
                            providerRow(p, linked: linked.contains(p),
                                        canDisconnect: SignInMethods.canDisconnect(identities))
                        }
                    } else {
                        ProgressView().tint(RB.textMute).frame(maxWidth: .infinity).padding(.top, 24)
                    }

                    Text("You can use any of these to sign in to this account.")
                        .font(.footnote)
                        .foregroundStyle(RB.textFaint)

                    if let message {
                        Text(message.text)
                            .font(.footnote)
                            .foregroundStyle(message.ok ? RB.accent : .red)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("Sign-in methods")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    // MARK: – Rows

    private func passwordRow(_ hasPassword: Bool) -> some View {
        row(icon: Image(systemName: "envelope.fill"), title: "Email and password", caption: profile.email) {
            if hasPassword {
                Text("On").font(.footnote).foregroundStyle(RB.textMute)
            } else {
                actionButton(pending == "email" ? "Sending…" : "Set a password") {
                    Task { await setPassword() }
                }
            }
        }
    }

    private func providerRow(_ p: SignInProvider, linked: Bool, canDisconnect: Bool) -> some View {
        let icon = p == .apple ? Image(systemName: "apple.logo") : Image("GoogleG")
        return row(icon: icon, title: p.label, caption: linked ? "Connected" : nil) {
            if linked {
                if canDisconnect {
                    actionButton("Disconnect", tint: RB.textMute) { Task { await disconnect(p) } }
                        .accessibilityLabel("Disconnect \(p.label)")
                }
            } else {
                actionButton(pending == p.rawValue ? "Opening…" : "Connect") { Task { await connect(p) } }
                    .accessibilityLabel("Connect \(p.label)")
            }
        }
    }

    private func row<Trailing: View>(icon: Image, title: String, caption: String?,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(RB.surface2).frame(width: 36, height: 36)
                icon.resizable().scaledToFit().frame(width: 16, height: 16).foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(RB.textMute)
                }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .rbCard()
    }

    private func actionButton(_ title: String, tint: Color = RB.accent, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tint)
            .disabled(pending != nil)
    }

    // MARK: – Actions

    private func load() async {
        enabled = await ProviderAuth.enabledProviders()
        do { identities = try await ProviderAuth.identities() }
        catch { message = (false, "We couldn't load your sign-in methods. Please check your connection.") }
    }

    private func connect(_ p: SignInProvider) async {
        pending = p.rawValue; message = nil
        defer { pending = nil }
        do {
            try await ProviderAuth.link(p)
            await load()
            message = (true, "\(p.label) connected. You can sign in with it now.")
        } catch {
            guard !ProviderAuth.isCancel(error) else { return }
            let text = "\(error)".lowercased()
            message = (false, text.contains("already") && text.contains("linked")
                ? "That \(p.label) account already belongs to another RecBuddy account."
                : "We couldn't connect \(p.label). Please try again.")
        }
    }

    private func disconnect(_ p: SignInProvider) async {
        pending = p.rawValue; message = nil
        defer { pending = nil }
        do {
            try await ProviderAuth.disconnect(p)
            await load()
            message = (true, "\(p.label) disconnected.")
        } catch {
            message = (false, "We couldn't disconnect \(p.label). Please try again.")
        }
    }

    /// An account made with Apple or Google sets a password through the same
    /// email link as a reset, which also proves they own the address.
    private func setPassword() async {
        pending = "email"; message = nil
        defer { pending = nil }
        let redirect = (Bundle.main.object(forInfoDictionaryKey: "ResetPasswordRedirect") as? String)
            .flatMap(URL.init(string:)) ?? URL(string: "https://recbuddy.app/reset-password")
        do {
            try await Supa.shared.auth.resetPasswordForEmail(profile.email, redirectTo: redirect)
            message = (true, "We emailed \(profile.email) a link to set your password.")
        } catch {
            message = (false, "We couldn't send the email. Please try again in a minute.")
        }
    }
}
