import SwiftUI
import UIKit

/// Opens the iPhone's emoji keyboard and reports the emoji picked. Draws
/// nothing itself; put it behind the button that opens it.
struct EmojiField: UIViewRepresentable {
    @Binding var active: Bool
    let onPick: (String) -> Void

    final class Field: UITextField {
        override var textInputContextIdentifier: String? { "emoji" }
        override var textInputMode: UITextInputMode? {
            UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode
        }
        override func caretRect(for position: UITextPosition) -> CGRect { .zero }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: EmojiField
        init(_ parent: EmojiField) { self.parent = parent }

        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString text: String) -> Bool {
            if EmojiText.isEmoji(text) { parent.onPick(text); parent.active = false }
            return false
        }
        func textFieldShouldReturn(_ field: UITextField) -> Bool { parent.active = false; return false }
        func textFieldDidEndEditing(_ field: UITextField) { if parent.active { parent.active = false } }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.tintColor = .clear
        field.textColor = .clear
        field.returnKeyType = .done
        field.isAccessibilityElement = false
        field.setContentHuggingPriority(.required, for: .vertical)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        // After this update: changing focus during one is undefined.
        let active = active
        DispatchQueue.main.async {
            if active, !field.isFirstResponder { field.becomeFirstResponder() }
            if !active, field.isFirstResponder { field.resignFirstResponder() }
        }
    }
}
