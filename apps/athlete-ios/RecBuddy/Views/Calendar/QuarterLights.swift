import CoreImage
import SwiftUI

/// Plays when a run fills the weekly bar: one light travels inside it, spilling
/// softly along its length, swelling at each quarter, and fading slowly.
struct QuarterLights: View {
    static let seconds = 5.8
    /// Lets the bar finish filling first.
    static let wait = 0.6
    /// Seconds for the light to run the length of the bar.
    static let pace = 1.15
    /// Room around the bar for the light to spill into.
    nonisolated static let spill: CGFloat = 70

    let glows: [Glow]

    /// Rounded the way the miles are shown, so "35.0 / 35.0" is always complete.
    static func complete(done: Double, planned: Double) -> Bool { planned > 0 && done >= planned - 0.05 }

    /// The miles that just landed are the ones that filled the week.
    static func plays(landing: Double, done: Double, planned: Double) -> Bool {
        landing > 0 && complete(done: done, planned: planned) && !complete(done: done - landing, planned: planned)
    }

    /// How bright the light is, 0 to 1, as it passes `u` along the bar.
    nonisolated static func brightness(at u: Double) -> Double { 0.5 + swell(at: u) }

    /// The extra at each quarter.
    nonisolated static func swell(at u: Double) -> Double {
        0.42 * [0.25, 0.5, 0.75].reduce(0) { $0 + exp(-pow(($1 - u) / 0.105, 2)) }
    }

    var body: some View {
        TravelingLight(glows: glows)
            .padding(-Self.spill)
            .allowsHitTesting(false)
    }

    /// The whole bar lit at once, and how many bar lengths its light trails behind the front edge.
    struct Glow { let image: CGImage, tail: Double }

    /// Draws the light itself, and the quarters, which take longer to fade.
    /// It's slow, so it happens once, off the main thread, while the miles are still flying.
    nonisolated static func draw(width: CGFloat, scale: CGFloat) async -> [Glow] {
        guard width > 0 else { return [] }
        async let light = glow(width: width, scale: scale) { 0.5 + 0.5 * swell(at: $0) }
        async let quarters = glow(width: width, scale: scale) { 0.5 * swell(at: $0) }
        return await [light.map { Glow(image: $0, tail: 1.5) }, quarters.map { Glow(image: $0, tail: 2.2) }].compactMap { $0 }
    }

