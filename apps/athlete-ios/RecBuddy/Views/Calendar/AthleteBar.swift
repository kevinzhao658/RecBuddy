import SwiftUI

/// A coach's sign that this calendar is someone else's: their name on lime,
/// across the top of the screen. It stays while the page scrolls.
struct AthleteBar: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.title3.weight(.bold))
            .foregroundStyle(RB.onAccent)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(RB.accent, ignoresSafeAreaEdges: [])
            // The clock is white, so it stays on black above the lime.
            .background(RB.bg, ignoresSafeAreaEdges: .top)
            .accessibilityLabel("\(name)'s calendar")
            .accessibilityAddTraits(.isHeader)
    }
}
