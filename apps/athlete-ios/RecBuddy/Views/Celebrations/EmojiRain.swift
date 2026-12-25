import SwiftUI
import UIKit

/// One shower of emojis, drawn in a single canvas.
struct EmojiRain: View {
    struct Drop: Equatable {
        let emoji: String
        let x: Double        // 0...1 across the screen
        let size: Double
        let drift: Double
        let spin: Double     // degrees over the whole fall
        let delay: Double
        let duration: Double
    }
    static let length = 3.2
    static let maxDrops = 60
    private static let resolvedSize = 40.0

    static func drops(for emojis: [String]) -> [Drop] {
        guard !emojis.isEmpty else { return [] }
        return (0..<min(maxDrops, max(34, emojis.count))).map { i in
            Drop(emoji: emojis[i % emojis.count], x: .random(in: 0.03...0.97), size: .random(in: 20...38),
                 drift: .random(in: -25...25), spin: .random(in: -80...80),
                 delay: .random(in: 0...1.1), duration: .random(in: 1.6...2.1))
        }
    }

    @State private var drops: [Drop]
    @State private var start = Date()

    init(emojis: [String]) { _drops = State(initialValue: Self.drops(for: emojis)) }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let now = timeline.date.timeIntervalSince(start)
                var images: [String: GraphicsContext.ResolvedText] = [:]
                for drop in drops {
                    let t = (now - drop.delay) / drop.duration
                    guard t > 0, t < 1 else { continue }
                    let image = images[drop.emoji]
                        ?? context.resolve(Text(drop.emoji).font(.system(size: Self.resolvedSize)))
                    images[drop.emoji] = image
                    var c = context
                    c.translateBy(x: drop.x * size.width + drop.drift * t,
                                  y: -50 + (size.height + 100) * t * (0.55 + 0.45 * t)) // speeds up as it falls
                    c.rotate(by: .degrees(drop.spin * t))
                    c.scaleBy(x: drop.size / Self.resolvedSize, y: drop.size / Self.resolvedSize)
                    c.draw(image, at: .zero)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The rain gets its own window, because tapping a celebration opens the
/// workout in a sheet, which would cover anything drawn behind it. The window
/// ignores touches and exists only while emojis are falling.
@MainActor private final class RainWindow {
    private var window: UIWindow?

    func show(_ rain: CelebrationRain) {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
        let host = UIHostingController(rootView: Showers(rain: rain))
        host.view.backgroundColor = .clear
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .dark // keeps the status bar white
        window.windowLevel = .statusBar
        window.isUserInteractionEnabled = false
        window.rootViewController = host
        window.isHidden = false
        self.window = window
    }

    func hide() { window?.isHidden = true; window = nil }

    private struct Showers: View {
        let rain: CelebrationRain
        var body: some View {
            ZStack {
                Color.clear
                ForEach(rain.showers) { shower in
                    EmojiRain(emojis: shower.emojis)
                        .task {
                            try? await Task.sleep(for: .seconds(EmojiRain.length))
                            rain.finish(shower)
                        }
                }
            }
        }
    }
}

private struct CelebrationRainModifier: ViewModifier {
    let athleteId: String
    @State private var rain = CelebrationRain()
    @State private var window = RainWindow()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(rain)
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { Task { await rain.check(reduceMotion: reduceMotion) } }
            }
            .task(id: athleteId) {
                await rain.listen(athleteId: athleteId) {
                    // One that arrives in the background waits for the app to open.
                    if UIApplication.shared.applicationState == .active { await rain.check(reduceMotion: reduceMotion) }
                }
            }
            .onChange(of: rain.showers.isEmpty) { _, empty in empty ? window.hide() : window.show(rain) }
            .onDisappear { window.hide() }
    }
}

extension View {
    /// Rains this person's unseen celebrations over the whole app.
    func celebrationRain(athleteId: String) -> some View { modifier(CelebrationRainModifier(athleteId: athleteId)) }
}
