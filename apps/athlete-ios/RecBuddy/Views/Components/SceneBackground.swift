import SwiftUI

/// The picture behind the tabs. To offer another scene, add its images and a case.
enum AppScene {
    case northernLights
    /// The same view at different moments. Fading between them makes the sky move.
    var frames: [String] { ["Aurora1", "Aurora2", "Aurora3"] }

    /// How strongly the frames above the first show, `t` seconds in. They drift
    /// at different speeds, so the sky never visibly repeats.
    static func strength(frame: Int, at t: TimeInterval) -> Double {
        guard frame > 0 else { return 1 }
        return 0.5 - 0.5 * cos(t * 2 * .pi / (frame == 1 ? 22 : 31))
    }
}

struct SceneBackground: View {
    let tab: AppTab
    var scene: AppScene = .northernLights
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var router = AppRouter.shared

    private var paused: Bool { reduceMotion || lowPower || phase != .active || router.tab != tab }

    var body: some View {
        GeometryReader { space in
            TimelineView(.animation(minimumInterval: 1 / 12, paused: paused)) { time in
                ZStack {
                    ForEach(Array(scene.frames.enumerated()), id: \.offset) { i, name in
                        Image(decorative: name).resizable().scaledToFill()
                            .frame(width: space.size.width, height: space.size.height, alignment: .top)
                            .opacity(AppScene.strength(frame: i, at: time.date.timeIntervalSinceReferenceDate))
                    }
                }
            }
            .opacity(0.9)
            // Keeps text readable: a little at the very top, solid by the calendar.
            .overlay(LinearGradient(stops: [
                .init(color: RB.bg.opacity(0.35), location: 0), .init(color: RB.bg.opacity(0), location: 0.18),
                .init(color: RB.bg.opacity(0), location: 0.26), .init(color: RB.bg.opacity(0.6), location: 0.5),
                .init(color: RB.bg.opacity(0.92), location: 0.72), .init(color: RB.bg, location: 1),
            ], startPoint: .top, endPoint: .bottom))
        }
        .background(RB.bg)
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

extension View {
    /// Clear Liquid Glass over the scene. Before iOS 26, frosted glass with a bright top edge.
    @ViewBuilder func glassCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        if #available(iOS 26, *) {
            glassEffect(.clear, in: shape)
        } else {
            background(RB.bg.opacity(0.3), in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.08)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
    }
}
