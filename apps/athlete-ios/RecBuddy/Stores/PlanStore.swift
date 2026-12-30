import Foundation
import Observation
import Supabase

/// One person's plan + workouts, fetched per week (Mon..Sun window).
/// Mark-done goes through the mark_workout_status RPC (athlete-settable
/// 'done'/'planned'); logging inserts workout_actuals (source 'manual').
@Observable @MainActor
final class PlanStore {
    /// Whose plan this is. Access rules also let a coach read their athletes'
    /// rows, so every read must name the athlete; never rely on RLS for scope.
    let athleteId: String
    /// False when a coach is looking at an athlete's calendar.
    let isOwn: Bool
    private let client: SupabaseClient
    /// Told about today and the days after it whenever they load or change. Only
    /// your own calendar passes one, so nobody else's day can reach your widget.
    private let onDaysLoaded: (([(day: String, workouts: [Workout])]) -> Void)?

    /// Workouts whose finishing animation is still to play. Only yours are added.
    let finished: FinishedWorkouts

    init(athleteId: String, isOwn: Bool = true, client: SupabaseClient = Supa.shared, finished: FinishedWorkouts? = nil,
         onDaysLoaded: (([(day: String, workouts: [Workout])]) -> Void)? = nil) {
        self.athleteId = athleteId
        self.isOwn = isOwn
        self.client = client
        self.finished = finished ?? .shared
        self.onDaysLoaded = onDaysLoaded
    }

    enum Phase: Equatable { case idle, loading, error(String) }
    private(set) var phase: Phase = .idle
    private(set) var workoutsByDate: [String: [Workout]] = [:]  // date -> that day's workouts (created_at order)
    private(set) var actualsByWorkout: [String: WorkoutActual] = [:]
    /// Off-plan "extra" runs/rides (workout_id null) for the displayed week,
    /// keyed by LOCAL day of recorded_at.
    private(set) var standaloneByDate: [String: [WorkoutActual]] = [:]
    private(set) var plan: Plan?
    private(set) var monthWorkouts: [String: [Workout]] = [:]
    private var monthRange: ClosedRange<String>?
    /// The month the grid last loaded; refresh() reloads it too.
    private var loadedMonthAnchor: String?
    var weekMonday: String = Week.mondayOf(Week.todayISO())

    var weekDates: [String] { Week.weekDates(mondayIso: weekMonday) }

    /// Run and CROSS volumes are tracked SEPARATELY so the gauge never mixes
    /// them: whatever gets logged against a cross workout (bike, swim, even a
    /// run) counts toward cross totals, never run. Every other non-rest type
    /// is the run side. Cross has NO planned mileage — prescriptions are
    /// time-based and the athlete picks the sport, so the cross gauge shows
    /// done miles only.
    var weekPlannedRunMiles: Double { plannedRunMiles() }
    var weekDoneRunMiles: Double { doneMiles(cross: false) }
    var weekDoneCrossMiles: Double { doneMiles(cross: true) }
    /// Any cross this week — PRESCRIBED cross counts (the chip must appear
    /// before anything is logged), as does logged cross volume.
    var weekHasCrossVolume: Bool {
        weekDoneCrossMiles > 0
            || workoutsByDate.values.flatMap({ $0 }).contains { $0.type == "cross" }
    }

    /// Done CROSS miles split by declared sport — drives the color-coded
    /// segments in the cross mileage bar. Unlogged done cross workouts count
    /// as ride (the log sheet's default); run extras live on the run side.
    var weekCrossDoneBySport: (run: Double, ride: Double, swim: Double) {
        var run = 0.0, ride = 0.0, swim = 0.0
        for w in workoutsByDate.values.flatMap({ $0 }) {
            guard w.status == "done", w.type == "cross" else { continue }
            guard let a = actualsByWorkout[w.id] else { ride += w.dist ?? 0; continue }
            switch a.declaredActivity {
            case "swim": swim += a.dist
            case "run":  run += a.dist
            default:     ride += a.dist
            }
        }
        for a in standaloneByDate.values.flatMap({ $0 }) {
            switch a.declaredActivity {
            case "swim": swim += a.dist
            case "ride": ride += a.dist
            default:     break
            }
        }
        return (run, ride, swim)
    }

    private func plannedRunMiles() -> Double {
        workoutsByDate.values.flatMap { $0 }
            .filter { $0.type != "rest" && $0.type != "cross" }
            .compactMap(\.dist)
            .reduce(0, +)
    }

