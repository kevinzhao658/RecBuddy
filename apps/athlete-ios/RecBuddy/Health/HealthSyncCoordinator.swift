import Foundation

/// Everything the matcher needs about one plan day, straight from the DB —
/// works from a background wake with no store cache loaded.
protocol ActivityLogSink {
    func dayContext(_ day: String) async throws
        -> (workouts: [Workout], loggedWorkoutIds: Set<String>, knownSourceIds: Set<String>)
    func logAttached(_ sample: ActivitySample, workoutId: String) async throws
    func logStandalone(_ sample: ActivitySample) async throws
}

/// Orchestrates one sync pass over a provider: fetch since lastSync (with an
/// overlap window), classify per local day via HealthMatcher, route outcomes.
/// Ambiguous/standalone activities queue as pending confirmations; the caller
/// (HealthSyncService) decides whether to notify. Gated by the Settings toggle.
@MainActor
final class HealthSyncCoordinator {
    static let overlapSeconds: TimeInterval = 6 * 3600
    static let firstSyncLookbackDays = 7

    private let provider: ActivityProvider
    private let sink: ActivityLogSink
    let state: SyncState
    /// Told about each planned workout a sync or a confirmation finishes.
    var onFinished: (String) -> Void = { _ in }
    private let calendar: Calendar
    private let now: () -> Date

    init(provider: ActivityProvider, sink: ActivityLogSink, state: SyncState,
         calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        self.provider = provider
        self.sink = sink
        self.state = state
        self.calendar = calendar
        self.now = now
    }

    func sync() async -> Int {
        guard state.autoSyncEnabled else { return 0 }
        let passStart = now()
        let since = (state.lastSync ?? passStart.addingTimeInterval(
            -Double(Self.firstSyncLookbackDays) * 86_400)).addingTimeInterval(-Self.overlapSeconds)
        guard let fetched = try? await provider.fetchActivities(since: since) else { return 0 }
        var newPending = 0
        var allDaysSucceeded = true
        let byDay = Dictionary(grouping: fetched) { HealthMatcher.localDay(of: $0.startDate, calendar: calendar) }
        for (day, fetchedToday) in byDay.sorted(by: { $0.key < $1.key }) {
            guard let ctx = try? await sink.dayContext(day) else { allDaysSucceeded = false; continue }
            var logged = ctx.loggedWorkoutIds
            // Known DB source_ids + user exclusions both mean "don't touch".
            var excluded = state.excludedSourceIds.union(ctx.knownSourceIds)
            // Coros + Apple Watch can both write the same run to Health — collapse
            // overlapping same-kind recordings to one copy before classifying,
            // keeping whichever copy was already logged, dismissed, or queued.
            let dayActivities = HealthMatcher.dedupeOverlapping(
                fetchedToday, handled: excluded.union(state.pending.map(\.id)))
            for activity in dayActivities.sorted(by: { $0.startDate < $1.startDate }) {
                let outcome = HealthMatcher.classify(activity: activity, dayActivities: dayActivities,
                                                     dayWorkouts: ctx.workouts, loggedWorkoutIds: logged,
                                                     excludedSourceIds: excluded)
                switch outcome {
                case .autoLog(let workoutId):
                    if (try? await sink.logAttached(activity, workoutId: workoutId)) != nil {
                        logged.insert(workoutId)       // a second sample reclassifies correctly
                        onFinished(workoutId)
                        excluded.insert(activity.sourceId)
                    } else {
                        allDaysSucceeded = false
                    }
                case .needsConfirm(let candidateIds):
                    let candidates = ctx.workouts.filter { candidateIds.contains($0.id) }
                        .map { PendingCandidate(id: $0.id, title: $0.title, type: $0.type) }
                    if !state.pending.contains(where: { $0.id == activity.sourceId }) { newPending += 1 }
                    state.addPending(PendingActivity(sample: activity, candidates: candidates))
                case .standalone:
                    // Confirm-to-include per spec: queue with no candidates.
                    if !state.pending.contains(where: { $0.id == activity.sourceId }) { newPending += 1 }
                    state.addPending(PendingActivity(sample: activity, candidates: []))
                case .skip:
                    break
                }
            }
        }
        await pruneWaitingChoices()
        if allDaysSucceeded { state.markSynced(at: passStart) }
        return newPending
    }

    /// Waiting activities older than the sync window aren't classified again,
    /// so their choices can go stale: a workout deleted or logged since, or one
    /// that was never the athlete's (saved before reads were athlete-scoped).
    private func pruneWaitingChoices() async {
        let waiting = Dictionary(grouping: state.pending) {
            HealthMatcher.localDay(of: $0.sample.startDate, calendar: calendar)
        }
        for (day, items) in waiting {
            guard let ctx = try? await sink.dayContext(day) else { continue }
            let open = Set(ctx.workouts.map(\.id)).subtracting(ctx.loggedWorkoutIds)
            for item in items {
                state.addPending(PendingActivity(sample: item.sample,
                                                 candidates: item.candidates.filter { open.contains($0.id) }))
            }
        }
    }

    enum Resolution { case attach(workoutId: String), standalone, dismiss }

    func resolve(_ pendingId: String, _ resolution: Resolution) async throws {
        guard let p = state.pending.first(where: { $0.id == pendingId }) else { return }
        switch resolution {
        case .attach(let workoutId):
            try await sink.logAttached(p.sample, workoutId: workoutId)
            onFinished(workoutId)
        case .standalone:            try await sink.logStandalone(p.sample)
        case .dismiss:               state.exclude(p.sample.sourceId)
        }
        state.removePending(sourceId: pendingId)
    }
}
