import CoreGraphics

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
