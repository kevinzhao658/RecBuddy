import Observation
import SwiftUI

/// How far the weeks have been pulled sideways. Kept outside the calendar's own
/// state, so following a finger moves one layer and redraws no days.
@MainActor @Observable final class WeekSlide {
    var x: CGFloat = 0
    /// Where it is on screen right now, so a finger can catch it mid-slide.
    @ObservationIgnored var shown: CGFloat = 0
}

/// Moves its content by the slide.
struct Sliding<Content: View>: View {
    let slide: WeekSlide
    @ViewBuilder let content: Content
    var body: some View { content.modifier(SlideOffset(x: slide.x, slide: slide)) }
}

private struct SlideOffset: ViewModifier, @preconcurrency Animatable {
    var x: CGFloat
    let slide: WeekSlide
    var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }
    func body(content: Content) -> some View {
        slide.shown = x
        return content.offset(x: x)
    }
}
