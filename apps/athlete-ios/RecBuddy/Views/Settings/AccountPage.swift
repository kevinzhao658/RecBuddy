import SwiftUI

struct AccountPage: View {
    let profile: Profile

    var body: some View {
        SettingsPageScaffold(title: "Account") {
            NavigationLink { EmailSettingsView(profile: profile) } label: {
                SettingsRow(title: "Email", value: profile.email)
            }
            NavigationLink { SignInMethodsView(profile: profile) } label: { SettingsRow(title: "Sign-in methods") }
            NavigationLink { DeleteAccountView() } label: {
                Text("Delete account").foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
            }
        }
    }
}
