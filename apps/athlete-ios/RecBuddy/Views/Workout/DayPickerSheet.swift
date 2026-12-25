import SwiftUI

/// The app's month view, with any number of days selected.
struct DayPickerSheet: View {
    @Binding var draft: WorkoutDraft
    @Environment(\.dismiss) private var dismiss
    /// Its own store: the calendar behind this sheet keeps the month it shows.
    @State private var store: PlanStore
    @State private var anchor: String

    init(draft: Binding<WorkoutDraft>, athleteId: String) {
        _draft = draft
        _store = State(initialValue: PlanStore(athleteId: athleteId))
        _anchor = State(initialValue: draft.wrappedValue.days.min() ?? Week.todayISO())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    MonthGridView(anchor: $anchor, workouts: store.monthWorkouts, fillsSelection: true,
                                  isSelected: { draft.days.contains($0) }, onPick: { draft.toggleDay($0) })
                    TypeLegend()
                    if draft.days.count >= WorkoutDraft.maxDays {
                        Text("You can choose up to \(WorkoutDraft.maxDays) days at once.")
                            .font(.footnote).foregroundStyle(RB.textMute)
                    }
                }
                .padding(16)
            }
            .background(RB.bg.ignoresSafeArea())
            .navigationTitle(draft.days.count == 1 ? "1 day" : "\(draft.days.count) days")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
        }
        .task(id: anchor) { await store.loadMonth(anchor: anchor) }
        .presentationDetents([.large])
    }
}
