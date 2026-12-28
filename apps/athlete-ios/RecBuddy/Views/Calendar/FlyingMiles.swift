import SwiftUI

/// Where the miles leave from (each workout's Distance, by workout id) and
/// where they land (the weekly bar).
struct MilesSpots: PreferenceKey {
    static let bar = "weekly-bar"
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func milesSpot(_ id: String) -> some View {
        anchorPreference(key: MilesSpots.self, value: .bounds) { [id: $0] }
    }
}

/// A finished run's distance: it lifts off the workout and flies into the weekly bar.
struct FlyingMiles: View {
    static let seconds = 0.95
    let text: String
    let from: CGPoint
    let to: CGPoint
    @State private var started = false

    private struct Pose { var along: CGFloat = 0, lift: CGFloat = 0, scale: CGFloat = 1, opacity: Double = 0 }

    var body: some View {
        Text(text)
            .font(.callout.weight(.heavy))
            .foregroundStyle(RB.accent)
            .shadow(color: RB.accent.opacity(0.7), radius: 9)
            .fixedSize()
            .keyframeAnimator(initialValue: Pose(), trigger: started) { content, p in
                content.scaleEffect(p.scale).opacity(p.opacity)
                    .position(x: from.x + (to.x - from.x) * p.along,
                              y: from.y + (to.y - from.y) * p.along + p.lift)
            } keyframes: { _ in
                KeyframeTrack(\.along) {
                    LinearKeyframe(0, duration: 0.25)
                    CubicKeyframe(1, duration: 0.6)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(-8, duration: 0.25)
                    CubicKeyframe(0, duration: 0.6)
                }
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1.3, duration: 0.25)
                    CubicKeyframe(0.75, duration: 0.6)
                    CubicKeyframe(0.3, duration: 0.1)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.15)
                    LinearKeyframe(1, duration: 0.7)
                    LinearKeyframe(0, duration: 0.1)
                }
            }
            .onAppear { started = true }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
