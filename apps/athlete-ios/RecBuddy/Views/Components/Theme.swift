import SwiftUI

/// Design tokens matching the reference mockups (_ui_ref/screenshots/handoff)
/// and the web app's theme.css: volt lime on near-black.
enum RB {
    static let accent    = Color(red: 0xAD/255, green: 0xFF/255, blue: 0x2F/255) // #ADFF2F
    static let accent2   = Color(red: 0x7C/255, green: 0xCB/255, blue: 0x00/255) // #7CCB00
    static let athleteBar = Color(red: 0x2B/255, green: 0x7A/255, blue: 0x0F/255) // #2B7A0F, 5.4:1 under white
    static let onAccent  = Color(red: 0x0A/255, green: 0x0C/255, blue: 0x08/255) // #0A0C08
    static let bg        = Color(red: 0x0A/255, green: 0x0C/255, blue: 0x08/255) // #0A0C08 (matches web --color-bg)
    static let surface   = Color(red: 0x15/255, green: 0x18/255, blue: 0x10/255) // cards
    static let surface2  = Color(red: 0x1D/255, green: 0x21/255, blue: 0x16/255) // fields / raised
    static let fill      = Color.white.opacity(0.12)                              // small tiles inside a glass card
    static let line      = Color.white.opacity(0.08)                              // hairlines
    static let textMute  = Color.white.opacity(0.75)
    static let textFaint = Color.white.opacity(0.55)

    // ── Brushed-metal treatment (mirrors theme.css --rb-surface/--rb-bevel) ──
    /// Diagonal dark-metal card gradient: #23271B → #181B12 → #0E100A at 157°.
    static let metalSurface = LinearGradient(
        stops: [
            .init(color: Color(red: 0x23/255, green: 0x27/255, blue: 0x1B/255), location: 0),
            .init(color: Color(red: 0x18/255, green: 0x1B/255, blue: 0x12/255), location: 0.46),
            .init(color: Color(red: 0x0E/255, green: 0x10/255, blue: 0x0A/255), location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Raised-field metal gradient: #262B1C → #181C11.
    static let metalSurface2 = LinearGradient(
        colors: [Color(red: 0x26/255, green: 0x2B/255, blue: 0x1C/255),
                 Color(red: 0x18/255, green: 0x1C/255, blue: 0x11/255)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Ambient lime glow at the top of every screen (theme.css body radial).
    static let bgGlow = RadialGradient(
        colors: [accent.opacity(0.06), .clear],
        center: .top, startRadius: 0, endRadius: 480)

    // Two-tone metallic wordmark colors (theme.css .rb-metal-lime / -silver)
    static let metalLime        = Color(red: 0xC8/255, green: 0xFF/255, blue: 0x5C/255) // #C8FF5C
    static let metalLimeEdge    = Color(red: 0x7D/255, green: 0xC4/255, blue: 0x21/255) // #7DC421
    static let metalSilver      = Color(red: 0xFC/255, green: 0xFF/255, blue: 0xF6/255) // #FCFFF6
    static let metalSilverEdge  = Color(red: 0x97/255, green: 0xA7/255, blue: 0x84/255) // #97A784
}

/// Embossed-metal text (theme.css .rb-metal-*): white top edge, darker bottom
/// edge, deep drop shadows — apply to wordmark-scale type only.
struct MetalText: ViewModifier {
    let edge: Color
    func body(content: Content) -> some View {
        content
            .shadow(color: .white.opacity(0.45), radius: 0, y: -1) // top highlight edge
            .shadow(color: edge, radius: 0, y: 1)                  // machined bottom edge
            .shadow(color: .black.opacity(0.45), radius: 2, y: 2)
            .shadow(color: .black.opacity(0.4), radius: 7, y: 4)
    }
}
extension View {
    func metalLime() -> some View { modifier(MetalText(edge: RB.metalLimeEdge)) }
    func metalSilver() -> some View { modifier(MetalText(edge: RB.metalSilverEdge)) }
}

/// Small section label in sentence case ("Email", "Coach's note").
/// Pass `color` to override the default textMute tint (e.g. RB.accent for plan-week header).
struct RBLabel: View {
    let text: String
    var color: Color? = nil
    /// Positional init so callers can write `RBLabel("Title")` or `RBLabel("Title", color: RB.accent)`.
    init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color ?? RB.textMute)
    }
}

/// The volt pill CTA: glowing lime, heavy italic capitals. The one place the app
/// uses all caps. Not condensed: that width has no italic, so the slant is lost.
struct VoltButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.heavy))
            .italic()
            .textCase(.uppercase)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(prominent ? RB.onAccent : .white)
            .glass(or: prominent ? RB.accent : nil, in: Capsule())
            .contentShape(Capsule()) // whole pill tappable
            .shadow(color: prominent ? RB.accent.opacity(configuration.isPressed ? 0.15 : 0.45) : .clear,
                    radius: 14, y: 2)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.85 : 1)
    }
}

