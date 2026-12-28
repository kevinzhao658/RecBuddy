import SwiftUI

/// The race countdown: a small hourglass, then the days left.
struct RaceCountdownLabel: View {
    let countdown: RaceCountdown

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "hourglass").font(.caption.weight(.medium))
            Text(countdown.shortText).font(.subheadline.weight(.medium)).monospacedDigit()
        }
        .foregroundStyle(countdown.isClose ? RB.accent : .white)
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // leaves room for the name beside it
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(countdown.spokenText)
    }
}
