import SwiftUI

/// The week's running against the plan, in one slim line. Weeks with cross
/// training get a Run/Cross switch; the two are never added together. The dots
/// mark a quarter, half, and three quarters of the week's miles.
struct WeeklyMileageBar: View {
    let store: PlanStore
    let unit: Unit
    /// Miles still on their way here from a workout that was just finished.
    var incoming: Double = 0
    /// They have just landed.
    var glowing = false
    @State private var showCross = false
    /// When the light that marks a full week started.
    @State private var filled: Date?
    @State private var glows: Task<QuarterLights.Drawing, Never>?
    @State private var ready = QuarterLights.Drawing()
    /// The bar waits for the burst before it starts to glow.
    @State private var charging = false
    /// Extra glow right after the burst, 0 to 1.
    @State private var surge = 0.0
    @State private var bursts = 0
    @State private var width: CGFloat = 0
    @Environment(\.displayScale) private var displayScale
    @LessMotion private var lessMotion

    private var cross: Bool { showCross && store.weekHasCrossVolume }

    var body: some View {
        let planned = store.weekPlannedRunMiles, done = max(0, store.weekDoneRunMiles - incoming)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                let complete = !cross && QuarterLights.complete(done: done, planned: planned)
                Text(complete ? "Week complete" : "Weekly mileage").font(.footnote)
                    .foregroundStyle(complete ? RB.accent : .white.opacity(0.85))
                    .contentTransition(.opacity)
                if store.weekHasCrossVolume { modeSwitch }
                Spacer()
                if !cross {
                    (Text(fmt(done)).fontWeight(glowing ? .bold : .medium)
                        + Text(planned > 0 ? " / \(fmt(planned)) \(unit.rawValue)" : " \(unit.rawValue)")
                            .foregroundColor(.white.opacity(0.75)))
                        .font(.footnote).foregroundStyle(.white)
                        .contentTransition(.numericText(value: done))
                        .accessibilityLabel(spoken(done: done, planned: planned))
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
                            charge.opacity(QuarterLights.complete(done: done, planned: planned) && !charging ? 1 : 0)
                        }
                        .scaleEffect(y: glowing ? 1.8 : 1)
                        ForEach([0.25, 0.5, 0.75], id: \.self) { quarter in
                            // Dark on the green, light on the rest.
                            Circle().fill(planned > 0 && done / planned >= quarter ? RB.bg.opacity(0.7) : .white.opacity(0.85))
                                .frame(width: 3, height: 3)
                                .position(x: proxy.size.width * quarter, y: proxy.size.height / 2)
                        }
                    }
                }
                .frame(height: 5)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .overlay { if let filled { QuarterLights(glows: ready).id(filled) } }
                .shadow(color: RB.accent.opacity(glowing ? 0.9 : 0), radius: 8)
                .milesSpot(MilesSpots.bar)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: incoming, initial: true) { before, now in
            if now > 0 {
                showCross = false
                drawLight(landing: now)
            } else if before > 0 {
                drawLight(landing: before)   // in case the week's totals weren't loaded earlier
                guard let drawing = glows else { return }
                glows = nil
                guard fills(landing: before) else { return }
                charging = true
                Task {
                    ready = await drawing.value
                    filled = .now
                    try? await Task.sleep(for: .seconds(QuarterLights.burst(width: width)))
                    bursts += 1
                    withAnimation(.easeOut(duration: 0.25)) { charging = false; surge = 1 }
                    try? await Task.sleep(for: .milliseconds(250))
                    withAnimation(.easeInOut(duration: 2)) { surge = 0 }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: bursts)
        .onChange(of: width) { drawLight(landing: incoming) }   // miles can be waiting before the bar has a size
        .task(id: filled) {
            guard filled != nil, (try? await Task.sleep(for: .seconds(QuarterLights.seconds))) != nil else { return }
            filled = nil
            ready = QuarterLights.Drawing()
        }
    }

    /// When the miles on their way will fill the week, its light is drawn while they fly.
    private func drawLight(landing miles: Double) {
        guard glows == nil, !lessMotion, width > 0, fills(landing: miles) else { return }
        glows = Task { [width, displayScale] in await QuarterLights.draw(width: width, scale: displayScale) }
    }

    private func fills(landing miles: Double) -> Bool {
        QuarterLights.plays(landing: miles, done: store.weekDoneRunMiles, planned: store.weekPlannedRunMiles)
    }

    /// A full week's bar stays lit: a bright line inside it, and a soft glow around it.
    private var charge: some View {
        ZStack {
            Capsule().fill(RB.accent)
                .shadow(color: RB.accent.opacity(0.55), radius: 5)
                .shadow(color: RB.accent.opacity(0.3), radius: 13)
            Capsule().fill(RB.accent)
                .shadow(color: RB.accent.opacity(0.8), radius: 7)
                .shadow(color: RB.accent.opacity(0.45), radius: 16)
                .opacity(surge)
            Capsule().fill(LinearGradient(colors: [.white.opacity(0.15), .white.opacity(0.75), .white.opacity(0.15)],
                                          startPoint: .top, endPoint: .bottom))
                .opacity(0.55 + 0.45 * surge)
        }
    }

    private func spoken(done: Double, planned: Double) -> String {
        planned > 0 ? "\(fmt(done)) of \(fmt(planned)) \(unit.rawValue)" : "\(fmt(done)) \(unit.rawValue)"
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
