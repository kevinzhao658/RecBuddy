import SwiftUI

/// Add or edit a planned workout. The same screen for athletes and coaches.
struct WorkoutFormView: View {
    @State var form: WorkoutForm
    /// Runs after a save or delete, with the days it touched.
    let onDone: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("unit") private var unitRaw = "mi"
    private var unit: Unit { Unit(rawValue: unitRaw) ?? .mi }

    private enum Dial: String, Identifiable { case type, days, distance, pace, time; var id: String { rawValue } }
    @State private var dial: Dial?
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) { typeBox; titleBox }.fixedSize(horizontal: false, vertical: true)
                    field("Days", DialMath.daysText(form.draft.days), opens: .days)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { metrics }
                        VStack(spacing: 10) { metrics }
                    }
                    section("Structure") { steps }
                    section("Note") { note }
                    if let error = form.error {
                        Text(error).font(.footnote).foregroundStyle(.red).padding(.top, 6)
                    }
                    if form.editing != nil {
                        Button("Delete workout", role: .destructive) { confirmDelete = true }
                            .font(.body.weight(.semibold)).foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 44).padding(.top, 14)
                    }
                }
                .padding(16)
                .disabled(form.busy)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(SceneBackground())
            .navigationTitle(form.editing == nil ? "New workout" : "Edit workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { if form.isChanged { confirmDiscard = true } else { dismiss() } }
                        .foregroundStyle(RB.textMute)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(form.saveLabel) { Task { if await form.save() { finish() } } }
                        .fontWeight(.semibold).foregroundStyle(RB.accent).disabled(form.busy)
                }
            }
        }
        .interactiveDismissDisabled(form.isChanged || form.busy)
        .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) { Task { if await form.delete() { finish() } } }
        } message: {
            Text("You can't undo this.")
        }
        .sheet(item: $dial) { dial in
            switch dial {
            case .type: TypeDial(type: Binding(get: { form.draft.type }, set: { form.draft.setType($0) }))
            case .days: DayPickerSheet(draft: $form.draft, athleteId: form.athleteId)
            case .distance: DistanceDial(miles: Binding(get: { form.draft.miles }, set: { form.draft.setMiles($0) }), unit: unit)
            case .pace: PaceDial(secondsPerMile: Binding(get: { form.draft.paceSeconds }, set: { form.draft.setPace($0) }), unit: unit)
            case .time: TimeDial(shown: form.draft.shownMinutes) { form.draft.setMinutes($0) }
            }
        }
    }

    private func finish() {
        onDone(form.draft.days)
        dismiss()
    }

    private func open(_ d: Dial) { titleFocused = false; dial = d }

    // MARK: - Fields

    private var typeBox: some View {
        Button { open(.type) } label: {
            VStack(spacing: 6) {
                Text("Type").font(.caption).foregroundStyle(RB.textMute)
                TypeBadge(type: form.draft.type).font(.title3).frame(maxHeight: .infinity)
            }
            .padding(.vertical, 10).padding(.horizontal, 14)
            .frame(maxHeight: .infinity)
            .modifier(FieldBox())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Type")
        .accessibilityValue(TypeBadge.name(for: form.draft.type))
    }

    private var titleBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Title").font(.caption).foregroundStyle(RB.textMute).accessibilityHidden(true)
            let title = Binding(get: { form.draft.title }, set: { form.draft.setTitle($0) })
            TextField("", text: title,
                      prompt: Text(WorkoutDraft.defaultTitle(form.draft.type)).foregroundStyle(RB.textFaint))
                .limit(title, to: TextLimit.workoutTitle)
                .font(.body.weight(.semibold)).foregroundStyle(.white)
                .focused($titleFocused).submitLabel(.done)
                .accessibilityLabel("Title")
        }
        .padding(.vertical, 10).padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FieldBox())
        .onTapGesture { titleFocused = true }
        .onChange(of: titleFocused) { _, focused in
            if !focused, form.draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                form.draft.setTitle(WorkoutDraft.defaultTitle(form.draft.type))
            }
        }
    }

    @ViewBuilder private var metrics: some View {
        if form.draft.hasDistance {
            field("Distance", form.draft.miles.map { "\(Units.fmtDist($0, unit)) \(unit.rawValue)" }, opens: .distance)
            field("Pace", form.draft.paceSeconds.map { Units.fmtPace(Pace.fromSeconds($0), unit) }, opens: .pace)
        }
        field("Time", form.draft.shownMinutes.map(DialMath.timeText), opens: .time)
    }

    private func field(_ label: String, _ value: String?, opens d: Dial) -> some View {
        Button { open(d) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.caption).foregroundStyle(RB.textMute)
                Text(value ?? "None").font(.body.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(value == nil ? RB.textFaint : .white).lineLimit(1)
            }
            .padding(.vertical, 10).padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(FieldBox())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value ?? "None")
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(RB.textMute).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.top, 14)
    }

    private var note: some View {
        TextField("", text: $form.draft.note, prompt: Text("Optional").foregroundStyle(RB.textFaint), axis: .vertical)
            .limit($form.draft.note, to: TextLimit.note)
            .lineLimit(3...8).foregroundStyle(.white)
            .padding(14).modifier(FieldBox())
            .accessibilityLabel("Note")
    }

    // MARK: - Steps

    private var steps: some View {
        VStack(spacing: 8) {
            ForEach(form.draft.steps.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    VStack(spacing: 8) {
                        TextField("", text: step(i, 0), prompt: Text("Step, such as Warm-up").foregroundStyle(RB.textFaint))
                            .limit(step(i, 0), to: TextLimit.stepName)
                            .font(.body.weight(.semibold)).accessibilityLabel("Step \(i + 1) name")
                        TextField("", text: step(i, 1), prompt: Text("Details, such as 2 mi easy").foregroundStyle(RB.textFaint))
                            .limit(step(i, 1), to: TextLimit.stepDetail)
                            .font(.subheadline).accessibilityLabel("Step \(i + 1) details")
                    }
                    .foregroundStyle(.white)
                    Menu {
                        if i > 0 { Button("Move up") { form.draft.steps.swapAt(i, i - 1) } }
                        if i < form.draft.steps.count - 1 { Button("Move down") { form.draft.steps.swapAt(i, i + 1) } }
                        Button("Remove", role: .destructive) { form.draft.steps.remove(at: i) }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(RB.textMute)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Step \(i + 1) options")
                }
                .padding(.leading, 14).padding(.vertical, 10)
                .modifier(FieldBox())
            }
            Button { form.draft.steps.append(["", ""]) } label: { DashedAdd("Add step") }.buttonStyle(.plain)
        }
    }

    /// Bounds-checked: a removed row can still ask for its text once more.
    private func step(_ i: Int, _ part: Int) -> Binding<String> {
        Binding {
            guard form.draft.steps.indices.contains(i), form.draft.steps[i].indices.contains(part) else { return "" }
            return form.draft.steps[i][part]
        } set: { new in
            guard form.draft.steps.indices.contains(i) else { return }
            while form.draft.steps[i].count <= part { form.draft.steps[i].append("") }
            form.draft.steps[i][part] = new
        }
    }
}

private struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .glassCard(radius: 12)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// A full-width dashed "add" row.
struct DashedAdd: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Label(title, systemImage: "plus")
            .font(.subheadline.weight(.semibold)).foregroundStyle(RB.accent)
            .frame(maxWidth: .infinity, minHeight: 48)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(RB.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
            .contentShape(Rectangle())
    }
}
