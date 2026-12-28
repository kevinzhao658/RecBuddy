import SwiftUI

struct WorkoutEditingPage: View {
    @Environment(CoachSettingsStore.self) private var store

    var body: some View {
        SettingsPageScaffold(title: "Workout editing", spacing: 10) {
            Toggle("Athletes can edit my workouts", isOn: Binding(
                get: { store.settings.athletesCanEdit },
                set: { on in Task { await store.update { $0.athletesCanEdit = on } } }))
            .tint(RB.accent).foregroundStyle(.white)
            .disabled(store.saving)
            Text("Turn this on to let your athletes change, move, or delete the workouts you plan for them.")
                .font(.footnote).foregroundStyle(RB.textMute)
            CoachSettingsError()
        }
    }
}
