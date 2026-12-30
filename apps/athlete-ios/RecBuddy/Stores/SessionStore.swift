import Foundation
import Observation
import Supabase

/// Auth session + own profile. Drives the root switch and is the app-wide
/// source of "who am I". Athletes and coaches use the same tabs; a coach's
/// profile adds the athlete list.
@Observable @MainActor
final class SessionStore {
    enum State: Equatable {
        case loading                 // app launch, restoring session
        case signedOut
        case networkError            // valid session, profile fetch failed (offline?)
        case registering(Profile)    // a new Apple or Google account that hasn't answered the sign-up questions
        case signedIn(Profile)       // athletes and coaches alike

        /// Every account signs in. What it can do comes from the profile.
        init(profile: Profile) { self = .signedIn(profile) }
    }
    private(set) var state: State = .loading
    var profile: Profile? { if case .signedIn(let p) = state { p } else { nil } }
    /// Whether the athlete is linked to any coach. False after a coach removes
    /// them — their plan stays; the UI offers "add a coach" (invite code).
    /// nil until the first load completes.
    private(set) var hasCoach: Bool?
    /// Why the queued invite code (from the signup wizard) could not be
    /// redeemed after sign-in. The tabs show it once, then clear it.
    private(set) var redeemNotice: String?

    func clearRedeemNotice() { redeemNotice = nil }
    /// Backed by UserDefaults — NOT tracked by @Observable; don't read it inside View bodies expecting reactive updates.
    var pendingInviteCode: String? {
        get { UserDefaults.standard.string(forKey: "pendingInviteCode") }
        set { UserDefaults.standard.set(newValue, forKey: "pendingInviteCode") }
    }
    /// Goal-race name the athlete edited during registration. The invite's goal
    /// seeds the plan at redeem (coach's default); this override is applied
    /// right after, so the athlete's version wins. UserDefaults-backed like
    /// pendingInviteCode (survives the confirm-email round trip).
    var pendingGoalRace: String? {
        get { UserDefaults.standard.string(forKey: "pendingGoalRace") }
        set { UserDefaults.standard.set(newValue, forKey: "pendingGoalRace") }
    }

    /// Details a Google or Apple signup collected before the account existed
    /// (the wizard's name, experience, and goal, or the name Apple shares).
    /// Applied once, only to a brand-new account, so linking an existing
    /// account never overwrites what it already has.
    struct PendingProfile: Codable, Equatable {
        var name: String?
        var experienceLevel: String?
        var primaryGoal: String?

