import SwiftUI

/// A coach's sign that this calendar is someone else's: their name on solid
/// green, across the top of the screen. It stays while the page scrolls.
struct AthleteBar: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.title3.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10)
            // Extends under the clock. Dark enough for white text and the status bar.
            .background(RB.athleteBar, ignoresSafeAreaEdges: .top)
            .accessibilityLabel("\(name)'s calendar")
            .accessibilityAddTraits(.isHeader)
    }
}
