import SwiftUI

struct HelpPage: View {
    var body: some View {
        SettingsPageScaffold(title: "Help and legal") {
            Link(destination: URL(string: "mailto:support@recbuddy.app")!) {
                SettingsRow(title: "Contact support", value: "support@recbuddy.app")
            }
            NavigationLink { TermsView() } label: { SettingsRow(title: "Terms & Conditions") }
            Link(destination: URL(string: "https://recbuddy.app/privacy")!) { SettingsRow(title: "Privacy Policy") }
        }
    }
}
