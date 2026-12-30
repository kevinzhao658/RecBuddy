import Testing
import Foundation
import Supabase
@testable import RecBuddy

/// Answers every request locally and remembers it, so tests can check exactly
/// what the app asks the server for.
private final class RecordingProtocol: URLProtocol {
    nonisolated(unsafe) static var requests: [URLRequest] = []
    static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.lock.withLock { Self.requests.append(request) }
        let body = request.url!.lastPathComponent == "workouts" ? Self.workout : "[]"
        client?.urlProtocol(self, didReceive: HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    // One workout, so the follow-up "runs for these workouts" query also happens.
    static let workout = """
        [{"id":"w1","plan_id":"p1","athlete_id":"me","date":"2026-12-24","type":"easy","title":"Easy Run",
          "dist":5,"pace":null,"est_minutes":null,"dur":null,"note":null,"sets":[],"status":"planned",
          "created_by_coach":true,"can_edit_workout":false,"created_by_name":"Dani Brooks"}]
        """
}

private struct NoStorage: AuthLocalStorage {
    func store(key: String, value: Data) throws {}
    func retrieve(key: String) throws -> Data? { nil }
    func remove(key: String) throws {}
}

/// A coach can read their athletes' rows, so any read that doesn't name the
/// athlete mixes other people's training into the coach's own.
@Suite(.serialized) @MainActor struct OwnDataTests {
    private func recordingClient() -> SupabaseClient {
        RecordingProtocol.lock.withLock { RecordingProtocol.requests = [] }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RecordingProtocol.self]
        return SupabaseClient(
            supabaseURL: URL(string: "https://example.test")!, supabaseKey: "key",
            options: .init(auth: .init(storage: NoStorage(), autoRefreshToken: false, accessToken: { nil }),
                           global: .init(session: URLSession(configuration: config))))
    }

    private func expectOnlyMine(tables: [String], count: Int) {
        let urls = RecordingProtocol.lock.withLock { RecordingProtocol.requests.compactMap(\.url) }
        #expect(urls.count == count)
        #expect(Set(urls.map(\.lastPathComponent)) == Set(tables))
        for url in urls {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            #expect(items.contains { $0.name == "athlete_id" && $0.value == "eq.me" }, "unscoped: \(url)")
        }
    }

    @Test func theCalendarWeekAsksOnlyForMyRows() async {
        let store = PlanStore(athleteId: "me", client: recordingClient())
        await store.refresh()
        #expect(store.phase == .idle)
        expectOnlyMine(tables: ["plans", "workouts", "workout_actuals"], count: 4)
    }

    @Test func theCalendarMonthAsksOnlyForMyRows() async {
        let store = PlanStore(athleteId: "me", client: recordingClient())
        await store.loadMonth(anchor: "2026-12-24")
        expectOnlyMine(tables: ["workouts"], count: 1)
    }

    @Test func healthSyncMatchesOnlyAgainstMyRows() async throws {
        let sink = SupabaseLogSink(athleteId: "me", client: recordingClient())
        _ = try await sink.dayContext("2026-12-24")
        expectOnlyMine(tables: ["workouts", "workout_actuals"], count: 3)
    }

    @Test func onlyMyOwnWorkoutsCanBeLogged() {
        let store = PlanStore(athleteId: "me", client: recordingClient())
        func workout(of athlete: String) -> Workout {
            Workout(id: "w", planId: "p", athleteId: athlete, date: "2026-12-24", type: "easy",
                    title: "Easy Run", dist: 5, pace: nil, estMinutes: nil, dur: nil, note: nil,
                    sets: [], status: "planned")
        }
        #expect(store.canLog(workout(of: "me")))
        #expect(!store.canLog(workout(of: "my-athlete")))
        // Dec 24: finished on the day or after, never before.
        #expect(!store.canFinish(workout(of: "me"), today: "2026-12-23"))
        #expect(store.canFinish(workout(of: "me"), today: "2026-12-24"))
        #expect(!store.canFinish(workout(of: "my-athlete"), today: "2026-12-24"))
    }

    // MARK: - Just finished

    private func finishedList() -> FinishedWorkouts {
        FinishedWorkouts(defaults: UserDefaults(suiteName: "Finished-\(UUID().uuidString)")!)
    }

    private func loaded(isOwn: Bool = true, _ finished: FinishedWorkouts) async -> PlanStore {
        let store = PlanStore(athleteId: "me", isOwn: isOwn, client: recordingClient(), finished: finished)
        store.weekMonday = "2026-12-21"
        await store.refresh()
        return store
    }

