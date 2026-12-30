import SwiftUI

/// One calendar. The week is a row of the month: opening unrolls the other weeks
/// from around it while its icons shrink to dots, and follows the finger. Folded,
/// the weeks beside it follow a sideways finger too.
struct FoldingCalendar: View {
    let store: PlanStore
    let selected: String
    let unit: Unit
    @Binding var open: Bool
    @Binding var month: String
    let onPick: (String) -> Void
    let onToday: () -> Void
    /// Folded, a sideways swipe changes the week.
    let onStepWeek: (Int) -> Void
    /// The whole card should be on screen: it just opened, or was pushed up while folded.
    let onReveal: () -> Void
    /// 0 folded, 1 open, and anything between during a drag.
    @State private var progress: CGFloat = 0
    /// Where the current drag began, once it's clearly up or down.
    @State private var dragStart: CGFloat?
    @State private var slide = WeekSlide()
    /// The week a slide started from, while weeks are moving.
    @State private var slideOrigin: Int?
    /// A sideways drag: where the finger and the weeks were when it began.
    @State private var pull: (finger: CGFloat, x: CGFloat)?
    /// The week the last swipe landed on.
    @State private var aim: Int?
    @State private var slides = 0
    /// Just swiped. The card may have moved up from under the finger, so for a
    /// moment the space below it still changes weeks instead of tabs.
    @State private var justSwiped = false
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 46
    @LessMotion private var reduceMotion
    @HighContrast private var highContrast
    private var today: String { DayClock.shared.today }

    /// Folded, the rows always hold the selected week, even before `month` catches up.
    private var rows: [[String]] {
        let rows = CalendarFold.rows(month: month)
        return open || rows.contains { $0.contains(selected) } ? rows : CalendarFold.rows(month: selected)
    }
    private var week: Int { (Week.daysBetween(Self.firstMonday, Week.mondayOf(selected)) ?? 0) / 7 }
    private static let firstMonday = "2024-01-01"

