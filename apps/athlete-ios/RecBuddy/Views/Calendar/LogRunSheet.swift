import SwiftUI

/// The completion flow: opened by "Mark as complete" on the detail sheet.
/// Distance + AVERAGE PACE prefill from the plan, so "Save run" with no typing
/// logs the prescribed values (total time derived). Workouts with no dist/pace
/// targets (e.g. cross-training) save as a plain mark-complete. A partial
/// entry (one field, not both) disables Save. Numbers are set with the same
/// dials as planning a workout.
/// Pass `existing` to EDIT a logged run in place (fields prefill from the
/// actual, save updates the row) — no unmark-and-relog needed.
/// Pass `earlier` when the workout was logged, then marked as not done: it
/// fills in the form, so completing it again doesn't erase what was there.
struct LogRunSheet: View {
    let workout: Workout
    let store: PlanStore
    let unit: Unit
    let existing: WorkoutActual?
    @Environment(\.dismiss) private var dismiss
    /// Cross workouts say what sport it was; every other workout is a run.
    @State private var entry: LogEntry
    /// More activities on a cross day (a swim AND a ride). Each saves as its own
    /// extra beside this log. New logs only: saved ones are edited from their own cards.
    @State private var moreEntries: [LogEntry] = []
    @State private var hr: Int?
    @State private var pickingHR = false
    @State private var feel: Int?   // optional; 1=easy 3=moderate 5=hard
    @State private var note: String
    @State private var share: Bool
    @State private var busy = false
    @State private var error: String?

    init(workout: Workout, store: PlanStore, unit: Unit, existing: WorkoutActual? = nil, earlier: WorkoutActual? = nil) {
        self.workout = workout
        self.store = store
        self.unit = unit
        self.existing = existing
        let log = existing ?? earlier
        // Cross starts as a ride (the common case); editing keeps the logged sport.
        let activity = log?.declaredActivity ?? (workout.type == "cross" ? "ride" : "run")
        if let log {
            _entry = State(initialValue: LogEntry(
                activity: activity, miles: log.dist, paceSeconds: Pace.toSeconds(log.pace),
                seconds: activity == "run" ? nil : Pace.timeToSeconds(log.time), watts: log.avgWatts))
        } else {
            // The plan fills it in, so most runs are a two-tap log.
            _entry = State(initialValue: LogEntry(activity: activity, miles: workout.dist,
                                                  paceSeconds: Pace.toSeconds(workout.pace)))
        }
        _hr = State(initialValue: log?.hr)
        _feel = State(initialValue: log?.feel)
        _note = State(initialValue: log?.note ?? "")
        _share = State(initialValue: existing == nil)   // sharing an update is opt-in
    }