    @Test func finishingAWorkoutQueuesItsAnimationOnce() async throws {
        let finished = finishedList()
        let store = await loaded(finished)
        let workout = try #require(store.workoutsByDate["2026-12-24"]?.first)
        try await store.setStatus(workout, to: "done")
        #expect(finished.ids == ["w1"])
        #expect(store.runMiles(workout) == 5)
        finished.remove(["w1"])
        try await store.setStatus(workout, to: "done")      // editing a finished run
        #expect(finished.ids.isEmpty)
        try await store.setStatus(workout, to: "planned")
        try await store.setStatus(workout, to: "done")
        try await store.setStatus(workout, to: "planned")   // undone before it played
        #expect(finished.ids.isEmpty)
    }

    @Test func aCoachsViewNeverQueuesOne() async throws {
        let finished = finishedList()
        let store = await loaded(isOwn: false, finished)
        try await store.setStatus(try #require(store.workoutsByDate["2026-12-24"]?.first), to: "done")
        #expect(finished.ids.isEmpty)
    }

    @Test func aRunSyncedInTheBackgroundWaitsForTheNextOpen() {
        let defaults = UserDefaults(suiteName: "Finished-\(UUID().uuidString)")!
        FinishedWorkouts(defaults: defaults).add("w1")
        let next = FinishedWorkouts(defaults: defaults)
        #expect(next.ids == ["w1"])
        next.keep(only: ["w2"])
        #expect(FinishedWorkouts(defaults: defaults).ids.isEmpty)
    }

    // MARK: - Up to date

    @Test func upToDateShowsOnlyWhenARefreshChangedNothing() async {
        let store = PlanStore(athleteId: "me", client: recordingClient(), finished: finishedList())
        store.weekMonday = "2026-12-21"
        await store.checkForNews { await store.refresh(); return true }
        #expect(store.upToDateAt == nil)       // the first load is news
        await store.checkForNews { await store.refresh(); return false }
        #expect(store.upToDateAt == nil)       // Health sync failed, or a run needs confirming
        await store.checkForNews { await store.refresh(); return true }
        #expect(store.upToDateAt != nil)
    }

    // MARK: - Viewing someone else's calendar

    private func queries(for table: String) -> [[URLQueryItem]] {
        RecordingProtocol.lock.withLock { RecordingProtocol.requests.compactMap(\.url) }
            .filter { $0.lastPathComponent == table }
            .map { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems ?? [] }
    }

    @Test func anAthletesWeekAndMonthNameTheAthlete() async {
        let store = PlanStore(athleteId: "maya", isOwn: false, client: recordingClient())
        await store.refresh()
        await store.loadMonth(anchor: "2026-12-24")
        for q in queries(for: "workouts") + queries(for: "plans") + queries(for: "workout_actuals") {
            #expect(q.contains { $0.name == "athlete_id" && $0.value == "eq.maya" })
        }
        #expect(queries(for: "workouts").count == 2)
    }

    @Test func workoutsArriveWithTheirEditingRules() async {
        let store = PlanStore(athleteId: "me", client: recordingClient())
        await store.refresh()
        await store.loadMonth(anchor: "2026-12-24")
        for q in queries(for: "workouts") {
            let select = q.first { $0.name == "select" }?.value ?? ""
            #expect(select.contains("can_edit_workout"))
            #expect(select.contains("created_by_name"))
        }
        let w = store.workoutsByDate["2026-12-24"]?.first
        #expect(w?.canEdit == false)
        #expect(w?.createdByCoach == true)
        #expect(w?.createdByName == "Dani Brooks")
    }

    @Test func onlyAStoreThatAsksHearsAboutToday() async {
        var heard: [[String]] = []
        let mine = PlanStore(athleteId: "me", client: recordingClient()) { days in heard.append(days.map(\.day)) }
        await mine.refresh()
        #expect(heard.count == 1)
        #expect(heard.first?.first == Week.todayISO())

        mine.weekMonday = Week.addDays(mine.weekMonday, 7)
        await mine.refresh()
        #expect(heard.count == 1, "browsing another week must not touch the widget")

        await mine.loadMonth(anchor: Week.todayISO())
        #expect(heard.last?.count == 14, "the month lets the widget look two weeks ahead")
        #expect(heard.last?.first == Week.todayISO())
    }

    @Test func aCoachCannotLogAnAthletesRun() {
        let store = PlanStore(athleteId: "maya", isOwn: false, client: recordingClient())
        let w = Workout(id: "w", planId: "p", athleteId: "maya", date: "2026-12-24", type: "easy",
                        title: "Easy Run", dist: 5, pace: nil, estMinutes: nil, dur: nil, note: nil,
                        sets: [], status: "planned")
        #expect(!store.canLog(w))
    }

    @Test func aChangedRaceShowsAfterARefresh() async {
        let store = PlanStore(athleteId: "me", client: recordingClient())
        await store.refresh()
        await store.refresh()
        #expect(queries(for: "plans").count == 2)
    }
}
