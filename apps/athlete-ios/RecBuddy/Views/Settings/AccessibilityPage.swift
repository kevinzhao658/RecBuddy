import SwiftUI

struct AccessibilityPage: View {
    @AppStorage(TextSizeChoice.storageKey) private var textSize = TextSizeChoice.system
    @AppStorage(HighContrast.storageKey) private var highContrast = false
    @AppStorage(LessMotion.storageKey) private var lessMotion = false

    var body: some View {
        SettingsPageScaffold(title: "Accessibility", spacing: 28) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Text size").foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                ForEach(TextSizeChoice.allCases, id: \.self) { choice in
                    Button { textSize = choice } label: {
                        HStack {
                            Text(choice.title).foregroundStyle(.white.opacity(0.9))
                            Spacer()
                            if textSize == choice {
                                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(RB.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(textSize == choice ? .isSelected : [])
                }
            }
            toggle("High contrast", "Shows solid cards on a darker background.", $highContrast)
            toggle("Less motion", "Turns off emoji rain and most animations.", $lessMotion)
            Text("RecBuddy also follows your iPhone's settings for text size, contrast, and motion.")
                .font(.footnote).foregroundStyle(RB.textMute)
        }
    }

    private func toggle(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.white)
                Text(detail).font(.footnote).foregroundStyle(RB.textMute)
            }
        }
        .toggleStyle(.switch)
        .tint(RB.accent)
    }
}
