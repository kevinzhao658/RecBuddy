import Foundation
import Observation
import UserNotifications

/// Notification tap routing + in-chat banner suppression. A singleton (not
/// environment) because AppDelegate — outside the SwiftUI tree — writes it.
@Observable @MainActor
final class AppRouter {
    static let shared = AppRouter()
    /// The tab on screen.
    var tab: AppTab = .calendar
    /// Goes up when the Calendar tab is tapped while it's already open: the
    /// calendar on screen returns to today.
    private(set) var todayRequests = 0
    /// A tap in the tab bar.
    func pick(_ picked: AppTab) {
        if picked == tab, picked == .calendar { todayRequests += 1 }
        tab = picked
    }
    /// Set by a notification tap; MainTabs switches to the chat tab and resets it.
    var openChat = false
    /// Set with openChat by a push tap: ChatsView opens this conversation.
    var openThreadId: String?
    /// Set by tapping a celebration: your calendar opens this workout and clears it.
    var openWorkoutId: String?
    /// The tab a tapped notification is waiting to open.
    var target: AppTab? { openWorkoutId != nil ? .calendar : openChat ? .chat : nil }

    /// Celebrations carry the workout they're about. Everything else is a message.
    func open(notification info: [AnyHashable: Any]) {
        if let workoutId = info["workout_id"] as? String {
            openWorkoutId = workoutId
        } else {
            openThreadId = info["thread_id"] as? String
            openChat = true
        }
    }

    /// Tabs showing a screen on top of their main one: a conversation in Chat,
    /// or, for a coach,
    /// someone's calendar on top of the athlete list.
    private(set) var pushedTabs: Set<AppTab> = []
    func setPushed(_ pushed: Bool, on tab: AppTab) {
        if pushed { pushedTabs.insert(tab) } else { pushedTabs.remove(tab) }
    }
    /// A conversation is open: the tab bar hides (like Messages) so it doesn't
    /// cover the composer, and swiping sideways no longer switches tabs.
    var inConversation: Bool { tab == .chat && pushedTabs.contains(.chat) }
    /// True while the chat tab is frontmost.
    var chatVisible: Bool { tab == .chat }
    /// The conversation on screen in the chat tab, if any.
    var viewingThreadId: String?
    /// "Message about this" from a workout: ChatView attaches it to the
    /// composer and clears it. Set together with openChat.
    var pendingWorkoutQuote: WorkoutQuote?

    /// Foreground banners are skipped only for the conversation on screen
    /// (realtime already paints it); every other conversation still alerts.
    func showsBanner(forThread threadId: String?) -> Bool {
        !(chatVisible && threadId != nil && threadId == viewingThreadId)
    }

    /// How a push arriving in the foreground is shown. `.list` keeps it in
    /// Notification Center, so it is still on the lock screen afterwards.
    func presentationOptions(forThread threadId: String?) -> UNNotificationPresentationOptions {
        showsBanner(forThread: threadId) ? [.banner, .list, .sound] : []
    }
}

/// A workout attached to a chat message ("Message coach about this"). Sent as a
/// text message with workout_id + payload {quote:"workout", title, date, type}.
struct WorkoutQuote: Equatable {
    let workoutId: String
    let date: String
    let type: String
    let title: String
    let athleteId: String

    /// Coaches have a team chat for each athlete, so it must be this one's.
    func belongs(inTeamChatOf athlete: String?) -> Bool { athlete == athleteId }
}
