import SwiftUI

/// The picture behind every screen: the chosen scene at the current time of day.
struct SceneBackground: View {
    /// The tab it sits behind. Sheets and settings pages have none, and theirs is darker.
    var tab: AppTab? = nil
    /// Extra darkness, for pages that are mostly text.
    var dim: Double = 0
    /// Darkens gently toward the edges, so the eye goes to today's workouts.
    var vignette = false
    /// The brighter version the app opens with.
    var opening = false
    @AppStorage(AppScene.storageKey) private var chosen = AppScene.aurora
    @State private var own = OwnBackground.shared
    @HighContrast private var highContrast

    var body: some View {
        GeometryReader { space in
            if chosen == .own, let photo = own.image {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: space.size.width, height: space.size.height)
                    .overlay(.black.opacity(opening ? own.shade * 0.55 : own.shade))
            } else {
                let scene = chosen.available(hasPhoto: false)
                TimelineView(.everyMinute) { now in
                    let time = scene.shown(at: TimeOfDay(now.date))
                    ZStack {
                        Image(decorative: scene.image(time)).resizable().scaledToFill()
                            .frame(width: space.size.width, height: space.size.height, alignment: .top)
                            .overlay(.black.opacity(opening ? time.openingShade : time.shade))
                            .id(scene.image(time))
                            .transition(.opacity)
                    }
                    .animation(.easeInOut(duration: 0.8), value: scene.image(time))
                }
            }
        }
        // Keeps text readable: a little at the very top and bottom, and more in sheets.
        .overlay(LinearGradient(stops: [
            .init(color: RB.bg.opacity(0.35), location: 0), .init(color: RB.bg.opacity(0), location: 0.18),
            .init(color: RB.bg.opacity(0), location: 0.7), .init(color: RB.bg.opacity(0.45), location: 1),
        ], startPoint: .top, endPoint: .bottom))
        .overlay { if vignette { edges } }
        .overlay(RB.bg.opacity(max(dim, highContrast ? 0.6 : tab == nil ? 0.15 : 0)))
        .background(RB.bg)
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Clear behind the workouts, a little above the middle, and darkest in the corners.
    private var edges: some View {
        EllipticalGradient(stops: [.init(color: .black.opacity(0), location: 0), .init(color: .black.opacity(0.27), location: 0.4),
                                   .init(color: .black.opacity(0.56), location: 0.75), .init(color: .black.opacity(0.7), location: 1)],
                           center: UnitPoint(x: 0.5, y: 0.4), startRadiusFraction: 0.22, endRadiusFraction: 0.75)
    }
}

extension View {
    /// Clear Liquid Glass over the scene. Before iOS 26, frosted glass with a bright top edge.
    func glassCard(radius: CGFloat = 18) -> some View { glass(in: RoundedRectangle(cornerRadius: radius)) }

    /// With high contrast on, a solid card instead.
    func glass(in shape: some InsettableShape) -> some View { modifier(ClearGlass(shape: shape)) }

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

private struct ClearGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @HighContrast private var highContrast

    init(shape: S) { self.shape = shape }

    func body(content: Content) -> some View {
        if highContrast {
            content.background(RB.bg.opacity(0.95), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.4), lineWidth: 1).allowsHitTesting(false))
        } else if #available(iOS 26, *) {
            content.glassEffect(.clear, in: shape)
        } else {
            content.background(RB.bg.opacity(0.3), in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.08)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
    }
}
