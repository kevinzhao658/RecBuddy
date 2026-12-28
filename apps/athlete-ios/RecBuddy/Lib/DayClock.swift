import UIKit

/// Today, for screens that stay open overnight. Reading `today` in a view's
/// body redraws it when the day changes.
@MainActor @Observable
final class DayClock {
    static let shared = DayClock(today: Week.todayISO(), watching: true)
    private(set) var today: String

    init(today: String, watching: Bool = false) {
        self.today = today
        guard watching else { return }
        // Midnight and time zone changes, sent on wake if the phone was asleep.
        for name in [Notification.Name.NSCalendarDayChanged, UIApplication.significantTimeChangeNotification,
                     UIApplication.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick(to: Week.todayISO()) }
            }
        }
    }

    func tick(to day: String) { if day != today { today = day } }
}
