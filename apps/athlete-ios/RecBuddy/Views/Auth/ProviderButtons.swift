import SwiftUI

/// "Continue with Apple" and "Continue with Google". Apple's button follows
/// its HIG (white on a dark screen, the Apple logo, same size as the others);
/// Google's keeps the four-color G its branding rules require.
struct ProviderButtons: View {
    var disabled = false
    /// The provider whose sign-in is running, shown as "Opening…".
    var pending: SignInProvider? = nil
    let onTap: (SignInProvider) -> Void

    var body: some View {
        VStack(spacing: 10) {
            button(.apple) {
                Image(systemName: "apple.logo").font(.system(size: 17, weight: .medium))
            }
            .foregroundStyle(.black)
            .background(Color.white, in: Capsule())

            button(.google) {
                Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18)
            }
            .foregroundStyle(.white)
            .background(RB.surface2, in: Capsule())
            .overlay(Capsule().stroke(RB.line, lineWidth: 1))
        }
        .disabled(disabled || pending != nil)
        .opacity(disabled ? 0.5 : 1)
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

/// The agreement line under the buttons on the sign-in screen, where a first
/// Google or Apple sign-in creates the account.
struct ProviderTermsNote: View {
    @State private var showTerms = false

    var body: some View {
        VStack(spacing: 2) {
            Text("By continuing with Apple or Google you agree to the")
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
