import Foundation
import Supabase

/// What someone is filling in on the Add or Edit workout screen, and the rules
/// that go with it. Same rules as the website's WorkoutFields.
struct WorkoutDraft: Equatable {
    static let types = ["easy", "long", "speed", "tempo", "recovery", "cross", "rest", "other"]
    static let maxDays = 62   // save_workout's limit

    private(set) var type: String
    private(set) var title: String
    private(set) var days: Set<String>
    /// Always miles and seconds per mile; the dials convert.
    private(set) var miles: Double?
    private(set) var paceSeconds: Int?
    private(set) var minutes: Int?
    var note: String
    /// [label, detail] pairs.
    var steps: [[String]]
    /// The website's older duration field. Not shown, never lost.
    private let dur: Int?
    /// A stored pace that isn't "M:SS/mi", kept until someone sets a new one.
    private var unreadablePace: String?

    private enum Metric { case miles, pace, minutes }
    /// The two most recently set of distance, pace, and time; they decide the third.
    private var touched: [Metric] = []

    init(newOn day: String) {
        type = "easy"; title = Self.defaultTitle("easy"); days = [day]
        note = ""; steps = []; dur = nil
    }

    init(editing w: Workout) {
        type = w.type; title = w.title; days = [w.date]
        miles = w.dist; paceSeconds = Pace.toSeconds(w.pace); minutes = w.estMinutes
        note = w.note ?? ""; steps = w.sets; dur = w.dur
        unreadablePace = paceSeconds == nil ? w.pace : nil
        touched = [miles == nil ? nil : .miles, paceSeconds == nil ? nil : .pace].compactMap { $0 }
    }

    // MARK: - Type and title

    static func defaultTitle(_ type: String) -> String {
        switch type {
        case "easy": "Easy Run"
        case "long": "Long Run"
        case "speed": "Intervals"
        case "tempo": "Tempo Run"
        case "recovery": "Recovery Run"
        case "cross": "Cross Training"
        case "rest": "Rest Day"
        case "race": "Race"
        default: "Other"
        }
    }

    /// The title follows the type, unless someone wrote their own.
    mutating func setType(_ new: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == Self.defaultTitle(type) { title = Self.defaultTitle(new) }
        type = new
    }

    mutating func setTitle(_ new: String) { title = new }

    /// Cross and other are planned by time only.
    var hasDistance: Bool { type != "cross" && type != "other" }

    // MARK: - Distance, pace, and time

    mutating func setMiles(_ new: Double?) { miles = new.flatMap { $0 > 0 ? $0 : nil }; solve(after: .miles) }
    mutating func setPace(_ new: Int?) { paceSeconds = new.flatMap { $0 > 0 ? $0 : nil }; unreadablePace = nil; solve(after: .pace) }
    mutating func setMinutes(_ new: Int?) { minutes = new.flatMap { $0 > 0 ? $0 : nil }; solve(after: .minutes) }

    private mutating func solve(after metric: Metric) {
        guard hasDistance else { return }
        touched = Array(([metric] + touched.filter { $0 != metric }).prefix(2))
        guard touched.count == 2 else { return }
        if !touched.contains(.minutes) {
            if let miles, let paceSeconds { minutes = Int((miles * Double(paceSeconds) / 60).rounded()) }
        } else if !touched.contains(.pace) {
            if let miles, let minutes { paceSeconds = Int((Double(minutes * 60) / miles).rounded()); unreadablePace = nil }
        } else if let minutes, let paceSeconds {
            miles = (Double(minutes * 60) / Double(paceSeconds) * 100).rounded() / 100
        }
    }

    /// The time to show: what was set, or an estimate from distance and pace.
    var shownMinutes: Int? {
        let m = EstMinutes.compute(type: type, estMinutes: minutes, dist: hasDistance ? miles : nil,
                                   pace: hasDistance ? paceText : nil, dur: dur)
        return m > 0 ? m : nil
    }

    private var paceText: String? { paceSeconds.map(Pace.fromSeconds) ?? unreadablePace }

    // MARK: - Days

    mutating func toggleDay(_ day: String) {
        if days.contains(day) {
            if days.count > 1 { days.remove(day) }
        } else if days.count < Self.maxDays {
            days.insert(day)
        }
    }

    // MARK: - Saving

    /// `p_fields` for save_workout.
    var fields: [String: AnyJSON] {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let kept = steps.filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
        return [
            "type": .string(type),
            "title": .string(t.isEmpty ? Self.defaultTitle(type) : t),
            "dist": hasDistance ? miles.map { .double($0) } ?? .null : .null,
            "pace": hasDistance ? paceText.map { .string($0) } ?? .null : .null,
            "est_minutes": minutes.map { .integer($0) } ?? .null,
            "dur": dur.map { .integer($0) } ?? .null,
            "note": n.isEmpty ? .null : .string(n),
            "sets": .array(kept.map { .array($0.map { .string($0) }) }),
        ]
    }
}
