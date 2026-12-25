/// The app's main screens, in tab bar order. Always named, never numbered, so
/// adding a tab can't send a notification to the wrong one.
enum AppTab: Hashable {
    case calendar, athletes, chat

    static func available(isCoach: Bool) -> [AppTab] {
        isCoach ? [.calendar, .athletes, .chat] : [.calendar, .chat]
    }

    /// Where the app opens. A tapped notification wins over the usual tab.
    static func landing(isCoach: Bool, hasTarget: Bool) -> AppTab {
        if hasTarget { return .chat }
        return isCoach ? .athletes : .calendar
    }

    /// The tab `step` places over, or nil past either end.
    func neighbor(_ step: Int, in tabs: [AppTab]) -> AppTab? {
        guard let i = tabs.firstIndex(of: self), tabs.indices.contains(i + step) else { return nil }
        return tabs[i + step]
    }

    var label: String {
        switch self {
        case .calendar: "Calendar"
        case .athletes: "Athletes"
        case .chat: "Chat"
        }
    }

    var icon: String {
        switch self {
        case .calendar: "calendar"
        case .athletes: "person.2"
        case .chat: "bubble.left"
        }
    }
}
