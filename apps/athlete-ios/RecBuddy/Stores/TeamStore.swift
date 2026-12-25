import Foundation
import Observation

/// One athlete's coaches. The list and each coach's page share it, so a change
/// on a page shows in the list. After a failed change it reloads, which puts
/// the control back to what the server has.
@MainActor @Observable final class TeamStore {
    let athleteId: String
    private(set) var team: [TeamMember] = []
    private(set) var loaded = false
    private(set) var busy = false
    var error: String?

    init(athleteId: String) { self.athleteId = athleteId }

    /// Head coach first. People who coach themselves don't appear on their own list.
    nonisolated static func listed(_ team: [TeamMember], athleteId: String) -> [TeamMember] {
        let others = team.filter { $0.coachId != athleteId }
        return others.filter(\.isHead) + others.filter { !$0.isHead }
    }

    var listed: [TeamMember] { Self.listed(team, athleteId: athleteId) }

    func load() async {
        do {
            team = try await TeamAPI.team(athleteId: athleteId)
            loaded = true
            error = nil
        } catch {
            if !Task.isCancelled { self.error = "We couldn't load the coaches. Please try again." }
        }
    }

    /// Runs one change, then reloads either way. Returns whether it worked.
    @discardableResult
    func change(_ failure: String, _ action: () async throws -> Void) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        var worked = true
        do { try await action() } catch { worked = false }
        await load()
        if !worked { error = failure }
        return worked
    }
}