    /// ACTUAL miles completed: each done workout counts its logged actual's
    /// distance, bucketed by the WORKOUT'S type (cross -> cross side); a
    /// workout marked complete WITHOUT a log falls back to its planned dist,
    /// same bucketing. Off-plan extras bucket by their declared activity
    /// ('run' -> run; 'ride'/'swim' -> cross; legacy rows infer from pace).
    private func doneMiles(cross: Bool) -> Double {
        var total = 0.0
        for w in workoutsByDate.values.flatMap({ $0 }) {
            guard w.status == "done", (w.type == "cross") == cross else { continue }
            total += loggedMiles(w)
        }
        for a in standaloneByDate.values.flatMap({ $0 }) {
            let isCrossExtra = a.declaredActivity != "run"
            if isCrossExtra == cross { total += a.dist }
        }
        return total
    }

    private func loggedMiles(_ w: Workout) -> Double { actualsByWorkout[w.id]?.dist ?? w.dist ?? 0 }

    /// What finishing this workout adds to the weekly bar.
    func runMiles(_ w: Workout) -> Double { w.type == "cross" ? 0 : loggedMiles(w) }

    // MARK: - Up to date

    /// When a refresh the person asked for last found nothing new.
    private(set) var upToDateAt: Date?

    private struct Loaded: Equatable {
        let monday: String, plan: Plan?, workouts: [String: [Workout]]
        let actuals: [String: WorkoutActual], extras: [String: [WorkoutActual]]
    }
    private var loaded: Loaded {
        Loaded(monday: weekMonday, plan: plan, workouts: workoutsByDate, actuals: actualsByWorkout, extras: standaloneByDate)
    }

    /// Runs a refresh and notes whether it changed anything on screen. `work`
    /// returns false when something else still needs attention.
    func checkForNews(_ work: () async -> Bool) async {
        let before = loaded
        if await work(), phase == .idle, loaded == before { upToDateAt = Date() }
    }

    /// Moves to another week at once, with what the month already knows. Follow with `refresh`.
    func showWeek(offset: Int) {
        weekMonday = Week.addDays(weekMonday, offset * 7)
        phase = .loading
    }

    /// A day's workouts. Outside the loaded week, or while it loads, the month knows them.
    func workouts(on date: String) -> [Workout] {
        workoutsByDate[date] ?? (weekDates.contains(date) && phase != .loading ? [] : monthWorkouts[date] ?? [])
    }

    /// Whether the month has loaded this day, even if it's empty.
    func knows(_ date: String) -> Bool { monthRange?.contains(date) ?? false }

    func refresh() async {
        phase = .loading
        do {
            // Reloaded every time: the header's countdown comes from it, and the
            // race can change here, in Settings, or on a coach's phone.
            let plans: [Plan] = try await client.from("plans")
                .select().eq("athlete_id", value: athleteId).limit(1).execute().value
            plan = plans.first

            let from = weekMonday
            let to = Week.addDays(weekMonday, 6)
            let workouts: [Workout] = try await client.from("workouts")
                .select(Workout.columns).eq("athlete_id", value: athleteId).gte("date", value: from).lte("date", value: to)
                .order("date").order("created_at").execute().value
            guard weekMonday == from else { return } // stale response — a newer week won
            workoutsByDate = Dictionary(grouping: workouts, by: \.date)
            let ids = workouts.map(\.id)
            if ids.isEmpty { actualsByWorkout = [:] }
            else {
                let actuals: [WorkoutActual] = try await client.from("workout_actuals")
                    .select().eq("athlete_id", value: athleteId).in("workout_id", values: ids)
                    .order("recorded_at", ascending: false).execute().value
                guard weekMonday == from else { return } // stale response — a newer week won
                // Newest-first + keep-first: legacy duplicate rows resolve to the latest log.
                actualsByWorkout = Dictionary(
                    actuals.compactMap { a in a.workoutId.map { ($0, a) } },
                    uniquingKeysWith: { first, _ in first })
            }
            // Standalone extras: fetch a padded UTC range, bucket by local day.
            let padFrom = Week.addDays(from, -1) + "T00:00:00+00:00"
            let padTo = Week.addDays(to, 2) + "T00:00:00+00:00"
            let extras: [WorkoutActual] = try await client.from("workout_actuals")
                .select().eq("athlete_id", value: athleteId).is("workout_id", value: nil)
                .gte("recorded_at", value: padFrom).lt("recorded_at", value: padTo)
                .order("recorded_at").execute().value
            guard weekMonday == from else { return } // stale response — a newer week won
            let wanted = Set(Week.weekDates(mondayIso: from))
            standaloneByDate = Dictionary(grouping: extras.filter { a in
                guard let ts = a.recordedAt, let day = Week.localDay(fromTimestamp: ts) else { return false }
                return wanted.contains(day)
            }, by: { Week.localDay(fromTimestamp: $0.recordedAt ?? "") ?? "" })
            phase = .idle
            shareDays()
            // The month grid has its own cache: reload it too, or a workout
            // marked done elsewhere (Health confirm, background sync, a coach)
            // kept its plain dot there until the month changed.
            if let loadedMonthAnchor { await loadMonth(anchor: loadedMonthAnchor) }
        } catch {
            // Debug builds carry the real reason — the friendly line alone
            // hid what was actually failing.
            #if DEBUG
            phase = .error("Couldn't load your plan. Pull to retry.\n[\(String(describing: error).prefix(160))]")
            #else
            phase = .error("Couldn't load your plan. Pull to retry.")
            #endif
        }
    }

