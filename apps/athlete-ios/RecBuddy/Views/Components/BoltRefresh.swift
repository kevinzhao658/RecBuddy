import SwiftUI
import UIKit

extension View {
    /// Pull to refresh with the neon bolt in place of the system's wheel. The
    /// pull itself is still the system's.
    func boltRefreshable(_ action: @escaping @MainActor () async -> Void) -> some View {
        refreshable {
            // In its own task: SwiftUI cancels a pull to refresh when the screen
            // redraws, and loading redraws it right away. The light gets at
            // least one full lap, so a quick refresh doesn't just flicker.
            async let lap: Void? = try? Task.sleep(for: .seconds(BoltView.lap))
            await Task { await action() }.value
            _ = await lap
        }
        .background(BoltRefreshFinder())
    }
}

/// The app's bolt as one outline, 49 by 45 points. Same art as the app icon.
enum NeonBolt {
    static let path: CGPath = {
        let p = CGMutablePath()
        func c(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            let o = p.currentPoint
            p.addCurve(to: CGPoint(x: o.x + x, y: o.y + y), control1: CGPoint(x: o.x + x1, y: o.y + y1),
                       control2: CGPoint(x: o.x + x2, y: o.y + y2))
        }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func by(_ x: CGFloat, _ y: CGFloat) { let o = p.currentPoint; line(o.x + x, o.y + y) }
        p.move(to: CGPoint(x: 25.946, y: 44.938))
        c(-0.664, 0.845, -2.021, 0.375, -2.021, -0.698)
        line(23.925, 33.937)
        c(0, -1.249, -1.013, -2.262, -2.262, -2.262)
        line(10.287, 31.675)
        c(-0.92, 0, -1.456, -1.04, -0.92, -1.788)
        by(7.48, -10.471)
        c(1.07, -1.497, 0, -3.578, -1.842, -3.578)
        line(1.237, 15.838)
        c(-0.92, 0, -1.456, -1.04, -0.92, -1.788)
        line(10.013, 0.474)
        c(0.214, -0.297, 0.556, -0.474, 0.92, -0.474)
        by(28.894, 0)
        c(0.92, 0, 1.456, 1.04, 0.92, 1.788)
        by(-7.48, 10.471)
        c(-1.07, 1.498, 0, 3.579, 1.842, 3.579)
        by(11.377, 0)
        c(0.943, 0, 1.473, 1.088, 0.89, 1.83)
        p.closeSubpath()
        return p
    }()

    /// All the way around, for light that travels at an even speed.
    static let length: CGFloat = {
        var total: CGFloat = 0, start = CGPoint.zero, last = CGPoint.zero
        path.flattened(threshold: 0.1).applyWithBlock { e in
            switch e.pointee.type {
            case .moveToPoint: start = e.pointee.points[0]; last = start
            case .addLineToPoint:
                let p = e.pointee.points[0]
                total += hypot(p.x - last.x, p.y - last.y); last = p
            case .closeSubpath: total += hypot(start.x - last.x, start.y - last.y)
            default: break
            }
        }
        return total
    }()
}

/// The bolt itself. Core Animation runs it, so it stays smooth while a screen loads.
final class BoltView: UIView {
    /// One trip around the outline.
    static let lap = 1.1
    private static let scale: CGFloat = 0.78
    private let track = CAShapeLayer(), tail = CAShapeLayer(), head = CAShapeLayer(), core = CAShapeLayer()
    private var lights: [CAShapeLayer] { [tail, head, core] }

    /// How much of the outline a pull has drawn, from 0 to 1.
    static func drawn(pulled: CGFloat) -> CGFloat { min(1, max(0, (pulled - 28) / 92)) }

