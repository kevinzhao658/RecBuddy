import SwiftUI

/// Detail for an off-plan extra run/ride/swim: shows the logged values, allows
/// the same edits as a logged run (distance + elapsed time; pace re-derives
/// for runs), and delete. Deleting also excludes the source id so sync never
/// re-imports the same activity.
struct ExtraActivitySheet: View {
    let actual: WorkoutActual
    let store: PlanStore
    let unit: Unit
    @Environment(HealthSyncService.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var entry: LogEntry
    @State private var busy = false
    @State private var confirmDelete = false
    @State private var error: String?

    init(actual: WorkoutActual, store: PlanStore, unit: Unit) {
        self.actual = actual
        self.store = store
        self.unit = unit
        _entry = State(initialValue: LogEntry(activity: actual.declaredActivity, miles: actual.dist,
                                              seconds: Pace.timeToSeconds(actual.time), watts: actual.avgWatts))
    }

    private var canSave: Bool { entry.savedMiles != nil && (entry.seconds ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            ZStack {
                SceneBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 10) {
                            Image(systemName: actual.activitySymbol).foregroundStyle(RB.accent)
                            Text(actual.extraTitle)
                                .font(.title3.weight(.bold)).foregroundStyle(.white)
                            Spacer()
                            Text("from Health").font(.caption).foregroundStyle(RB.textFaint)
                        }
                        if let ts = actual.recordedAt, let day = Week.localDay(fromTimestamp: ts) {
                            Text(Week.fmtDayDate(day)).font(.caption).foregroundStyle(RB.textMute)
                        }
                        ActivityFields(entry: $entry, unit: unit, timed: true).disabled(!store.isOwn)
                        if let hr = actual.hr {
                            VStack(alignment: .leading, spacing: 8) {
                                RBLabel("Avg heart rate")
                                Text("\(hr) bpm").font(.body.weight(.semibold)).foregroundStyle(.white)
                            }
                        }
                        if let error { Text(error).font(.footnote).foregroundStyle(.red) }

                        // Only the athlete changes their own runs.
                        if store.isOwn {
                            Button(busy ? "Saving…" : "Save changes") { Task { await save() } }
                                .buttonStyle(VoltButtonStyle())
                                .disabled(busy || !canSave)

                            Button("Delete activity") { confirmDelete = true }
                                .font(.footnote.weight(.semibold)).foregroundStyle(.red)
                                .frame(maxWidth: .infinity)
                                .disabled(busy)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Extra activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
            .alert("Delete this activity?", isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) { Task { await remove() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You can't undo this.")
            }
        }
    }

    private func save() async {
        guard canSave, let miles = entry.savedMiles, let seconds = entry.seconds else { return }
        busy = true; error = nil; defer { busy = false }
        let pace = entry.paced ? Pace.derive(miles: miles, totalSeconds: seconds) : nil
        do {
            try await store.updateRun(actualId: actual.id, dist: miles,
                                      time: Pace.timeString(fromSeconds: seconds), pace: pace,
                                      hr: actual.hr, feel: actual.feel, note: actual.note)
            dismiss()
        } catch { self.error = "Couldn't save — try again." }
    }

    private func remove() async {
        busy = true; error = nil; defer { busy = false }
        do {
            if let sid = actual.sourceId { health.exclude(sourceId: sid) } // never re-import
            try await store.deleteActual(id: actual.id)
            dismiss()
        } catch { self.error = "Couldn't delete — try again." }
    }
}