    /// One of this person's workouts, or nil if it's gone.
    func ownWorkout(id: String) async throws -> Workout? {
        let rows: [Workout] = try await client.from("workouts").select(Workout.columns)
            .eq("id", value: id).eq("athlete_id", value: athleteId).execute().value
        return rows.first
    }

    /// Fetch all workouts in the calendar grid for the month containing `anchor`,
    /// and two weeks on each side, so the next week is ready before you swipe to it.
    /// Updates monthWorkouts; silently ignores network errors (dots are best-effort).
    func loadMonth(anchor: String) async {
        loadedMonthAnchor = anchor
        let dates = Week.monthGridDates(anchor: anchor)
        guard let start = dates.first, let end = dates.last else { return }
        let first = Week.addDays(start, -14), last = Week.addDays(end, 14)
        do {
            let workouts: [Workout] = try await client.from("workouts")
                .select(Workout.columns).eq("athlete_id", value: athleteId).gte("date", value: first).lte("date", value: last)
                .order("date").order("created_at").execute().value
            guard loadedMonthAnchor == anchor else { return } // stale response: another month won
            monthWorkouts = Dictionary(grouping: workouts, by: \.date)
            monthRange = first...last
            shareDays()
        } catch {
            // Silently ignore — month grid dots are best-effort.
        }
    }

    /// Only the athlete logs, edits, or completes their own workouts. A coach
    /// who opens an athlete's workout from chat just looks at it.
    func canLog(_ workout: Workout) -> Bool { isOwn && workout.athleteId == athleteId }

    /// The done circle. A workout that hasn't come yet can't be finished, which
    /// would also lock it for the coach. One already done can still be undone.
    func canFinish(_ workout: Workout, today: String) -> Bool {
        canLog(workout) && (workout.date <= today || workout.status == "done")
    }

    /// Optimistic mark-done/undo via the mark_workout_status RPC; rolls back on failure.
    /// Uses explicit entry reassignment (not optional-chain mutation) so @Observable
    /// always sees the dictionary change and re-renders correctly.
    func setStatus(_ workout: Workout, to status: String) async throws {
        // Find the workout by ID within its day (a date can hold several now).
        let idx = workoutsByDate[workout.date]?.firstIndex { $0.id == workout.id }
        let old = idx.flatMap { workoutsByDate[workout.date]?[$0].status }
        if status != "done" { finished.remove([workout.id]) }
        else if isOwn, let old, old != "done" { finished.add(workout.id) }
        // Explicit reassignment ensures @Observable tracks the dictionary write.
        if let idx, var day = workoutsByDate[workout.date] {
            day[idx].status = status
            workoutsByDate[workout.date] = day
        }
        setMonthStatus(workoutId: workout.id, date: workout.date, to: status)
        shareDays()
        do {
            try await client.rpc("mark_workout_status",
                params: ["p_workout_id": workout.id, "p_status": status]).execute()
        } catch {
            // Roll back optimistic update.
            if status == "done" { finished.remove([workout.id]) }
            if let old, var day = workoutsByDate[workout.date],
               let idx = day.firstIndex(where: { $0.id == workout.id }) {
                day[idx].status = old
                workoutsByDate[workout.date] = day
            }
            if let old { setMonthStatus(workoutId: workout.id, date: workout.date, to: old) }
            shareDays()   // undo it there too
            throw error
        }
    }

    /// Mirror a status change into the month cache — it's fetched separately
    /// (loadMonth) and only refetches on month change, so without this an
    /// unmarked workout kept its ✓ in the month grid until the anchor moved.
    private func setMonthStatus(workoutId: String, date: String, to status: String) {
        guard var day = monthWorkouts[date],
              let idx = day.firstIndex(where: { $0.id == workoutId }) else { return }
        day[idx].status = status
        monthWorkouts[date] = day
    }