    var isRunning: Bool { head.animation(forKey: "lap") != nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        let lime = UIColor(RB.accent)
        style(track, .white.withAlphaComponent(0.22), 2)
        style(tail, lime.withAlphaComponent(0.45), 3)
        style(head, lime, 3.4)
        style(core, UIColor(red: 0.965, green: 1, blue: 0.9, alpha: 1), 1.2)
        head.shadowColor = lime.cgColor
        head.shadowOpacity = 1
        head.shadowRadius = 6
        head.shadowOffset = .zero
        draw(0)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private func style(_ l: CAShapeLayer, _ color: UIColor, _ width: CGFloat) {
        l.path = NeonBolt.path
        l.fillColor = nil
        l.strokeColor = color.cgColor
        l.lineWidth = width
        l.lineCap = .round
        l.lineJoin = .round
        layer.addSublayer(l)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let box = NeonBolt.path.boundingBoxOfPath
        for l in [track] + lights {
            l.bounds = box
            l.position = CGPoint(x: bounds.midX, y: bounds.midY)
            l.transform = CATransform3DMakeScale(Self.scale, Self.scale, 1)
        }
    }

    /// Pulling: the outline draws itself.
    func draw(_ amount: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in lights { l.lineDashPattern = nil; l.strokeEnd = amount }
        layer.opacity = Float(min(1, amount * 4))
        CATransaction.commit()
    }

    /// Loading: a streak of light goes around the outline, brightest at the front.
    func run(lessMotion: Bool) {
        draw(1)
        guard !lessMotion else { return }
        let all = NeonBolt.length
        for (l, share) in [(tail, 0.42), (head, 0.22), (core, 0.16)] as [(CAShapeLayer, CGFloat)] {
            l.lineDashPattern = [all * share, all * (1 - share)].map { NSNumber(value: Double($0)) }
            // Every streak ends at the same point, which is its front.
            let first = -all * (0.42 - share)
            let trip = CABasicAnimation(keyPath: "lineDashPhase")
            trip.fromValue = first
            trip.toValue = first - all
            trip.duration = Self.lap
            trip.repeatCount = .infinity
            trip.isRemovedOnCompletion = false   // keeps going after the app was in the background
            l.lineDashPhase = first
            l.add(trip, forKey: "lap")
        }
    }

    func stop() { lights.forEach { $0.removeAnimation(forKey: "lap") } }
}

private struct BoltRefreshFinder: UIViewRepresentable {
    func makeUIView(context: Context) -> BoltRefreshProbe { BoltRefreshProbe() }
    func updateUIView(_ view: BoltRefreshProbe, context: Context) { DispatchQueue.main.async { view.attach() } }
}

/// Sits behind a scroll view, finds that scroll view's refresh control, and puts
/// the bolt in it. If it ever can't, the system's own wheel shows instead.
final class BoltRefreshProbe: UIView {
    private weak var scroll: UIScrollView?
    private weak var control: UIRefreshControl?
    private let bolt = BoltView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
    private var watching: NSKeyValueObservation?
    private var loading = false

    override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        DispatchQueue.main.async { [weak self] in self?.attach() }
    }
    override func layoutSubviews() { super.layoutSubviews(); attach() }

    func attach() {
        guard window != nil else { return }
        if let control, control === scroll?.refreshControl, control.window != nil, bolt.superview === control { return }
        guard let found = scrollBehind(), let wheel = found.refreshControl else { return }
        scroll = found
        control = wheel
        wheel.tintColor = .clear   // hides the wheel, keeps the pull
        wheel.addSubview(bolt)
        bolt.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bolt.centerXAnchor.constraint(equalTo: wheel.centerXAnchor), bolt.centerYAnchor.constraint(equalTo: wheel.centerYAnchor),
            bolt.widthAnchor.constraint(equalToConstant: 60), bolt.heightAnchor.constraint(equalToConstant: 60),
        ])
        watching = found.observe(\.contentOffset) { [weak self] scroll, _ in
            MainActor.assumeIsolated { self?.moved(scroll) }
        }
    }

    /// The nearest scroll view that can refresh and covers the same place on
    /// screen. Tabs sit side by side, so another tab's never matches.
    private func scrollBehind() -> UIScrollView? {
        let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil)
        func search(_ view: UIView) -> UIScrollView? {
            if let s = view as? UIScrollView, s.refreshControl != nil, s.convert(s.bounds, to: nil).contains(center) { return s }
            for v in view.subviews { if let s = search(v) { return s } }
            return nil
        }
        var level = superview
        while let v = level {
            if let s = search(v) { return s }
            level = v.superview
        }
        return nil
    }

    private func moved(_ scroll: UIScrollView) {
        guard let control else { return }
        if control.isRefreshing {
            guard !loading else { return }
            loading = true
            bolt.run(lessMotion: UIAccessibility.isReduceMotionEnabled || UserDefaults.standard.bool(forKey: LessMotion.storageKey))
        } else {
            let pulled = -(scroll.contentOffset.y + scroll.adjustedContentInset.top)
            if loading {
                // Closing: the light keeps going and fades as the page moves up.
                bolt.layer.opacity = Float(min(1, max(0, pulled / 50)))
                if pulled < 1 { loading = false; bolt.stop(); bolt.draw(0) }
            } else {
                bolt.draw(BoltView.drawn(pulled: pulled))
            }
        }
    }
}
