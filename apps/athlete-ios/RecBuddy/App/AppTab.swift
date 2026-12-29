/// The app's main screens, in tab bar order. Always named, never numbered, so
/// adding a tab can't send a notification to the wrong one.
enum AppTab: CaseIterable, Hashable {
    /// Your calendar. For a coach it opens on the list of their athletes.
    case calendar
    case chat

    /// Where the app opens. A tapped notification wins over the usual tab.
    static func landing(target: AppTab?) -> AppTab { target ?? .calendar }

    var label: String {
        switch self {
        case .calendar: "Training Plans"
        case .chat: "Chat"
        }
    }

    var icon: String {
        switch self {
        case .calendar: "calendar"
        case .chat: "bubble.left"
        }
    }
}