    var body: some View {
        let rows = rows, focus = rows.firstIndex { $0.contains(selected) }
        VStack(spacing: 6) {
            heading
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["M", "T", "W", "T", "F", "S", "S"][i]).frame(maxWidth: .infinity)
                }
            }
            .font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.65))
            .accessibilityHidden(true)
            FoldLayout(progress: progress, focus: focus ?? 0, rowHeight: rowHeight) {
                ForEach(Array(rows.enumerated()), id: \.element.first) { i, row in
                    HStack(alignment: .top, spacing: 2) {
                        ForEach(row, id: \.self) { day($0, inWeek: i == focus) }
                    }
                    .opacity(i == focus ? 1 : progress)
                    .allowsHitTesting(open || i == focus)
                    .accessibilityHidden(!open && i != focus)
                    .transition(.identity)
                }
            }
            .opacity(slideOrigin == nil ? 1 : 0)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .topLeading) { if let slideOrigin { weeks(from: slideOrigin) } }
            .clipped()
            Capsule().fill(.white.opacity(0.35)).frame(width: 32, height: 4)
                .frame(maxWidth: .infinity, minHeight: 20)
                .contentShape(Rectangle())
                .onTapGesture { setOpen(!open) }
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10).padding(.top, 4)
        .glassCard()
        .contentShape(ReachBelow(points: justSwiped ? 320 : 0))
        .task(id: slides) {
            guard justSwiped, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            justSwiped = false
        }
        // Before the page's own scrolling and the swipe between tabs.
        .highPriorityGesture(DragGesture(minimumDistance: 12, coordinateSpace: .global).onChanged(drag).onEnded(settle))
        .onAppear { progress = open ? 1 : 0 }
        .onChange(of: open) { slideOrigin = nil; showSelected(); animate() }
        .onChange(of: week) { _, now in if now != aim { slideOrigin = nil } }   // it was changed another way
        .onChange(of: selected) { showSelected() }
        .accessibilityAction(named: open ? "Next month" : "Next week") { step(1) }
        .accessibilityAction(named: open ? "Previous month" : "Previous week") { step(-1) }
    }

    /// This week and the ones beside it, while they move.
    private func weeks(from origin: Int) -> some View {
        Sliding(slide: slide) {
            ZStack(alignment: .topLeading) {
                ForEach([week - 1, week, week + 1], id: \.self) { n in
                    HStack(alignment: .top, spacing: 2) {
                        ForEach(Week.weekDates(mondayIso: Week.addDays(Self.firstMonday, n * 7)), id: \.self) { day($0, inWeek: true) }
                    }
                    .frame(width: width)
                    .offset(x: CGFloat(n - origin) * width)
                    .transition(.identity)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var heading: some View {
        // Equal sides keep the title in the middle whatever is beside it.
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                if selected != today || (open && !sameMonth(today)) {
                    Button(action: onToday) {
                        Text("Today").font(.footnote.weight(.semibold)).foregroundStyle(RB.accent)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Back to today")
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if open { arrow("chevron.left", "Previous month", -1) }
            Button { setOpen(!open) } label: {
                Text(CalendarFold.heading(open: open, monday: Week.mondayOf(selected), month: month))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .layoutPriority(1)
            .accessibilityHint(open ? "Shows one week" : "Shows the whole month")
            if open { arrow("chevron.right", "Next month", 1) }
            Button { setOpen(!open) } label: {
                Image(systemName: "chevron.down").rotationEffect(.degrees(180 * progress))
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 32, height: 44).contentShape(Rectangle())
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .onTapGesture { setOpen(!open) }
    }

    private func arrow(_ icon: String, _ label: String, _ by: Int) -> some View {
        Button { step(by) } label: {
            Image(systemName: icon).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                .frame(width: 32, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func sameMonth(_ date: String) -> Bool { Week.firstOfMonth(date) == Week.firstOfMonth(month) }

    private func setOpen(_ now: Bool) {
        guard now != open else { return animate() }
        if now, !sameMonth(selected) { month = selected }
        open = now
        if now { onReveal() }
    }

    private func animate() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) { progress = open ? 1 : 0 }
    }

    /// Folded, the card must hold the selected week. Changing month here can't be seen.
    private func showSelected() {
        if !open, !rows.contains(where: { $0.contains(selected) }) { month = selected }
    }

    private func drag(_ g: DragGesture.Value) {
        let (dx, dy) = (g.translation.width, g.translation.height)
        if pull != nil { return follow(dx) }
        if dragStart == nil {
            if !open, !reduceMotion, abs(dx) > abs(dy) { return grab(dx) }
            guard abs(dy) > abs(dx), open || dy > 0 else { return }
            slideOrigin = nil
            if !open, !sameMonth(selected) { month = selected }
            dragStart = progress
        }
        guard !reduceMotion, let dragStart else { return }
        progress = min(1, max(0, dragStart + dy / (rowHeight * CGFloat(rows.count - 1))))
    }

    private func settle(_ g: DragGesture.Value) {
        let (dx, dy) = (g.translation.width, g.translation.height)
        if pull != nil { return release(flick: g.predictedEndTranslation.width - dx, speed: g.velocity.width) }
        guard dragStart != nil else {
            if let by = CalendarFold.step(sideways: dx, vertical: dy) { step(by) }
            else if !open, dy < 0 { onReveal() }
            return
        }
        dragStart = nil
        let travelled = reduceMotion ? dy / (rowHeight * CGFloat(rows.count - 1)) + (open ? 1 : 0) : progress
        setOpen(CalendarFold.settlesOpen(progress: travelled, flick: g.predictedEndTranslation.height - dy, from: open))
    }

    // MARK: - Sliding between weeks

    /// Where the weeks rest when this one is in the middle.
    private var restingX: CGFloat { CGFloat((slideOrigin ?? week) - week) * width }

    private func grab(_ finger: CGFloat) {
        if slideOrigin == nil {
            slideOrigin = week
            slide.x = 0
            slide.shown = 0
        }
        slides += 1
        pull = (finger, slide.shown)
    }

    private func follow(_ finger: CGFloat) {
        guard let pull else { return }
        slide.x = min(restingX + width, max(restingX - width, pull.x + finger - pull.finger))
    }

    private func release(flick: CGFloat, speed: CGFloat) {
        pull = nil
        let by = CalendarFold.page(pulled: slide.x - restingX, flick: flick, width: width)
        let end = restingX - CGFloat(by) * width, left = end - slide.x
        aim = week + by
        if by != 0 {
            withAnimation(.smooth(duration: 0.35)) { onStepWeek(by) }
            justSwiped = true
        }
        // Carries on at the finger's speed.
        let push = abs(left) > 1 ? min(12, max(-12, speed / left)) : 0
        slides += 1
        withAnimation(.interpolatingSpring(duration: 0.36, bounce: 0, initialVelocity: push)) { slide.x = end } completion: { [slides] in
            if slides == self.slides { slideOrigin = nil }
        }
    }

    private func step(_ by: Int) {
        if open { month = Week.addMonths(Week.firstOfMonth(month), by) } else { onStepWeek(by) }
    }

    // MARK: - Days

    private func number(_ date: String) -> some View {
        Text(String(Int(date.suffix(2)) ?? 0))
            .font(.subheadline.weight(date == today || date == selected ? .bold : .medium))
            .foregroundStyle(date == today ? RB.accent : .white)
    }

    /// The same cell in both views, so the number never moves within it. In the
    /// week's row, icons and distances shrink into the dots.
    private func day(_ date: String, inWeek: Bool) -> some View {
        let isSelected = date == selected
        let planned = store.monthWorkouts[date] ?? []
        let workouts = inWeek ? store.workouts(on: date) : planned
        return Button { onPick(date) } label: {
            VStack(spacing: 4) {
                number(date)
                ZStack(alignment: .top) {
                    MonthMarks(workouts: inWeek ? workouts : planned).opacity(inWeek ? progress : 1)
                    if inWeek {
                        details(date, workouts)
                            .scaleEffect(1 - 0.65 * progress, anchor: .top)
                            .opacity(1 - progress)
                    }
                }
            }
            .padding(.vertical, 5)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)   // the row sets the height, not the fading details
            .opacity(sameMonth(date) ? 1 : 1 - 0.6 * progress)
            .background(isSelected ? Color.white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(isSelected ? 0.8 : 0), lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(([Week.fmtDayDate(date)] + MonthMarks.spoken(workouts)).joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func details(_ date: String, _ workouts: [Workout]) -> some View {
        let extras = store.standaloneByDate[date] ?? []
        let pairs = WeekStripLogic.capped(WeekStripLogic.pairs(workouts: workouts, extras: extras, unit: unit))
        return VStack(spacing: 8) {
            if WeekStripLogic.isRestOnly(workouts: workouts, extras: extras) {
                pair(TypeBadge.symbol(for: "rest"), .white.opacity(0.6), "Rest")
            }
            ForEach(Array(pairs.shown.enumerated()), id: \.offset) { _, p in
                Group {
                    switch p.icon {
                    case .type(let t): pair(TypeBadge.symbol(for: t), TypeBadge.tint(for: t), p.text)
                    case .sport(let s): pair(s == "ride" ? "bicycle" : s == "swim" ? "figure.pool.swim" : "figure.run", .green, p.text)
                    }
                }
                // Faded like a finished workout in the day above.
                .opacity(p.isDone ? (highContrast ? 0.85 : 0.45) : 1)
            }
            if pairs.overflow > 0 { Text("+\(pairs.overflow)").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.7)) }
        }
        .padding(.top, 2).padding(.bottom, 3)
        .frame(minHeight: 52, alignment: .top)
    }

    private func pair(_ icon: String, _ tint: Color, _ text: String?) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(tint).frame(height: 16)
            Text(text ?? " ").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// A touch area that reaches past the bottom of its view.
private struct ReachBelow: Shape {
    let points: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + points))
    }
}

/// Places the month's rows with FoldGeometry on every frame of the fold.
private struct FoldLayout: Layout {
    var progress: CGFloat
    let focus: Int
    let rowHeight: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private func geometry(_ rows: Subviews, width: CGFloat) -> FoldGeometry {
        let week = rows.indices.contains(focus) ? rows[focus].sizeThatFits(.init(width: width, height: nil)).height : rowHeight
        return FoldGeometry(rows: rows.count, focus: focus, rowHeight: rowHeight, weekHeight: week)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: max(0, geometry(subviews, width: width).height(at: progress)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let g = geometry(subviews, width: bounds.width)
        for (i, row) in subviews.enumerated() {
            row.place(at: CGPoint(x: bounds.minX, y: bounds.minY + g.top(of: i, at: progress)),
                      proposal: .init(width: bounds.width, height: g.height(of: i, at: progress)))
        }
    }
}
