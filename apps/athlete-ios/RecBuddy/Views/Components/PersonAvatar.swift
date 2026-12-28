import SwiftUI

/// Someone's photo in a circle, or their initials on clear glass until it loads.
/// Decorative: the row or button around it says who it is.
struct PersonAvatar: View {
    let initials: String
    let url: String?
    var size: CGFloat = 40
    @HighContrast private var highContrast

    var body: some View {
        ZStack {
            if let url = url.flatMap(URL.init(string:)) {
                AsyncImage(url: url) {
                    $0.resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
                } placeholder: { glass }
            } else {
                glass
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Drawn rather than the system's Liquid Glass, which can't show through
    /// the glass cards these usually sit on.
    private var glass: some View {
        ZStack {
            if highContrast {
                Circle().fill(RB.surface2)
            } else {
                Circle().fill(LinearGradient(stops: [.init(color: .white.opacity(0.28), location: 0),
                                                     .init(color: .white.opacity(0.08), location: 0.5),
                                                     .init(color: .white.opacity(0.16), location: 1)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            // The rim catches the light at the top left, and a little at the bottom right.
            Circle().strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0.85), location: 0.05),
                                                         .init(color: .white.opacity(0.28), location: 0.5),
                                                         .init(color: .white.opacity(0.6), location: 0.95)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: max(1, size / 36))
            Text(initials)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
        }
    }
}

extension View {
    /// Cuts a gap out of an avatar where another one overlaps it. `x` and `y`
    /// are from this avatar's center to the other's.
    @ViewBuilder func overlapped(by size: CGFloat?, x: CGFloat, y: CGFloat = 0) -> some View {
        if let size {
            mask {
                Rectangle()
                    .overlay { Circle().frame(width: size + 4, height: size + 4).offset(x: x, y: y).blendMode(.destinationOut) }
                    .compositingGroup()
            }
        } else { self }
    }
}
