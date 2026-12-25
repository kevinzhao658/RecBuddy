import SwiftUI

struct PrivacyPage: View {
    let profile: Profile

    var body: some View {
        SettingsPageScaffold(title: "Privacy", spacing: 12) {
            if profile.athleteAccess { DiscoverabilityToggle(userId: profile.id) }
            NavigationLink { BlockedPeoplePage() } label: { SettingsRow(title: "Blocked people") }
        }
    }
}