/// The app's card: clear glass over the scene. Highlighted ones ask for attention.
struct RBCard: ViewModifier {
    var highlighted = false
    func body(content: Content) -> some View {
        content
            .glassCard(radius: 16)
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.white.opacity(highlighted ? 0.7 : 0), lineWidth: 1.5))
    }
}
extension View {
    func rbCard(highlighted: Bool = false) -> some View { modifier(RBCard(highlighted: highlighted)) }
}

/// Dark form-field background for text fields only. It takes taps to start
/// typing, so a button or menu inside it would never get them.
struct RBField: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content
            .focused($focused)
            .padding(.horizontal, 14).padding(.vertical, 13)
            .glass(in: RoundedRectangle(cornerRadius: 12))
            // The whole box takes a tap, not just the line of text in it.
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}
extension View {
    func rbField() -> some View { modifier(RBField()) }
}


/// The line under the wordmark, in the same slanted letters.
struct Tagline: View {
    var body: some View {
        Text("UNLEASH YOURSELF")
            .font(.custom("SairaCondensed-ExtraBold", fixedSize: 16))
            .foregroundStyle(.white.opacity(0.88))
            .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
            .fixedSize()
            .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.21, d: 1, tx: 0, ty: 0))
            // The slant leaves the wordmark's letters left of its center; this lines up with them.
            .offset(x: -5.5)
            .accessibilityLabel("Unleash yourself")
    }
}

/// The RecBuddy wordmark — Saira Condensed ExtraBold (bundled), synthetic
/// italic, -0.03em tracking, two-tone embossed metal. Mirrors the coach web
/// Wordmark component exactly.
struct Wordmark: View {
    var size: CGFloat = 44
    /// false draws flat glyphs with no metal shadows, for use as a mask.
    var metal = true
    var body: some View {
        HStack(spacing: 0) {
            if metal {
                Text("Rec").foregroundStyle(RB.metalLime).metalLime()
                Text("Buddy").foregroundStyle(RB.metalSilver).metalSilver()
            } else {
                Text("RecBuddy")
            }
        }
        .font(.custom("SairaCondensed-ExtraBold", size: size))
        .kerning(size * -0.03)
        // Saira Condensed ships no italic face and SwiftUI's .italic() silently
        // no-ops on custom fonts — synthesize the same ~12° oblique the web's
        // CSS `italic` fakes (tan 12° ≈ 0.21; negative c slants the top right).
        .projectionEffect(ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: -0.21, d: 1, tx: 0, ty: 0)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("RecBuddy")
    }
}

/// A word in the wordmark's lettering: same font, slant, and metal edge.
struct WordmarkText: View {
    let text: String
    var size: CGFloat = 26
    /// Lime like "Rec", or silver like "Buddy".
    var isLime = false

    init(_ text: String, size: CGFloat = 26, isLime: Bool = false) {
        self.text = text; self.size = size; self.isLime = isLime
    }

    var body: some View {
        Group {
            if isLime { Text(text).foregroundStyle(RB.metalLime).metalLime() }
            else { Text(text).foregroundStyle(RB.metalSilver).metalSilver() }
        }
        .font(.custom("SairaCondensed-ExtraBold", size: size))
        .kerning(size * -0.02)
        .projectionEffect(ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: -0.21, d: 1, tx: size * 0.2, ty: 0)))
    }
}
