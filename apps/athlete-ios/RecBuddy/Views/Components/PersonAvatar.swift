import SwiftUI

/// Someone's photo in a circle, or their initials until it loads.
/// Decorative: the row or button around it says who it is.
struct PersonAvatar: View {
    let initials: String
    let url: String?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(RB.surface2)
            if let url = url.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { letters }
            } else {
                letters
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var letters: some View {
        Text(initials)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(.white)
    }
}
