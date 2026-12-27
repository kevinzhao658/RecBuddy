import SwiftUI

/// The week's running against the plan, in one slim line. Weeks with cross
/// training get a Run/Cross switch; the two are never added together. The dots
/// are the plan's running total after each run day, and today's is larger: once
/// the green reaches it, you're on track.
struct WeeklyMileageBar: View {
    let store: PlanStore
    let unit: Unit
    /// Miles still on their way here from a workout that was just finished.
    var incoming: Double = 0
    /// They have just landed.
    var glowing = false
    @State private var showCross = false

    private var cross: Bool { showCross && store.weekHasCrossVolume }

    var body: some View {
        let planned = store.weekPlannedRunMiles, done = max(0, store.weekDoneRunMiles - incoming)
        let marks = MileMark.week(store.weekDates, planned: store.plannedRunMilesByDate, today: DayClock.shared.today)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Weekly mileage").font(.footnote).foregroundStyle(.white.opacity(0.85))
                if store.weekHasCrossVolume { modeSwitch }
                Spacer()
                if !cross {
                    (Text(fmt(done)).fontWeight(glowing ? .bold : .medium)
                        + Text(planned > 0 ? " / \(fmt(planned)) \(unit.rawValue)" : " \(unit.rawValue)")
                            .foregroundColor(.white.opacity(0.75)))
                        .font(.footnote).foregroundStyle(.white)
                        .contentTransition(.numericText(value: done))
                        .accessibilityLabel(spoken(done: done, planned: planned, marks: marks))
                }
            }
            .lineLimit(1).dynamicTypeSize(...DynamicTypeSize.xLarge)   // larger sizes break the words apart
            if cross { crossTotals } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.22))
                            Capsule().fill(RB.accent)
                                .frame(width: proxy.size.width * (planned > 0 ? min(done / planned, 1) : 0))
                        }
                        .scaleEffect(y: glowing ? 1.8 : 1)
                        ForEach(marks) { mark in
                            dot(mark, reached: done >= mark.miles - 0.05)
                                // The last one sits just inside the end of the bar.
                                .position(x: min(proxy.size.width * mark.miles / planned, proxy.size.width - 3), y: proxy.size.height / 2)
                        }
                    }
                }
                .frame(height: 5)
                .shadow(color: RB.accent.opacity(glowing ? 0.9 : 0), radius: 8)
                .milesSpot(MilesSpots.bar)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: incoming > 0) { _, coming in if coming { showCross = false } }
    }

    /// Dark on the green, light on the rest.
    @ViewBuilder private func dot(_ mark: MileMark, reached: Bool) -> some View {
        if mark.isToday {
            Circle().fill(reached ? RB.accent : .white).frame(width: 9, height: 9)
                .padding(2).background(RB.bg, in: Circle())
        } else {
            Circle().fill(reached ? RB.bg.opacity(0.7) : .white.opacity(0.85)).frame(width: 3, height: 3)
        }
    }

    private func spoken(done: Double, planned: Double, marks: [MileMark]) -> String {
        guard planned > 0 else { return "\(fmt(done)) \(unit.rawValue)" }
        let today = marks.first(where: \.isToday).map { ", \(fmt($0.miles)) planned by the end of today" } ?? ""
        return "\(fmt(done)) of \(fmt(planned)) \(unit.rawValue)\(today)"
    }

    private func fmt(_ miles: Double) -> String { String(format: "%.1f", Units.fromMiles(miles, unit)) }

    @ViewBuilder private var crossTotals: some View {
        let s = store.weekCrossDoneBySport
        if s.ride > 0 || s.swim > 0 || s.run > 0 {
            HStack(spacing: 16) {
                if s.ride > 0 { total("bicycle", "\(fmt(s.ride)) \(unit.rawValue)") }
                if s.swim > 0 { total("figure.pool.swim", SportMetrics.metersText(miles: s.swim)) }
                if s.run > 0 { total("figure.run", "\(fmt(s.run)) \(unit.rawValue)") }
            }
        } else {
            Text("No cross training logged yet").font(.caption).foregroundStyle(.white.opacity(0.75))
        }
    }

    private func total(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption.weight(.semibold)).foregroundStyle(RB.accent)
            Text(text).font(.footnote.weight(.bold)).foregroundStyle(.white).lineLimit(1)
        }
        .fixedSize()
    }

    private var modeSwitch: some View {
        HStack(spacing: 2) { chip("Run", isCross: false); chip("Cross", isCross: true) }
            .padding(2).background(.black.opacity(0.35), in: Capsule())
    }

    private func chip(_ label: String, isCross: Bool) -> some View {
        let on = showCross == isCross
        return Button { withAnimation(.easeInOut(duration: 0.15)) { showCross = isCross } } label: {
            Text(label).font(.caption2.weight(.semibold))
                .foregroundStyle(on ? RB.accent : .white.opacity(0.7))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(on ? RB.accent.opacity(0.14) : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) mileage")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
