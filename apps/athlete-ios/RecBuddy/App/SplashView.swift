import SwiftUI

/// The "First light" opening, shown while the session restores. It starts from
/// the exact frame of the launch screen (the wordmark centered on black, see
/// LaunchWordmark). The chosen background then brightens from the horizon up,
/// and glows gently until the app is ready.
struct SplashView: View {
    /// Wordmark size; LaunchWordmark is rendered from this same size.
    static let wordmarkSize: CGFloat = 46
    /// Length of the opening. The app is built only after this, since building
    /// it stalls animation frames.
    static let introSeconds = 1.5

    /// The splash stays while the session is loading, and also until the
    /// opening has played once, so a fast sign-in never cuts it off.
    static func isShowing(loading: Bool, introDone: Bool) -> Bool { loading || !introDone }

    var onIntroDone: () -> Void = {}

    @LessMotion private var reduceMotion
    /// The light has come up.
    @State private var lit = false
    @State private var tagline = false
    /// Waiting for a slow sign-in: the light eases down and up again.
    @State private var resting = false

    var body: some View {
        ZStack {
            RB.bg
            SceneBackground(tab: .calendar).opacity(lit ? 1 : 0)
            sky
            Wordmark(size: Self.wordmarkSize)
                .shadow(color: RB.accent.opacity(lit ? 0.35 : 0), radius: 14)
                .overlay(alignment: .bottom) {
                    Text("Unleash yourself")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize()
                        .opacity(tagline || reduceMotion ? 1 : 0)
                        .alignmentGuide(.bottom) { d in d[.top] - 10 }
                }
        }
        .ignoresSafeArea() // centered on the whole screen, like the launch image
        .task {
            if reduceMotion {
                onIntroDone()
                return
            }
            withAnimation(.timingCurve(0.3, 0.1, 0.25, 1, duration: Self.introSeconds - 0.1)) { lit = true }
            withAnimation(.easeOut(duration: 0.5).delay(0.7)) { tagline = true }
            try? await Task.sleep(for: .seconds(Self.introSeconds))
            onIntroDone()
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { resting = true }
        }
    }

    /// The bright half of the scene, rising from behind the horizon.
    private var sky: some View {
        SceneBackground(tab: .calendar, opening: true)
            .scaleEffect(lit ? 1 : 1.12, anchor: UnitPoint(x: 0.5, y: 0.65))
            .mask {
                GeometryReader { space in
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.25),
                                           .init(color: .black, location: 0.75), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: space.size.height * 1.6)
                        // From just behind the horizon to the whole sky.
                        .offset(y: space.size.height * (lit ? -0.55 : 0.45))
                }
            }
            .opacity(lit ? (resting ? 0.6 : 0.95) : 0)
    }
}

#Preview { SplashView() }
