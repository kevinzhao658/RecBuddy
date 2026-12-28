import Testing
import Foundation
import Supabase
@testable import RecBuddy

/// Answers with whatever the test sets, and keeps the last request and body.
private final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var answer: (status: Int, body: String) = (200, "[]")
    nonisolated(unsafe) static var last: (request: URLRequest, body: Data)?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = stream.read(&buffer, maxLength: buffer.count), n > 0 { body.append(buffer, count: n) }
            stream.close()
        }
        Self.last = (request, body)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(
            url: request.url!, statusCode: Self.answer.status, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private struct NoStorage: AuthLocalStorage {
    func store(key: String, value: Data) throws {}
    func retrieve(key: String) throws -> Data? { nil }
    func remove(key: String) throws {}
}

private func workout(status: String = "planned", canEdit: Bool? = nil, byCoach: Bool? = nil, by: String? = nil) -> Workout {
    var w = Workout(id: "w1", planId: "p", athleteId: "a1", date: "2026-12-24", type: "easy", title: "Easy Run",
                    dist: 5, pace: "9:00/mi", estMinutes: nil, dur: nil, note: nil, sets: [], status: status)
    w.canEdit = canEdit; w.createdByCoach = byCoach; w.createdByName = by
    return w
}

@Suite(.serialized) @MainActor struct WorkoutsAPITests {
    private var api: WorkoutsAPI {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return WorkoutsAPI(client: SupabaseClient(
            supabaseURL: URL(string: "https://example.test")!, supabaseKey: "key",
            options: .init(auth: .init(storage: NoStorage(), autoRefreshToken: false, accessToken: { nil }),
                           global: .init(session: URLSession(configuration: config)))))
    }

    @Test func savingSendsTheServersParameterNamesAndSortedDays() async throws {
        StubProtocol.answer = (200, "[]")
        var d = WorkoutDraft(editing: workout())
        d.toggleDay("2026-12-31"); d.toggleDay("2026-12-26")
        try await api.save(athleteId: "a1", draft: d, workoutId: "w1")
        let sent = try #require(StubProtocol.last)
        #expect(sent.request.url?.lastPathComponent == "save_workout")
        let body = try #require(try JSONSerialization.jsonObject(with: sent.body) as? [String: Any])
        #expect(Set(body.keys) == ["p_athlete_id", "p_days", "p_fields", "p_workout_id"])
        #expect(body["p_days"] as? [String] == ["2026-12-24", "2026-12-26", "2026-12-31"])
        #expect((body["p_fields"] as? [String: Any])?["pace"] as? String == "9:00/mi")
    }

    @Test func aNewWorkoutSendsNoId() async throws {
        StubProtocol.answer = (200, "[]")
        try await api.save(athleteId: "a1", draft: WorkoutDraft(newOn: "2026-12-24"), workoutId: nil)
        let body = try JSONSerialization.jsonObject(with: #require(StubProtocol.last).body) as? [String: Any]
        #expect(body?["p_workout_id"] == nil)
    }

    @Test func refusedSavesSaySo() async {
        for answer in [(400, #"{"code":"P0001","message":"you can't change this workout"}"#),
                       (403, #"{"code":"42501","message":"new row violates row-level security policy"}"#)] {
            StubProtocol.answer = answer
            await #expect(throws: WorkoutError.notAllowed) {
                try await api.save(athleteId: "a1", draft: WorkoutDraft(newOn: "2026-12-24"), workoutId: "w1")
            }
        }
    }

    @Test func addingAfterLosingAccessSaysSo() async {
        StubProtocol.answer = (400, #"{"code":"P0001","message":"you can't add to this plan"}"#)
        await #expect(throws: WorkoutError.notAllowed) {
            try await api.save(athleteId: "a1", draft: WorkoutDraft(newOn: "2026-12-24"), workoutId: nil)
        }
    }

    @Test func textThatIsTooLongSaysWhichField() async {
        StubProtocol.answer = (400, #"{"code":"23514","message":"Titles can have up to 35 characters."}"#)
        await #expect(throws: WorkoutError.invalid("Titles can have up to 35 characters.")) {
            try await api.save(athleteId: "a1", draft: WorkoutDraft(newOn: "2026-12-24"), workoutId: nil)
        }
    }

    @Test func rawDatabaseWordingIsNeverShown() async {
        StubProtocol.answer = (400, #"{"code":"23514","message":"new row for relation \"workouts\" violates check constraint \"workouts_dist_range\""}"#)
        await #expect(throws: PostgrestError.self) {
            try await api.save(athleteId: "a1", draft: WorkoutDraft(newOn: "2026-12-24"), workoutId: nil)
        }
    }

    @Test func aDeleteThatRemovesNothingWasRefused() async throws {
        StubProtocol.answer = (200, "[]")
        await #expect(throws: WorkoutError.notAllowed) { try await api.delete(id: "w1") }
        StubProtocol.answer = (200, #"[{"id":"w1"}]"#)
        try await api.delete(id: "w1")
        #expect(StubProtocol.last?.request.url?.query()?.contains("id=eq.w1") == true)
    }
}

@MainActor struct WorkoutFormTests {
    @Test func aSecondSaveWhileOneIsRunningIsIgnored() async {
        var saves = 0
        let form = WorkoutForm(athleteId: "a1", isOwn: true, day: "2026-12-24", save: { _, _, _ in
            saves += 1
            try await Task.sleep(for: .milliseconds(50))
        })
        async let first = form.save()
        async let second = form.save()
        let results = await [first, second]
        #expect(saves == 1)
        #expect(results.filter { $0 }.count == 1)
    }

    @Test func theServersReasonIsShown() async {
        let form = WorkoutForm(athleteId: "a1", isOwn: true, day: "2026-12-24",
                               save: { _, _, _ in throw WorkoutError.invalid("Titles can have up to 35 characters.") })
        #expect(await form.save() == false)
        #expect(form.error == "Titles can have up to 35 characters.")
    }

    @Test func aFailedSaveKeepsTheDraft() async {
        struct Offline: Error {}
        let form = WorkoutForm(athleteId: "a1", isOwn: true, day: "2026-12-24", save: { _, _, _ in throw Offline() })
        form.draft.setTitle("Hill Repeats"); form.draft.setMiles(6)
        #expect(await form.save() == false)
        #expect(form.draft.title == "Hill Repeats")
        #expect(form.draft.miles == 6)
        #expect(form.error == "Couldn't save the workout. Try again.")
        #expect(!form.busy)
    }

    @Test func aRefusalNamesWhoPlannedIt() async {
        let planned = WorkoutForm(isOwn: true, editing: workout(byCoach: true, by: "Dani Brooks"),
                                  save: { _, _, _ in throw WorkoutError.notAllowed })
        _ = await planned.save()
        #expect(planned.error == "You can't change this workout. Dani Brooks planned it.")
        let added = WorkoutForm(isOwn: false, editing: workout(byCoach: false, by: "Maya Chen"),
                                delete: { _ in throw WorkoutError.notAllowed })
        #expect(await added.delete() == false)
        #expect(added.error == "You can't change this workout. Maya Chen added it.")
    }

    @Test func theButtonCountsTheDays() {
        let form = WorkoutForm(athleteId: "a1", isOwn: true, day: "2026-12-24")
        #expect(form.saveLabel == "Add")
        form.draft.toggleDay("2026-12-25"); form.draft.toggleDay("2026-12-26")
        #expect(form.saveLabel == "Add 3")
        #expect(WorkoutForm(isOwn: true, editing: workout()).saveLabel == "Save")
    }

    @Test func onlyRealChangesNeedConfirmingBeforeClosing() {
        let form = WorkoutForm(isOwn: true, editing: workout())
        #expect(!form.isChanged)
        form.draft.note = "Relax"
        #expect(form.isChanged)
    }
}

struct WorkoutAccessTests {
    @Test func editShowsOnlyWhenTheServerSaysSo() {
        #expect(workout(canEdit: true).isEditable)
        #expect(!workout(canEdit: false).isEditable)
        #expect(!workout(canEdit: nil).isEditable)
        #expect(!workout(status: "done", canEdit: true).isEditable) // just marked done, not reloaded yet
    }

    @Test func attribution() {
        #expect(workout(byCoach: true, by: "Dani Brooks").attribution(isOwn: true) == "Planned by Dani Brooks")
        #expect(workout(byCoach: false, by: "Maya Chen").attribution(isOwn: true) == "Added by you")
        #expect(workout(byCoach: false, by: "Maya Chen").attribution(isOwn: false) == "Added by Maya")
        #expect(workout(byCoach: true, by: nil).attribution(isOwn: true) == nil)  // the coach left
        #expect(workout().attribution(isOwn: true) == nil)                       // older workout
    }

    @Test func dayAndTimeText() {
        #expect(DialMath.timeText(38) == "38m")
        #expect(DialMath.timeText(128) == "2h 08m")
        #expect(DialMath.daysText(["2026-12-26"]) == Week.fmtDayDate("2026-12-26"))
        #expect(DialMath.daysText(["2026-12-26", "2026-12-24"]) == "Dec 24, Dec 26")
        #expect(DialMath.daysText(["2026-12-24", "2026-12-25", "2026-12-26", "2026-12-27"]) == "Dec 24, Dec 25 and 2 more")
    }
}
