import SwiftUI

/// The race countdown: days left inside a ring that fills toward race day,
/// over a faint checkered flag. 40 points, like the photo and sync button.
struct RaceRing: View {
    let countdown: RaceCountdown
    private let size: CGFloat = 40
    private var color: Color { countdown.isClose ? RB.accent : .white }

    var body: some View {
        ZStack {
            CheckeredFlag().clipShape(Circle()).padding(4)
            Circle().stroke(.white.opacity(0.13), lineWidth: 2.5).padding(2)
            Circle()
                .trim(from: 0, to: max(0.02, countdown.progress))
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(2)
            VStack(spacing: 0) {
                Text("\(countdown.days)")
                    .font(.system(size: countdown.days > 99 ? 12.5 : 14, weight: .bold))
                    .foregroundStyle(color)
                Text(countdown.days == 1 ? "day" : "days")
                    .font(.system(size: 8))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .shadow(color: RB.bg.opacity(0.9), radius: 2)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(countdown.spokenText)
    }
}

/// See-through waving flag, about four checks across, lime to mint.
private struct CheckeredFlag: View {
    var body: some View {
        Canvas { ctx, box in
            let z = box.width, check = z / 4, steps = 6
            func wave(_ x: CGFloat) -> CGFloat { sin(x / z * .pi * 2.2 + 0.5) * z * 0.075 }
            var checks = Path()
            for i in -1...4 {
                for j in -1...4 where (i + j).isMultiple(of: 2) {
                    let x = CGFloat(i) * check, y = CGFloat(j) * check
                    let xs = (0...steps).map { x + check * CGFloat($0) / CGFloat(steps) }
                    let top = xs.map { CGPoint(x: $0, y: y + wave($0)) }
                    let bottom = xs.reversed().map { CGPoint(x: $0, y: y + check + wave($0)) }
                    checks.addLines(top + bottom)
                    checks.closeSubpath()
                }
            }
            ctx.translateBy(x: z / 2, y: z / 2)
            ctx.rotate(by: .degrees(-10))
            ctx.translateBy(x: -z / 2, y: -z / 2)

            let end = CGPoint(x: z, y: z)
            var flag = ctx
            flag.opacity = 0.2
            flag.fill(checks, with: .linearGradient(Self.foil, startPoint: .zero, endPoint: end))
            let cloth = Path(CGRect(x: -z * 0.2, y: -z * 0.2, width: z * 1.4, height: z * 1.4))
            ctx.fill(cloth, with: .linearGradient(Self.folds, startPoint: .zero, endPoint: CGPoint(x: z, y: z * 0.18)))
        }
        .accessibilityHidden(true)
    }

    private static let foil = Gradient(stops: [
        .init(color: Color(red: 0xE4/255, green: 0xFF/255, blue: 0x7A/255), location: 0),
        .init(color: Color(red: 0x8D/255, green: 0xFF/255, blue: 0x3A/255), location: 0.3),
        .init(color: Color(red: 0x4D/255, green: 0xF7/255, blue: 0xA8/255), location: 0.52),
        .init(color: Color(red: 0x9D/255, green: 0xFF/255, blue: 0x3C/255), location: 0.72),
        .init(color: Color(red: 0xD2/255, green: 0xFF/255, blue: 0x4A/255), location: 1),
    ])
    /// Light and dark bands that make the checks read as cloth.
    private static let folds: Gradient = {
        let light = Color(red: 0xC9/255, green: 0xFF/255, blue: 0x6B/255)
        return Gradient(stops: [
            .init(color: light.opacity(0), location: 0),
            .init(color: light.opacity(0.16), location: 0.16),
            .init(color: light.opacity(0), location: 0.34),
            .init(color: .black.opacity(0.3), location: 0.52),
            .init(color: light.opacity(0), location: 0.68),
            .init(color: light.opacity(0.16), location: 0.84),
            .init(color: light.opacity(0), location: 1),
        ])
    }()
}

#Preview {
    HStack(spacing: 16) {
        ForEach(["2026-12-24", "2027-01-03", "2027-02-07", "2027-04-19"], id: \.self) { date in
            if let c = RaceCountdown(raceName: "Race", raceDate: date, startDate: "2026-11-12", planWeek: nil,
                                     planWeeks: nil, windowWeeks: 2, today: "2026-12-24") {
                RaceRing(countdown: c)
            }
        }
    }
    .padding(40).background(RB.bg)
}
