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
    /// The tab it sits behind. Sheets and settings pages have none: theirs holds still.
    var tab: AppTab? = nil
    /// Extra darkness, for pages that are mostly text.
    var dim: Double = 0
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
            // Keeps text readable: a little at the very top and bottom, and more in sheets.
            .overlay(LinearGradient(stops: [
                .init(color: RB.bg.opacity(0.35), location: 0), .init(color: RB.bg.opacity(0), location: 0.18),
                .init(color: RB.bg.opacity(0), location: 0.7), .init(color: RB.bg.opacity(0.45), location: 1),
            ], startPoint: .top, endPoint: .bottom))
            .overlay(RB.bg.opacity(tab == nil ? max(0.35, dim) : dim))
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
    func glassCard(radius: CGFloat = 18) -> some View { glass(in: RoundedRectangle(cornerRadius: radius)) }

    @ViewBuilder func glass(in shape: some InsettableShape) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.clear, in: shape)
        } else {
            background(RB.bg.opacity(0.3), in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.08)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
    }

    /// A solid colour when it's set (a selection, or your own message), otherwise clear glass.
    @ViewBuilder func glass(or color: Color?, in shape: some InsettableShape) -> some View {
        if let color { background(color, in: shape) } else { glass(in: shape) }
    }

    /// A short sheet the page behind shows through: the system's own glass, or frosted before iOS 26.
    @ViewBuilder func glassSheet() -> some View {
        if #available(iOS 26, *) { self } else { presentationBackground(.ultraThinMaterial) }
    }

    /// Buttons pinned under a scrolling page: content fades out behind them.
    func fadeBar() -> some View {
        background(LinearGradient(colors: [RB.bg.opacity(0), RB.bg.opacity(0.75)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea())
    }
}
