import Foundation
import Observation

/// The signed-in coach's settings, shared by the athlete list, the calendars,
/// and the settings pages. Everyone else just has the defaults.
@MainActor @Observable final class CoachSettingsStore {
    private(set) var settings = CoachSettings.defaults
    /// False until the real values arrive, so nobody edits a guess.
    private(set) var loaded = false
    private(set) var saving = false
    private(set) var error: String?

    private let fetch: () async throws -> CoachSettings?
    private let save: (CoachSettings) async throws -> Void

    init(coachId: String,
         fetch: (() async throws -> CoachSettings?)? = nil,
         save: ((CoachSettings) async throws -> Void)? = nil) {
        self.fetch = fetch ?? { try await CoachSettingsAPI.fetch(coachId: coachId) }
        self.save = save ?? { try await CoachSettingsAPI.save($0, coachId: coachId) }
    }

    func load() async {
        do {
            let row = try await fetch()
            guard !saving else { return }   // a newer choice is on its way
            settings = row ?? .defaults
            loaded = true
            error = nil
        } catch {
            if !loaded, !Task.isCancelled { self.error = "We couldn't load your settings. Please try again." }
        }
    }

    /// Shows the change right away, and puts the old value back if it can't be saved.
    func update(_ change: (inout CoachSettings) -> Void) async {
        guard loaded, !saving else { return }
        let old = settings
        change(&settings)
        guard settings != old else { return }
        saving = true; error = nil
        defer { saving = false }
        do { try await save(settings) } catch {
            settings = old
            self.error = "We couldn't save that. Please try again."
        }
    }
}
