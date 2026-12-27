import SwiftUI

/// Plays when a run fills the weekly bar: one light travels inside it, spilling
/// softly along its length, swelling at each quarter, and fading slowly.
struct QuarterLights: View {
    static let seconds = 5.6
    /// Lets the bar finish filling first.
    private static let wait = 0.8
    /// Room around the bar for the light to spill into.
    static let spill: CGFloat = 70
    let start: Date

    /// Rounded the way the miles are shown, so "35.0 / 35.0" is always complete.
    static func complete(done: Double, planned: Double) -> Bool { planned > 0 && done >= planned - 0.05 }

    /// The miles that just landed are the ones that filled the week.
    static func plays(landing: Double, done: Double, planned: Double) -> Bool {
        landing > 0 && complete(done: done, planned: planned) && !complete(done: done - landing, planned: planned)
    }

    /// How bright the light is, 0 to 1, at `u` along the bar.
    static func brightness(at u: Double, after time: Double) -> Double {
        let since = time - wait - 0.9 * (0.6 * u * u + 0.7 * u)
        guard since > 0 else { return 0 }
        let rise = min(since / 0.26, 1), fade = max(0, since - 0.12)
        let quarters = [0.25, 0.5, 0.75].reduce(0) { $0 + exp(-pow(($1 - u) / 0.105, 2)) }
        let settle = min(1, max(0, (seconds - time) / 0.8))
        return min(1, rise * rise * (3 - 2 * rise) * (0.5 * exp(-2 * fade) + 0.42 * quarters * exp(-1.5 * fade)) * settle)
    }

    var body: some View {
        TimelineView(.animation) { now in
            let time = now.date.timeIntervalSince(start)
            Canvas { context, size in
                let y = size.height / 2, left = Self.spill, width = size.width - 2 * Self.spill
                let columns = stride(from: 0, to: width, by: 3).map { x in
                    (x: x, light: Self.brightness(at: x / width, after: time))
                }.filter { $0.light > 0.01 }
                // Three depths of glow: wide and green, then closer and warmer.
                for (blur, reach, color, strength) in Self.layers {
                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter
                        layer.addFilter(.blur(radius: blur))
                        for c in columns {
                            let u = c.x / width
                            let uneven = 1 + 0.16 * sin(u * 23 + 1.3) + 0.1 * sin(u * 41 + time * 2.1)
                            let ends = min(1, min(c.x, width - c.x) / 10 + 0.35)
                            let h = reach * (0.45 + 0.55 * c.light) * uneven * ends
                            let glow = Gradient(stops: Self.falloff.map { .init(color: color.opacity(strength * c.light * $0.1), location: $0.0) })
                            layer.fill(Path(CGRect(x: left + c.x, y: y - h, width: 3, height: h * 2.25)),
                                       with: .linearGradient(glow, startPoint: CGPoint(x: 0, y: y - h), endPoint: CGPoint(x: 0, y: y + h * 1.25)))
                        }
                    }
                }
                // The bar itself runs close to white where the light is.
                context.drawLayer { layer in
                    layer.clip(to: Path(roundedRect: CGRect(x: left, y: y - 2.5, width: width, height: 5), cornerRadius: 2.5))
                    layer.addFilter(.blur(radius: 1.5))
                    for c in columns {
                        layer.fill(Path(CGRect(x: left + c.x - 1, y: y - 4, width: 5, height: 8)),
                                   with: .color(Color(red: 0.98, green: 1, blue: 0.91).opacity(0.92 * c.light)))
                    }
                }
            }
        }
        .padding(-Self.spill)
        .allowsHitTesting(false)
    }

    private static let layers: [(CGFloat, CGFloat, Color, Double)] = [
        (16, 50, Color(red: 0.25, green: 0.59, blue: 0.16), 0.5),
        (8, 24, Color(red: 0.47, green: 0.84, blue: 0.18), 0.42),
        (3, 9, Color(red: 0.75, green: 1, blue: 0.35), 0.5),
    ]
    private static let falloff: [(Double, Double)] = [(0, 0), (0.15, 0.05), (0.3, 0.24), (0.44, 1), (0.56, 0.62), (0.75, 0.13), (0.9, 0.03), (1, 0)]
}
