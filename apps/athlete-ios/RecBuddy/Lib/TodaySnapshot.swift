import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// One day's planned workouts, as the widget shows them. Extras (activities
/// logged outside the plan) and rest are left out: it's the day's to-do list.
struct TodaySnapshot: Codable, Equatable {
    let day: String
    let entries: [Entry]

    struct Entry: Codable, Equatable, Identifiable {
        let id: String
        let title: String
        /// Distance, or time when the workout has no distance. Already in the person's unit.
        let detail: String?
        let done: Bool
    }

    /// How much of the bolt is lit, from 0 to 1. A rest day has nothing to complete.
    var progress: Double {
        entries.isEmpty ? 0 : Double(entries.filter(\.done).count) / Double(entries.count)
    }
}

/// Today and the days after it, shared with the widget through the App Group,
/// so the widget stays right for days without the app being opened.
struct WidgetPlan: Codable, Equatable {
    static let appGroup = "group.app.recbuddy.athlete"
    static let key = "widgetPlan"
    static let widgetKind = "TodayWidget"
    /// Where versions up to 1.2 kept a single day.
    private static let oldKey = "todaySnapshot"

    let days: [TodaySnapshot]

    /// Nil when the app never told us about that day, which isn't the same as rest.
    func day(_ iso: String) -> TodaySnapshot? { days.first { $0.day == iso } }

    func write() {
        guard let d = UserDefaults(suiteName: Self.appGroup),
              let data = try? JSONEncoder().encode(self) else { return }
        d.set(data, forKey: Self.key)
        d.removeObject(forKey: Self.oldKey)
        Self.reload()
    }
    static func load() -> WidgetPlan? {
        guard let d = UserDefaults(suiteName: appGroup) else { return nil }
        return decode(new: d.data(forKey: key), old: d.data(forKey: oldKey))
    }
    static func decode(new: Data?, old: Data?) -> WidgetPlan? {
        if let new { return try? JSONDecoder().decode(WidgetPlan.self, from: new) }
        return old.flatMap { try? JSONDecoder().decode(TodaySnapshot.self, from: $0) }.map { WidgetPlan(days: [$0]) }
    }
    static func clear() {
        let d = UserDefaults(suiteName: appGroup)
        d?.removeObject(forKey: key)
        d?.removeObject(forKey: oldKey)
        reload()
    }
    private static func reload() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        #endif
    }
}
