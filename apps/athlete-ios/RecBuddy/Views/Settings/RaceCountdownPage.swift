import SwiftUI

struct RaceCountdownPage: View {
    @Environment(CoachSettingsStore.self) private var store
    private let choices: [Int?] = [1, 2, 3, 4, nil]

    var body: some View {
        SettingsPageScaffold(title: "Race countdown") {
            Text("Choose when the countdown turns green.")
                .font(.footnote).foregroundStyle(RB.textMute).padding(.bottom, 8)
            ForEach(choices, id: \.self) { weeks in
                let selected = store.settings.raceWindowWeeks == weeks
                Button { Task { await store.update { $0.raceWindowWeeks = weeks } } } label: {
                    HStack {
                        Text(weeks == nil ? "Never" : "\(CoachSettings.windowLabel(weeks)) before").foregroundStyle(.white)
                        Spacer()
                        if selected {
                            Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(RB.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            .disabled(store.saving)
            CoachSettingsError()
        }
    }
}