        /// Trimmed, and short enough to save. One name that's too long would
        /// lose the other answers too. Nil when blank.
        var savedName: String? {
            let trimmed = TextLimit.clip((name ?? "").trimmingCharacters(in: .whitespaces), to: TextLimit.personName)
            return trimmed.isEmpty ? nil : trimmed
        }
    }
    var pendingProfile: PendingProfile? {
        get { UserDefaults.standard.data(forKey: "pendingProfile").flatMap { try? JSONDecoder().decode(PendingProfile.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "pendingProfile") }
    }

    /// Coaching answers from a Google or Apple sign-up, sent once the account
    /// exists. An email sign-up keeps them on the account instead, because the
    /// email may be confirmed days later or on another phone.
    private var pendingCoaching: CoachProfile?
    /// The account whose waiting answers were already sent since the app opened.
    private var sentWaitingFor: UUID?
    /// Why coaching couldn't be set up during sign-up.
    private(set) var coachingNotice: String?
    func clearCoachingNotice() { coachingNotice = nil }

    /// Whether the app opens on the athlete list. People who registered as
    /// coaches always do. An athlete who starts coaching keeps their own
    /// calendar until there's someone on the list.
    private(set) var opensOnAthletes = false

    func checkForAthletes(_ profile: Profile) async {
        guard profile.coachAccess else { opensOnAthletes = false; return }
        if profile.registeredAsCoach { opensOnAthletes = true; return }
        struct Link: Decodable { let athlete_id: String }
        async let links: [Link]? = try? Supa.shared.from("coach_athlete").select("athlete_id")
            .eq("coach_id", value: profile.id).neq("athlete_id", value: profile.id).limit(1).execute().value
        async let requests = try? LinkRequestsAPI.forCoach()
        let (l, r) = await (links, requests)
        if l?.isEmpty == false || r?.isEmpty == false { opensOnAthletes = true }
        else if l != nil, r != nil { opensOnAthletes = false }   // a failed check changes nothing
    }

    func start() async {
        for await (event, session) in Supa.shared.auth.authStateChanges {
            guard [.initialSession, .signedIn, .signedOut, .userUpdated].contains(event) else { continue }
            OwnBackground.shared.open(owner: session?.user.id.uuidString.lowercased())
            if session == nil { WidgetPlan.clear(); state = .signedOut; continue }
            await onSignedIn()
        }
    }

    private func onSignedIn() async {
        // Redeem a held invite before loading the profile (first sign-in after confirm).
        if let code = pendingInviteCode {
            do {
                try await Supa.shared.rpc("redeem_invite", params: ["p_code": code]).execute()
                pendingInviteCode = nil
                await applyPendingGoalRace()
            } catch {
                // The server rejected the code (own invite, used, head coach
                // exists…): retrying the same code can never succeed, so stop
                // and SURFACE the reason — the old silent swallow left users
                // guessing. Transient network errors keep the code queued.
                if InviteErrors.isPermanent(error) {
                    pendingInviteCode = nil
                    pendingGoalRace = nil
                    redeemNotice = InviteErrors.friendly(error)
                }
            }
        }
        await applyPendingProfile()
        do {
            guard let uid = Supa.shared.auth.currentUser?.id.uuidString.lowercased() else {
                state = .signedOut; return
            }
            var profile = try await loadProfile(uid)
            if let answers = answersToSend(profile) {
                do {
                    try await CoachSignup.addCoaching(answers)
                    profile = try await loadProfile(uid)
                } catch let refused as CoachSignup.Refused { coachingNotice = refused.message }
            }
            if let user = Supa.shared.auth.currentUser, coachingNotice == nil,
               Registration.isPending(profile, createdAt: user.createdAt, metadata: user.userMetadata) {
                state = .registering(profile)
                if !Registration.isMarked(user.userMetadata) { await Registration.mark() }
                return
            }
            if profile.athleteAccess {
                // Coachless detection (e.g. after removal): any coach link left?
                struct Link: Decodable { let coach_id: String }
                let links: [Link] = (try? await Supa.shared.from("coach_athlete")
                    .select("coach_id").eq("athlete_id", value: uid)
                    .limit(1).execute().value) ?? []
                hasCoach = !links.isEmpty
            } else {
                hasCoach = nil   // coaches only: no "add a coach" banner
            }
            await checkForAthletes(profile)
            state = State(profile: profile)
        } catch is URLError {
            // Transient network failure — the session is still valid; offer retry
            // instead of dumping the user to the sign-in screen.
            state = .networkError
        } catch {
            state = .signedOut
        }
    }

    private func loadProfile(_ uid: String) async throws -> Profile {
        try await Supa.shared.from("profiles").select().eq("id", value: uid).single().execute().value
    }

    /// Coaching answers from sign-up that this account still needs, if any.
    private func answersToSend(_ profile: Profile) -> CoachProfile? {
        if let pending = pendingCoaching { pendingCoaching = nil; return pending }
        guard !profile.coachAccess, let user = Supa.shared.auth.currentUser, sentWaitingFor != user.id else { return nil }
        sentWaitingFor = user.id
        return CoachProfile(waiting: user.userMetadata)
    }

    /// Re-fetches the profile; also re-attempts any un-cleared invite redemption (normally a no-op).
    func refreshProfile() async {
        await onSignedIn()
    }

    /// The redeem seeds the plan from the INVITE's goal (coach's default).
    /// If the athlete edited the race name during registration, their version
    /// wins — rewrite it via update_my_goal, preserving the seeded
    /// distance/date/time. Best-effort: the goal is editable in Settings anyway.
    private func applyPendingGoalRace() async {
        guard let race = pendingGoalRace else { return }
        defer { pendingGoalRace = nil }
        guard let uid = Supa.shared.auth.currentUser?.id.uuidString.lowercased() else { return }
        struct Seeded: Decodable {
            let goal_distance: String?
            let goal_date: String?
            let goal_time: String?
        }
        struct GoalParams: Encodable {
            let p_goal_race: String?
            let p_goal_distance: String?
            let p_goal_date: String?
            let p_goal_time: String?
        }
        guard let plan: Seeded = try? await Supa.shared.from("plans")
            .select("goal_distance, goal_date, goal_time")
            .eq("athlete_id", value: uid).single().execute().value else { return }
        _ = try? await Supa.shared.rpc("update_my_goal", params: GoalParams(
            p_goal_race: race,
            p_goal_distance: plan.goal_distance,
            p_goal_date: plan.goal_date,
            p_goal_time: plan.goal_time
        )).execute()
    }

    private func applyPendingProfile() async {
        guard let pending = pendingProfile else { return }
        pendingProfile = nil
        guard let user = Supa.shared.auth.currentUser,
              Date().timeIntervalSince(user.createdAt) < Registration.newAccountWindow else { return }
        struct Patch: Encodable {
            let name: String?
            let experience_level: String?
            let primary_goal: String?
        }
        _ = try? await Supa.shared.from("profiles")
            .update(Patch(name: pending.savedName,
                          experience_level: pending.experienceLevel,
                          primary_goal: pending.primaryGoal))
            .eq("id", value: user.id.uuidString.lowercased())
            .execute()
    }

    /// Google or Apple. `profile` carries what a signup collected; it's only
    /// used if this creates the account.
    func signIn(with provider: SignInProvider, profile: PendingProfile = .init(),
                coaching: CoachProfile? = nil) async throws {
        var pending = profile
        pendingCoaching = coaching
        do {
            switch provider {
            case .apple:
                let cred = try await ProviderAuth.appleCredential()
                if pending.name == nil { pending.name = cred.fullName }
                pendingProfile = pending // before the session lands: onSignedIn reads it
                try await ProviderAuth.signIn(apple: cred)
            case .google:
                pendingProfile = pending
                try await ProviderAuth.signInWithGoogle()
            }
        } catch {
            pendingProfile = nil; pendingCoaching = nil
            throw error
        }
    }

    func signIn(email: String, password: String) async throws {
        try await Supa.shared.auth.signIn(email: email, password: password)
        // authStateChanges drives the state transition.
    }

    func signOut() async {
        await PushRegistrar.deleteToken()   // no pushes for a signed-out device
        try? await Supa.shared.auth.signOut()
        WidgetPlan.clear()   // never show the previous athlete's plan on a widget
        OwnBackground.shared.open(owner: nil)
        state = .signedOut
    }
}
