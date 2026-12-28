import SwiftUI

/// Text size inside RecBuddy. It can only enlarge what the iPhone is set to.
enum TextSizeChoice: String, CaseIterable {
    case system, larger, largest

    static let storageKey = "textSize"

    var title: String {
        switch self {
        case .system: "Same as iPhone"
        case .larger: "Larger"
        case .largest: "Largest"
        }
    }

    /// Nil leaves the iPhone's own size alone. Never smaller than that size.
    func size(system: UIContentSizeCategory) -> UIContentSizeCategory? {
        switch self {
        case .system: nil
        case .larger: max(system, .extraExtraLarge)
        case .largest: max(system, .accessibilityLarge)
        }
    }
}

/// True when the iPhone's Reduce Motion or RecBuddy's own "Less motion" is on.
@propertyWrapper struct LessMotion: DynamicProperty {
    static let storageKey = "lessMotion"
    @Environment(\.accessibilityReduceMotion) private var system
    @AppStorage(storageKey) private var chosen = false
    init() {}
    var wrappedValue: Bool { system || chosen }
}

/// True when the iPhone's Reduce Transparency or Increase Contrast, or RecBuddy's
/// own "High contrast", is on.
@propertyWrapper struct HighContrast: DynamicProperty {
    static let storageKey = "highContrast"
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage(storageKey) private var chosen = false
    init() {}
    var wrappedValue: Bool { solid || contrast == .increased || chosen }
}

/// Set on the whole window scene, because sheets don't inherit a size set on a view.
private struct ChosenTextSize: ViewModifier {
    @AppStorage(TextSizeChoice.storageKey) private var choice = TextSizeChoice.system

    func body(content: Content) -> some View {
        content
            .onChange(of: choice, initial: true) { apply() }
            .onReceive(NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)) { _ in apply() }
    }

    private func apply() {
        let size = choice.size(system: UIApplication.shared.preferredContentSizeCategory)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            if let size { scene.traitOverrides.preferredContentSizeCategory = size }
            else { scene.traitOverrides.remove(UITraitPreferredContentSizeCategory.self) }
        }
    }
}

extension View {
    func chosenTextSize() -> some View { modifier(ChosenTextSize()) }
}
