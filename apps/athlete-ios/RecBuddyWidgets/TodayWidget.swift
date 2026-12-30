import WidgetKit
import SwiftUI

@main
struct RecBuddyWidgets: WidgetBundle {
    var body: some Widget { TodayWidget() }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetPlan.widgetKind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(red: 0.04, green: 0.047, blue: 0.03) }
        }
        .configurationDisplayName("Today's Plan")
        .description("Today's workouts, crossed out as you finish them.")
        .supportedFamilies([.accessoryRectangular, .systemSmall, .systemMedium])
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    /// Nil when the app hasn't shared this day.
    let snapshot: TodaySnapshot?
}

struct TodayProvider: TimelineProvider {
    private func day(of date: Date) -> String {
        // Gregorian + POSIX, matching Week.todayISO() — a bare DateFormatter
        // honors the device calendar/locale (Japanese era years, Arabic
        // digits) and would never match the app-written snapshot day.
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: .now, snapshot: .sample) }
    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let real = WidgetPlan.load()?.day(day(of: .now))
        completion(TodayEntry(date: .now, snapshot: context.isPreview ? real ?? .sample : real))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let plan = WidgetPlan.load(), now = Date(), cal = Calendar.current
        // Now, then every midnight the app has told us about and one past it,
        // so each day's list appears without the app being opened.
        var entries = [TodayEntry(date: now, snapshot: plan?.day(day(of: now)))]
        for offset in 1...14 {
            guard entries.last?.snapshot != nil,
                  let next = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)) else { break }
            entries.append(TodayEntry(date: next, snapshot: plan?.day(day(of: next))))
        }
        completion(Timeline(entries: entries, policy: .never)) // the app reloads it
    }
}

extension TodaySnapshot {
    /// Gallery preview data.
    static let sample = TodaySnapshot(day: "2026-08-19", entries: [
        Entry(id: "1", title: "Tempo Run", type: "tempo", detail: "6 mi", done: false),
        Entry(id: "2", title: "Easy Run", type: "easy", detail: "3 mi", done: true),
    ])
}
