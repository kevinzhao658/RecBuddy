import SwiftUI

/// One wheel of whole numbers.
private struct DialColumn: View {
    let label: String
    let values: [Int]
    let loops: Bool
    let text: (Int) -> String
    @Binding var value: Int
    @State private var row: Int

    init(_ label: String, _ values: ClosedRange<Int>, value: Binding<Int>, loops: Bool = false,
         text: @escaping (Int) -> String = { String($0) }) {
        self.label = label; self.values = Array(values); self.loops = loops; self.text = text
        _value = value
        let index = value.wrappedValue - values.lowerBound
        _row = State(initialValue: loops ? DialMath.loopStart(value: index, count: values.count) : index)
    }

    var body: some View {
        Picker(label, selection: $row) {
            ForEach(0..<(loops ? values.count * DialMath.loops : values.count), id: \.self) { i in
                Text(text(values[i % values.count])).foregroundStyle(.white).tag(i)
            }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: 110)
        .clipped()
        .accessibilityLabel(label)
        // Only a turn of the dial writes, so opening one never rounds a value.
        .onChange(of: row) { _, new in
            value = values[new % values.count]
            if loops { row = DialMath.loopStart(value: new % values.count, count: values.count) }
        }
    }
}

/// The small sheet each dial sits in.
private struct DialSheet<Content: View>: View {
    let title: String
    var onClear: (() -> Void)?
    var onDone: () -> Void = {}
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let onClear {
                    Button("Clear") { onClear(); dismiss() }.foregroundStyle(RB.textMute)
                }
                Spacer()
                Button("Done") { onDone(); dismiss() }.fontWeight(.semibold).foregroundStyle(RB.accent)
            }
            .overlay { Text(title).font(.headline).foregroundStyle(.white).accessibilityAddTraits(.isHeader) }
            .padding(.horizontal, 20).padding(.top, 20)
            HStack(spacing: 6) { content }
                .font(.title3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // wheels don't grow their rows
        .background(RB.surface.ignoresSafeArea())
        .presentationDetents([.height(310)])
        .presentationDragIndicator(.visible)
    }
}

private struct DialMark: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).foregroundStyle(RB.textMute).accessibilityHidden(true) }
}

struct DistanceDial: View {
    @Binding var miles: Double?
    let unit: Unit
    @State private var whole: Int
    @State private var tenth: Int
    private let top: Int

    init(miles: Binding<Double?>, unit: Unit) {
        _miles = miles; self.unit = unit
        let now = DialMath.split(Units.fromMiles(miles.wrappedValue ?? 0, unit))
        _whole = State(initialValue: now.whole); _tenth = State(initialValue: now.tenth)
        top = max(100, now.whole)
    }

    var body: some View {
        DialSheet(title: "Distance", onClear: miles == nil ? nil : { miles = nil }) {
            DialColumn(unit == .mi ? "Miles" : "Kilometers", 0...top, value: $whole)
            DialMark(".")
            DialColumn("Tenths", 0...9, value: $tenth, loops: true)
            DialMark(unit.rawValue)
        }
        .onChange(of: [whole, tenth]) {
            miles = DialMath.miles(fromDial: DialMath.join(whole: whole, tenth: tenth), unit: unit)
        }
    }
}

struct PaceDial: View {
    @Binding var secondsPerMile: Int?
    let unit: Unit
    @State private var minute: Int
    @State private var second: Int
    private let minutes: ClosedRange<Int>

    init(secondsPerMile: Binding<Int?>, unit: Unit) {
        _secondsPerMile = secondsPerMile; self.unit = unit
        let now = secondsPerMile.wrappedValue.map { DialMath.dialPace(perMile: $0, unit: unit) }
        let start = now ?? (unit == .mi ? 9 * 60 : 5 * 60 + 30)
        _minute = State(initialValue: start / 60); _second = State(initialValue: start % 60)
        minutes = DialMath.paceMinutes(unit: unit, current: now)
    }

    var body: some View {
        DialSheet(title: "Pace", onClear: secondsPerMile == nil ? nil : { secondsPerMile = nil },
                  // Done on an untouched new dial means "yes, the pace shown".
                  onDone: { if secondsPerMile == nil { write() } }) {
            DialColumn("Minutes", minutes, value: $minute)
            DialMark(":")
            DialColumn("Seconds", 0...59, value: $second, loops: true, text: { String(format: "%02d", $0) })
            DialMark("/\(unit.rawValue)")
        }
        .onChange(of: [minute, second]) { write() }
    }

    private func write() { secondsPerMile = DialMath.perMile(fromDial: minute * 60 + second, unit: unit) }
}

struct TimeDial: View {
    /// What the form shows, which can be an estimate; only a turn writes it.
    let shown: Int?
    let onChange: (Int?) -> Void
    @State private var hour: Int
    @State private var minute: Int

    init(shown: Int?, onChange: @escaping (Int?) -> Void) {
        self.shown = shown; self.onChange = onChange
        _hour = State(initialValue: (shown ?? 0) / 60); _minute = State(initialValue: (shown ?? 0) % 60)
    }

    var body: some View {
        DialSheet(title: "Time", onClear: shown == nil ? nil : { onChange(nil) }) {
            DialColumn("Hours", 0...max(12, (shown ?? 0) / 60), value: $hour)
            DialMark("h")
            DialColumn("Minutes", 0...59, value: $minute, loops: true, text: { String(format: "%02d", $0) })
            DialMark("m")
        }
        .onChange(of: [hour, minute]) { onChange(hour * 60 + minute) }
    }
}

struct TypeDial: View {
    @Binding var type: String
    /// A race isn't a type you can pick, but a workout that already is one can stay one.
    private let options: [String]

    init(type: Binding<String>) {
        _type = type
        let now = type.wrappedValue
        options = WorkoutDraft.types.contains(now) ? WorkoutDraft.types : [now] + WorkoutDraft.types
    }

    var body: some View {
        DialSheet(title: "Type") {
            Picker("Type", selection: $type) {
                ForEach(options, id: \.self) { t in
                    HStack(spacing: 10) {
                        TypeBadge(type: t)
                        Text(TypeBadge.name(for: t)).foregroundStyle(.white)
                    }
                    .tag(t)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(TypeBadge.name(for: t))
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
        }
    }
}
