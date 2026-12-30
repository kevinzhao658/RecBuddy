import SwiftUI

/// A short list. Each row shows the current choice and opens its own page.
struct CoachSettingsPage: View {
    let profile: Profile
    @Environment(CoachSettingsStore.self) private var store

    var body: some View {
        SettingsPageScaffold(title: "Coach settings") {
            NavigationLink { CoachProfilePage(profile: profile) } label: {
                SettingsRow(title: "Coach profile", value: profile.listedToAthletes == true ? "Listed" : "Not listed")
            }
            if store.loaded {
                NavigationLink { WorkoutEditingPage() } label: {
                    SettingsRow(title: "Workout editing", value: store.settings.athletesCanEdit ? "On" : "Off")
                }
                NavigationLink { CelebrationEmojisPage() } label: {
                    SettingsRow(title: "Celebration emojis", value: store.settings.celebrationEmojis.joined(separator: " "))
                }
                NavigationLink { RaceCountdownPage() } label: {
                    SettingsRow(title: "Race countdown", value: store.settings.windowLabel)
                }
            } else if let error = store.error {
                Text(error).font(.footnote).foregroundStyle(.red)
                Button("Try again") { Task { await store.load() } }
                    .foregroundStyle(RB.accent).padding(.vertical, 14)
            } else {
                ProgressView().tint(RB.textMute).frame(maxWidth: .infinity)
            }
        }
        .task { await store.load() }
    }
}

/// Why the last change didn't save, if it didn't.
struct CoachSettingsError: View {
    @Environment(CoachSettingsStore.self) private var store
    var body: some View {
        if let error = store.error { Text(error).font(.footnote).foregroundStyle(.red) }
    }
}
