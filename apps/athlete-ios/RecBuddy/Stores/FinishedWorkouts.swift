import Foundation
import Observation

/// Your workouts that were just finished, by you or by a sync, and whose
/// animation hasn't played yet. Kept on the phone, so a run that syncs while
/// the app is closed still plays the next time you see your calendar.
@Observable @MainActor
final class FinishedWorkouts {
    static let shared = FinishedWorkouts()
    private static let key = "finishedWorkouts"
    private let defaults: UserDefaults
    private(set) var ids: Set<String>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    func add(_ id: String) { set(ids.union([id])) }
    func remove(_ done: Set<String>) { set(ids.subtracting(done)) }
    /// Drops the ones that are no longer worth showing, such as yesterday's.
    func keep(only wanted: Set<String>) { set(ids.intersection(wanted)) }

    private func set(_ new: Set<String>) {
        guard new != ids else { return }
        ids = new
        defaults.set(Array(new), forKey: Self.key)
    }
}