    /// Save a manual actual and mark the workout done. `pace` is optional so
    /// the extra-activity edit flow (rides have no pace) reuses updateRun.
    /// `activity` is the declared sport ('run'/'ride'/'swim') — athletes pick
    /// it when completing a cross workout. Sync writes go through
    /// SupabaseLogSink, not this method.
    func logRun(workout: Workout, dist: Double, time: String, pace: String?,
                hr: Int?, feel: Int?, note: String?, activity: String? = nil,
                avgWatts: Int? = nil) async throws {
        struct ExistingRow: Decodable { let id: String }
        let existing: [ExistingRow] = try await client.from("workout_actuals")
            .select("id").eq("workout_id", value: workout.id).limit(1).execute().value
        if let row = existing.first {
            try await updateRun(actualId: row.id, dist: dist, time: time, pace: pace,
                                hr: hr, feel: feel, note: note, activity: activity,
                                avgWatts: avgWatts)
        } else {
            struct NewActual: Encodable {
                let workout_id: String
                let athlete_id: String
                let dist: Double
                let pace: String?
                let time: String
                let hr: Int?
                let feel: Int?
                let note: String?
                let source: String
                let activity: String?
                let avg_watts: Int?
            }
            let row = NewActual(workout_id: workout.id, athlete_id: workout.athleteId,
                                dist: dist, pace: pace, time: time, hr: hr, feel: feel,
                                note: note, source: "manual", activity: activity,
                                avg_watts: avgWatts)
            try await client.from("workout_actuals").insert(row).execute()
        }
        do {
            try await setStatus(workout, to: "done")
        } catch {
            await refresh() // surface the saved actual even though mark-done failed
            throw error
        }
        await refresh()
    }

    func updateRun(actualId: String, dist: Double, time: String, pace: String?,
                   hr: Int?, feel: Int?, note: String?, activity: String? = nil,
                   avgWatts: Int? = nil) async throws {
        var patch: [String: AnyJSON] = [
            "dist": .double(dist),
            "pace": pace.map { .string($0) } ?? .null,
            "time": .string(time),
            "hr": hr.map { .integer($0) } ?? .null,
            "feel": feel.map { .integer($0) } ?? .null,
            "note": note.map { .string($0) } ?? .null,
        ]
        // Only write activity when declared — an edit that doesn't touch the
        // sport must not null out a previously declared one.
        if let activity { patch["activity"] = .string(activity) }
        // Watts is authoritative when the caller declared a ride (nil clears
        // it); other flows leave a synced value untouched.
        if activity == "ride" { patch["avg_watts"] = avgWatts.map { .integer($0) } ?? .null }
        else if let avgWatts { patch["avg_watts"] = .integer(avgWatts) }
        try await client.from("workout_actuals")
            .update(patch).eq("id", value: actualId).execute()
        await refresh()
    }

    /// Insert an ADDITIONAL manual activity for a day as a standalone extra
    /// (workout_id null) — a cross day can hold more than one sport, and the
    /// second-and-later entries live beside the attached log as extras. The
    /// recorded_at is local noon of the workout's day so it always buckets
    /// onto that day. Caller refreshes when done.
    func logExtraActivity(athleteId: String, date: String, activity: String,
                          dist: Double, time: String, pace: String? = nil,
                          avgWatts: Int? = nil) async throws {
        struct NewExtra: Encodable {
            let athlete_id: String
            let dist: Double
            let pace: String?
            let time: String
            let source: String
            let recorded_at: String
            let activity: String?
            let avg_watts: Int?
        }
        let row = NewExtra(athlete_id: athleteId, dist: dist, pace: pace, time: time,
                           source: "manual", recorded_at: Week.localNoonTimestamp(date),
                           activity: activity, avg_watts: avgWatts)
        try await client.from("workout_actuals").insert(row).execute()
    }

    /// Delete an actual row (used by the extra-card delete flow; the caller
    /// records the source_id in the excluded set so sync never re-imports it).
    func deleteActual(id: String) async throws {
        try await client.from("workout_actuals").delete().eq("id", value: id).execute()
        await refresh()
    }

    /// Nothing is shared while today isn't loaded: browsing another week must
    /// never replace today with an empty or wrong day.
    func shareDays() {
        let days = Self.daysToShare(today: Week.todayISO()) { day in
            workoutsByDate[day] != nil || (weekDates.contains(day) && phase == .idle) || knows(day)
        }
        guard !days.isEmpty else { return }
        onDaysLoaded?(days.map { ($0, workouts(on: $0)) })
    }

    /// Up to two weeks from today, ending at the first day that isn't loaded.
    nonisolated static func daysToShare(today: String, isLoaded: (String) -> Bool) -> [String] {
        Array((0..<14).map { Week.addDays(today, $0) }.prefix(while: isLoaded))
    }
}
