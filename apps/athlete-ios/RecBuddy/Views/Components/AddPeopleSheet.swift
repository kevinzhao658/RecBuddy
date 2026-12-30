import SwiftUI

/// Everything behind the add-person icon. A coach gets two tabs: their own
/// calendar opens on Find coaches, and everywhere else on Add an athlete.
/// Everyone else gets Find coaches on its own.
struct AddPeopleSheet: View {
    enum Tab: String, Identifiable, CaseIterable {
        case athlete = "Add an athlete", coaches = "Find coaches"
        var id: String { rawValue }
    }

    let isCoach: Bool
    /// Set for someone who doesn't coach yet. Called as this closes.
    var onStartCoaching: (() -> Void)?
    /// They joined a coach with a code.
    let onJoined: () async -> Void
    @State private var tab: Tab
    @Environment(\.dismiss) private var dismiss

    init(isCoach: Bool, opening: Tab, onStartCoaching: (() -> Void)? = nil, onJoined: @escaping () async -> Void) {
        self.isCoach = isCoach; self.onStartCoaching = onStartCoaching; self.onJoined = onJoined
        _tab = State(initialValue: isCoach ? opening : .coaches)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isCoach {
                    Picker("Add people", selection: $tab) {
                        ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20).padding(.top, 12)
                }
                switch tab {
                case .athlete: InviteAthletePage()
                case .coaches: FindCoachesPage(onStartCoaching: onStartCoaching, onAdded: onJoined)
                }
            }
            .background(SceneBackground())
            .navigationTitle(isCoach ? "Add people" : "Find coaches")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(RB.accent)
                }
            }
        }
        .presentationDetents([.large])
    }
}