    /// Nothing entered: Save just marks the workout done.
    private var plainDone: Bool { entry.isEmpty && existing == nil }
    private var canSave: Bool {
        plainDone ? moreEntries.isEmpty : entry.isComplete && moreEntries.allSatisfy(\.isComplete)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                SceneBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {

                        // The sport decides whether the miles count as run or cross.
                        if workout.type == "cross" {
                            VStack(alignment: .leading, spacing: 8) {
                                RBLabel("What did you do?")
                                sportChips($entry)
                            }
                        }

                        VStack(spacing: 10) {
                            ActivityFields(entry: $entry, unit: unit)
                            DialField(label: "Avg heart rate (optional)", value: hr.map { "\($0) bpm" }) { pickingHR = true }
                        }

                        if workout.type == "cross" && existing == nil {
                            ForEach($moreEntries) { $more in moreSection($more) }
                            Button { moreEntries.append(LogEntry()) } label: { DashedAdd("Add another activity") }
                                .buttonStyle(.plain)
                        }

                        // Feel — three effort icons, optional (tap again to clear)
                        VStack(alignment: .leading, spacing: 8) {
                            RBLabel("How did it feel? (optional)")
                            HStack(spacing: 10) {
                                feelChip(label: "Easy", face: .laugh, value: 1)
                                feelChip(label: "Moderate", face: .smile, value: 3)
                                feelChip(label: "Hard", face: .frown, value: 5)
                            }
                        }

                        // Free-form comment
                        fieldGroup(label: "How did it go? (optional)") {
                            TextField("Felt strong on the second half…", text: $note, axis: .vertical)
                                .limit($note, to: TextLimit.note)
                                .lineLimit(2...4)
                                .foregroundStyle(.white)
                                .rbField()
                        }

                        // Share toggle
                        HStack {
                            Text("Share to chat")
                                .font(.subheadline)
                                .foregroundStyle(.white)
                            Spacer()
                            Toggle("", isOn: $share).labelsHidden()
                        }
                        .padding(.vertical, 4)

                        if let error {
                            Text(error)
                                .foregroundStyle(.red)
                                .font(.footnote)
                        }

                        // One Save: full log when dist+pace present (prefilled or typed);
                        // plain mark-complete when both are empty (no-target workouts).
                        Button(busy ? "Saving…" : existing != nil ? "Save changes" : "Save run") { Task { await save() } }
                            .buttonStyle(VoltButtonStyle())
                            .disabled(busy || !canSave)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 32)
                }
            }
            .sheet(isPresented: $pickingHR) {
                NumberDial("Avg heart rate", mark: "bpm", value: $hr, in: 40...220, start: 150)
            }
            .navigationTitle(existing != nil ? "Edit activity" : "Complete workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(RB.accent)
                }
            }
        }
    }

    @ViewBuilder
    private func fieldGroup<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            RBLabel(label)
            content()
        }
    }

    // Drawn line-art faces (FaceIcon) — icon-style, tintable; SF Symbols has no
    // open-mouth/frowning face so these are custom-drawn per user spec.
    private func feelChip(label: String, face: FaceIcon.Kind, value: Int) -> some View {
        let selected = feel == value
        return Button {
            feel = selected ? nil : value // tap again to clear
        } label: {
            VStack(spacing: 5) {
                FaceIcon(kind: face, size: 20)
                Text(label).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(selected ? RB.accent : RB.textMute)
            .glass(or: selected ? RB.accent.opacity(0.12) : nil, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .stroke(selected ? RB.accent : RB.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(label) effort")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// One added activity: its sport, then the same boxes.
    private func moreSection(_ more: Binding<LogEntry>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                RBLabel("Another activity")
                Spacer()
                Button {
                    moreEntries.removeAll { $0.id == more.wrappedValue.id }
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(RB.textFaint)
                        .frame(width: 44, height: 32).contentShape(Rectangle())
                }
                .accessibilityLabel("Remove activity")
            }
            sportChips(more)
            ActivityFields(entry: more, unit: unit)
        }
    }

    private func sportChips(_ entry: Binding<LogEntry>) -> some View {
        let sport = Binding(get: { entry.wrappedValue.activity }, set: { entry.wrappedValue.setActivity($0) })
        return HStack(spacing: 10) {
            activityChip(label: "Run", symbol: "figure.run", value: "run", selection: sport)
            activityChip(label: "Bike", symbol: "bicycle", value: "ride", selection: sport)
            activityChip(label: "Swim", symbol: "figure.pool.swim", value: "swim", selection: sport)
        }
    }

    /// Sport chip for cross workouts — same visual language as feelChip.
    private func activityChip(label: String, symbol: String, value: String,
                              selection: Binding<String>) -> some View {
        let selected = selection.wrappedValue == value
        return Button {
            selection.wrappedValue = value
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                Text(label).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(selected ? RB.accent : RB.textMute)
            .glass(or: selected ? RB.accent.opacity(0.12) : nil, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .stroke(selected ? RB.accent : RB.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Logged as \(label.lowercased())")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() async {
        busy = true; error = nil; defer { busy = false }
        // No-target workout, nothing entered: plain mark-complete (new logs only).
        if plainDone {
            do { try await store.setStatus(workout, to: "done"); dismiss() }
            catch { self.error = "Couldn't update — try again." }
            return
        }
        guard let miles = entry.savedMiles, let secs = entry.totalSeconds else {
            error = entry.paced ? "Choose a distance and pace." : "Choose a distance and total time."
            return
        }
        let pace = entry.pace, time = Pace.timeString(fromSeconds: secs)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if let existing {
                // Edit in place — the workout stays done, the actual row updates.
                try await store.updateRun(actualId: existing.id, dist: miles, time: time,
                                          pace: pace, hr: hr, feel: feel,
                                          note: trimmedNote.isEmpty ? nil : trimmedNote,
                                          activity: entry.activity, avgWatts: entry.savedWatts)
            } else {
                try await store.logRun(workout: workout, dist: miles, time: time,
                                       pace: pace, hr: hr, feel: feel,
                                       note: trimmedNote.isEmpty ? nil : trimmedNote,
                                       activity: entry.activity, avgWatts: entry.savedWatts)
            }
            // Added cross activities land as same-day extras beside the log.
            for e in moreEntries {
                guard let m = e.savedMiles, let secs = e.totalSeconds else { continue }
                try await store.logExtraActivity(athleteId: workout.athleteId, date: workout.date,
                                                 activity: e.activity, dist: m, time: Pace.timeString(fromSeconds: secs),
                                                 pace: e.pace, avgWatts: e.savedWatts)
            }
            if !moreEntries.isEmpty { await store.refresh() }
            if share {
                try? await ChatShare.shareRunCard(
                    athleteId: workout.athleteId, workoutId: workout.id, date: workout.date,
                    type: workout.type, title: workout.title,
                    dist: "\(Units.fmtDist(miles, .mi)) mi", pace: pace ?? "—", time: time,
                    hr: hr, note: trimmedNote.isEmpty ? nil : trimmedNote)
            }
            dismiss()
        } catch {
            self.error = "Couldn't save the run — try again."
        }
    }
}
