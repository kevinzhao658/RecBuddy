import SwiftUI

/// "Continue with Apple" and "Continue with Google". Apple's button follows
/// its HIG (white on a dark screen, the Apple logo, same size as the others);
/// Google's keeps the four-color G its branding rules require.
/// Shows only the providers the backend has on, with the divider that
/// separates them from the email form, and nothing at all when none are on.
struct ProviderButtons: View {
    var disabled = false
    /// The provider whose sign-in is running, shown as "Opening…".
    var pending: SignInProvider? = nil
    var dividerAbove: String? = nil
    var dividerBelow: String? = nil
    /// The agreement line, for screens where a first sign-in creates the account.
    var termsNote = false
    let onTap: (SignInProvider) -> Void

    @State private var enabled: [SignInProvider]?

    var body: some View {
        VStack(spacing: 16) {
            if let enabled, !enabled.isEmpty {
                if let dividerAbove { OrDivider(label: dividerAbove) }
                VStack(spacing: 10) {
                    if enabled.contains(.apple) {
                        button(.apple) {
                            Image(systemName: "apple.logo").font(.system(size: 17, weight: .medium))
                        }
                        .foregroundStyle(.black)
                        .background(Color.white, in: Capsule())
                    }
                    if enabled.contains(.google) {
                        button(.google) {
                            Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18)
                        }
                        .foregroundStyle(.white)
                        .background(RB.surface2, in: Capsule())
                        .overlay(Capsule().stroke(RB.line, lineWidth: 1))
                    }
                }
                .disabled(disabled || pending != nil)
                .opacity(disabled ? 0.5 : 1)
                if termsNote { ProviderTermsNote(providers: enabled) }
                if let dividerBelow { OrDivider(label: dividerBelow) }
            }
        }
        .task { enabled = await ProviderAuth.enabledProviders() }
    }

    private func button<Logo: View>(_ p: SignInProvider, @ViewBuilder logo: () -> Logo) -> some View {
        Button { onTap(p) } label: {
            HStack(spacing: 8) {
                logo()
                Text(pending == p ? "Opening \(p.label)…" : "Continue with \(p.label)")
                    .font(.body.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Continue with \(p.label)")
    }
}

private struct OrDivider: View {
    let label: String

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(RB.line).frame(height: 1)
            Text(label).font(.caption).foregroundStyle(RB.textFaint)
            Rectangle().fill(RB.line).frame(height: 1)
        }
    }
}

/// The agreement line under the buttons on the sign-in screen, where a first
/// Google or Apple sign-in creates the account.
struct ProviderTermsNote: View {
    let providers: [SignInProvider]
    @State private var showTerms = false

    var body: some View {
        VStack(spacing: 2) {
            Text("By continuing with \(providers.map(\.label).joined(separator: " or ")) you agree to the")
            HStack(spacing: 4) {
                Button("Terms") { showTerms = true }
                Text("and")
                Link("Privacy Policy", destination: URL(string: "https://recbuddy.app/privacy")!)
            }
        }
        .font(.caption)
        .foregroundStyle(RB.textFaint)
        .tint(RB.textMute)
        .multilineTextAlignment(.center)
        .sheet(isPresented: $showTerms) {
            NavigationStack {
                TermsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showTerms = false }.foregroundStyle(RB.accent)
                        }
                    }
                    .toolbarColorScheme(.dark, for: .navigationBar)
            }
        }
    }
}