    nonisolated private static func glow(width: CGFloat, scale: CGFloat, light: @Sendable (Double) -> Double) async -> CGImage? {
        let area = CGRect(x: 0, y: 0, width: (width + 2 * spill) * scale, height: (5 + 2 * spill) * scale).integral
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let y = spill + 2.5
        /// One drawing, top down and in points.
        func layer(_ blur: CGFloat, _ paint: (CGContext) -> Void) -> CIImage? {
            guard let context = CGContext(data: nil, width: Int(area.width), height: Int(area.height), bitsPerComponent: 8, bytesPerRow: 0,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.translateBy(x: 0, y: area.height)
            context.scaleBy(x: scale, y: -scale)
            paint(context)
            return context.makeImage().map { CIImage(cgImage: $0).applyingGaussianBlur(sigma: blur * scale).cropped(to: area) }
        }
        let columns = stride(from: 0, to: width, by: 1).map { (x: $0, light: light($0 / width)) }
        // Three depths of glow: wide and green, then closer and warmer.
        var picture = CIImage.empty()
        for (blur, reach, color, strength) in layers {
            let depth = layer(blur) { context in
                for c in columns {
                    let u = c.x / width
                    let uneven = 1 + 0.16 * sin(u * 23 + 1.3) + 0.1 * sin(u * 41 + 2)
                    let ends = min(1, min(c.x, width - c.x) / 10 + 0.35)
                    let h = reach * (0.45 + 0.55 * c.light) * uneven * ends
                    let colors = falloff.map { CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: strength * c.light * $0.1) }
                    guard let fade = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: falloff.map { CGFloat($0.0) }) else { continue }
                    context.saveGState()
                    context.clip(to: CGRect(x: spill + c.x, y: y - h, width: 1, height: h * 2.25))
                    context.drawLinearGradient(fade, start: CGPoint(x: 0, y: y - h), end: CGPoint(x: 0, y: y + h * 1.25), options: [])
                    context.restoreGState()
                }
            }
            if let depth { picture = depth.composited(over: picture) }
        }
        // The bar itself runs close to white where the light is.
        let bar = layer(0) { context in
            context.addPath(CGPath(roundedRect: CGRect(x: spill, y: y - 2.5, width: width, height: 5), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            context.clip()
            for c in columns {
                context.setFillColor(CGColor(srgbRed: 0.98, green: 1, blue: 0.91, alpha: 0.92 * c.light))
                context.fill(CGRect(x: spill + c.x, y: y - 3, width: 1, height: 6))
            }
        }
        if let bar { picture = bar.composited(over: picture) }
        return CIContext().createCGImage(picture, from: area, format: .RGBA8, colorSpace: space)
    }

    nonisolated private static let layers: [(CGFloat, CGFloat, (CGFloat, CGFloat, CGFloat), Double)] = [
        (16, 50, (0.25, 0.59, 0.16), 0.5),
        (8, 24, (0.47, 0.84, 0.18), 0.42),
        (3, 9, (0.75, 1, 0.35), 0.5),
    ]
    nonisolated private static let falloff: [(Double, Double)] = [(0, 0), (0.15, 0.05), (0.3, 0.24), (0.44, 1), (0.56, 0.62), (0.75, 0.13), (0.9, 0.03), (1, 0)]
}

/// Slides a soft window over the drawn glow. Core Animation moves it outside the
/// app's own drawing, so it stays smooth while the page below rearranges.
private struct TravelingLight: UIViewRepresentable {
    let glows: [QuarterLights.Glow]

    func makeUIView(context: Context) -> LightView { LightView(glows: glows) }
    func updateUIView(_ view: LightView, context: Context) {}
}

private final class LightView: UIView {
    private let glows: [QuarterLights.Glow]

    init(glows: [QuarterLights.Glow]) {
        self.glows = glows
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard layer.sublayers == nil, bounds.width > 2 * QuarterLights.spill else { return }
        for glow in glows { slide(glow, in: bounds.size) }
    }

    private func slide(_ light: QuarterLights.Glow, in size: CGSize) {
        let tail = light.tail
        let glow = CALayer()
        glow.frame = CGRect(origin: .zero, size: size)
        glow.contents = light.image

        let bar = size.width - 2 * QuarterLights.spill
        let head = 0.24, length = (tail + head) * bar
        let window = CAGradientLayer()
        window.startPoint = CGPoint(x: 0, y: 0.5)
        window.endPoint = CGPoint(x: 1, y: 0.5)
        let stops = (0...40).map { Double($0) / 40 }
        window.locations = stops.map { NSNumber(value: $0) }
        window.colors = stops.map { at in
            let behind = (1 - at) * (tail + head)   // bar lengths behind the front edge
            let rise = min(1, behind / head)
            let fade = max(0, behind - head) / tail
            let alpha = rise * rise * (3 - 2 * rise) * exp(-3.2 * fade) * (1 - fade * fade)
            return UIColor(white: 1, alpha: alpha).cgColor
        }
        window.frame = CGRect(x: -length, y: 0, width: length, height: size.height)
        glow.mask = window
        layer.addSublayer(glow)

        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = -length / 2
        slide.toValue = size.width + length / 2
        slide.duration = (size.width + length) / bar * QuarterLights.pace
        slide.beginTime = CACurrentMediaTime() + QuarterLights.wait
        slide.fillMode = .both
        slide.isRemovedOnCompletion = false
        slide.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        window.add(slide, forKey: "slide")
    }
}
