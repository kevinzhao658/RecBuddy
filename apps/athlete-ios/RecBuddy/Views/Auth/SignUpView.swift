import SwiftUI
import Supabase

// MARK: - Server model

private struct InvitePreview: Decodable {
    let coachName: String
    let coachInitials: String
    let athleteName: String?
    let goalRace: String?
    let goalDistance: String?
    let goalDate: String?
    let goalTime: String?
    enum CodingKeys: String, CodingKey {
        case coachName = "coach_name"
        case coachInitials = "coach_initials"
        case athleteName = "athlete_name"
        case goalRace = "goal_race"
        case goalDistance = "goal_distance"
        case goalDate = "goal_date"
        case goalTime = "goal_time"
    }
}

// MARK: - Sub-components

/// Radio card for experience level selection (step 2)
struct ExperienceLevelCard: View {
    let title: String
    let subtitle: String?
    let value: String
    @Binding var selected: String?

    var body: some View {
        let isSelected = selected == value
        Button { selected = value } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(RB.textMute)
                    }
                }
                Spacer()
                ZStack {
                    Circle()
                        .stroke(isSelected ? RB.accent : RB.textFaint, lineWidth: 1.5)
                        .frame(width: 24, height: 24)
                    if isSelected {
                        Circle().fill(RB.accent).frame(width: 24, height: 24)
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(RB.onAccent)
                    }
                }
            }
            .padding(14)
            .contentShape(Rectangle())   // the empty space takes taps too
        }
        .buttonStyle(.plain)
        .glass(in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? RB.accent : RB.line, lineWidth: isSelected ? 1.5 : 1)
        )
    }
}

// MARK: - Main wizard

/// Creating an account. The first question, athlete or coach, decides the last step.
/// With `finishing`, the account already exists from a first Apple or Google
/// sign-in, so only the name, the Terms, and the questions are left.
struct SignUpView: View {
    enum Role: CaseIterable { case athlete, coach }

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    private let finishing: Profile?

    init(finishing: Profile? = nil) {
        self.finishing = finishing
        _name = State(initialValue: finishing.map(Registration.suggestedName) ?? "")
    }

    private enum StepKind { case role, account, running, coaching }
    private var kinds: [StepKind] { [.role, .account, role == .coach ? .coaching : .running] }
    @State private var role: Role = .athlete
    // Coaching step
    @State private var coaching = CoachProfile()
    /// Whether a confirmation email has gone out yet.
    @State private var emailSent = false
    private var totalSteps: Int { kinds.count }
    private var currentKind: StepKind { kinds[step - 1] }
    @State private var step = 1
    @State private var sent = false             // shows check-your-email screen
    @State private var existingAccount = false  // shows already-registered screen

    // Account step — credentials
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    /// Signing up with Apple or Google instead of an email and password. The
    /// provider sign-in runs at the last step, after the running details.
    @State private var provider: SignInProvider?
    // Terms acceptance (App Store 1.2: users agree to terms with zero
    // tolerance for objectionable content before they can post anything).
    @State private var agreedToTerms = false
    @State private var showTerms = false

    // Running step — profile
    // DB enum: athlete_level = 'new'|'returning'|'experienced'|'competitive'
    @State private var experienceLevel: String? = nil
    // DB enum athlete_goal: see AthleteGoal
    @State private var primaryGoal: String? = nil
    // Goal race NAME — prefilled from the invite; the athlete's edit wins
    // (applied after redeem via update_my_goal).
    @State private var goalRace = ""

    // Code step — invite code + resolved preview
    @State private var code = ""
    @State private var coachName = ""
    @State private var coachInitials = ""
    @State private var codeResolved = false
    @State private var resolveTask: Task<Void, Never>?
    // Goal captured on the invite (coach's defaults; seeds the plan at redeem)
    @State private var inviteGoalRace: String? = nil
    @State private var inviteGoalSummary: String? = nil

    // Shared
    @State private var busy = false
    @State private var error: String?

    // ── Computed validity ──────────────────────────────────────────────────

    private var accountValid: Bool { 
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        agreedToTerms &&
        (finishing != nil || provider != nil || (!email.trimmingCharacters(in: .whitespaces).isEmpty && password.count >= 6))
    }
    private var runningValid: Bool { experienceLevel != nil && primaryGoal != nil }
    /// The code is optional, but one that's been typed has to work.
    private var codeValid: Bool { codeResolved || code.trimmingCharacters(in: .whitespaces).isEmpty }
    private var currentStepValid: Bool {
        switch currentKind {
        case .role: return true
        case .coaching: return !coaching.specialties.isEmpty
        case .account: return accountValid
        case .running: return runningValid && codeValid
        }
    }

    // ── Body ───────────────────────────────────────────────────────────────

    var body: some View {
        ZStack {
            SceneBackground()

            if existingAccount {
                existingAccountScreen
            } else if sent {
                sentScreen
            } else {
                VStack(spacing: 0) {
                    wizardChrome
                        .padding(.horizontal, 24)
                        .padding(.top, 12)
                        .padding(.bottom, 20)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            stepContent
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        // Beside the button, so it shows however far the page is scrolled.
                        if let error {
                            Text(error).font(.footnote).foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        pinnedButton
                    }
                        .padding(.top, 8)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 40)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // ── Wizard chrome ──────────────────────────────────────────────────────

    private var wizardChrome: some View {
        HStack(alignment: .center, spacing: 12) {
            Button { goBack() } label: {
                ZStack {
                    Color.clear.frame(width: 36, height: 36).glass(in: Circle())
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(finishing != nil && step == 1 ? "Sign out" : "Back")

            HStack(spacing: 4) {
                ForEach(1...totalSteps, id: \.self) { i in
                    Capsule()
                        .fill(i <= step ? RB.accent : RB.fill)
                        .frame(height: 4)
                }
            }

            Text("\(step)/\(totalSteps)")
                .font(.caption)
                .foregroundStyle(RB.textMute)
                .frame(width: 28, alignment: .trailing)
        }
    }

    // ── Step content ───────────────────────────────────────────────────────

    @ViewBuilder
    private var stepContent: some View {
        switch currentKind {
        case .role:     roleStepView
        case .account:  accountStepView
        case .running:  runningStepView
        case .coaching: coachingStepView
        }
    }

    // Account step — Create your account
    private var accountStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepHeader(
                title: finishing == nil ? "Create your account" : "Your name",
                subtitle: role == .coach ? "Athletes see this name." : "Your coach sees this name.")

            VStack(alignment: .leading, spacing: 6) {
                RBLabel("Full name")
                TextField("", text: $name)
                    .limit($name, to: TextLimit.personName)
                    .textContentType(.name)
                    .foregroundStyle(.white)
                    .rbField()
                    .accessibilityLabel("Full name")
                    .onChange(of: name) { error = nil }
            }

            if finishing != nil {
                EmptyView()
            } else if let provider {
                HStack {
                    Text("Signing up with \(provider.label)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Use email instead") { self.provider = nil }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(RB.accent)
                }
                .padding(14)
                .rbCard()
            } else {
                ProviderButtons(dividerBelow: "or with email") { choose($0) }
                emailFields
            }

            termsAgreement
        }
    }

    private var emailFields: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                RBLabel("Email")
                TextField("", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)
                    .rbField()
                    .accessibilityLabel("Email address")
            }

            VStack(alignment: .leading, spacing: 6) {
                RBLabel("Password")
                SecureField("At least 6 characters", text: $password)
                    .textContentType(.newPassword)
                    .foregroundStyle(.white)
                    .rbField()
                    .accessibilityLabel("Password, at least 6 characters")
            }
        }
    }

    /// Pick Apple or Google for the account, then move on to the running step.
    private func choose(_ p: SignInProvider) {
        error = nil
        if name.trimmingCharacters(in: .whitespaces).isEmpty {
            error = "Enter your name first."
        } else if !agreedToTerms {
            error = "Agree to the Terms and Privacy Policy below first."
        } else {
            provider = p
            advance()
        }
    }

    /// Required checkbox. Tapping the row toggles it; the links open the docs.
    private var termsAgreement: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { agreedToTerms.toggle() } label: {
                Image(systemName: agreedToTerms ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(agreedToTerms ? RB.accent : RB.textMute)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("I agree to the Terms and Conditions and Privacy Policy")
            .accessibilityAddTraits(agreedToTerms ? .isSelected : [])

            VStack(alignment: .leading, spacing: 6) {
                Text("I agree to the Terms & Conditions and Privacy Policy. RecBuddy has zero tolerance for abusive or objectionable content — you can report or block anyone from chat.")
                    .font(.footnote)
                    .foregroundStyle(RB.textMute)
                    .onTapGesture { agreedToTerms.toggle() }
                HStack(spacing: 16) {
                    Button("Read the Terms") { showTerms = true }
                    Link("Privacy Policy", destination: URL(string: "https://recbuddy.app/privacy")!)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(RB.accent)
            }
        }
        .onChange(of: agreedToTerms) { error = nil }
        .sheet(isPresented: $showTerms) {
            NavigationStack {
                TermsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showTerms = false }.foregroundStyle(RB.accent)
                        }
                    }
                    .toolbarColorScheme(.dark, for: .navigationBar)
            }
        }
    }

    // Running step — Your running (+ editable goal race when an invite set one)
    private var runningStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepHeader(
                title: "Your running",
                subtitle: "This helps a coach tailor your plan.")

            codeField

            // Goal race name — coach's value is the default; the athlete's
            // edit wins (synced to the plan right after the invite is redeemed).
            if codeResolved, inviteGoalRace != nil {
                VStack(alignment: .leading, spacing: 6) {
                    RBLabel("Goal race")
                    TextField("", text: $goalRace)
                        .limit($goalRace, to: TextLimit.raceName)
                        .foregroundStyle(.white)
                        .rbField()
                        .accessibilityLabel("Goal race")
                    Text("Set by your coach — edit it if it's not quite right.")
                        .font(.caption)
                        .foregroundStyle(RB.textFaint)
                }
            }

            // Experience level (4 radio cards)
            VStack(alignment: .leading, spacing: 10) {
                RBLabel("Experience level")
                ExperienceLevelCard(
                    title: "New to running",
                    subtitle: "Just getting started",
                    value: "new",
                    selected: $experienceLevel)
                ExperienceLevelCard(
                    title: "Returning",
                    subtitle: "Getting back into it",
                    value: "returning",
                    selected: $experienceLevel)
                ExperienceLevelCard(
                    title: "Experienced",
                    subtitle: "Run regularly",
                    value: "experienced",
                    selected: $experienceLevel)
                ExperienceLevelCard(
                    title: "Competitive",
                    subtitle: "Racing to win",
                    value: "competitive",
                    selected: $experienceLevel)
            }

            // Primary goal
            VStack(alignment: .leading, spacing: 10) {
                RBLabel("Primary goal")
                LazyVGrid(columns: ChoiceChip.columns, spacing: 10) {
                    ForEach(AthleteGoal.all) { goal in
                        ChoiceChip(label: goal.label, icon: goal.icon, isSelected: primaryGoal == goal.value) { primaryGoal = goal.value }
                    }
                }
            }
        }
    }

    // Role step — athlete or coach
    private var roleStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepHeader(title: "How will you use RecBuddy?", subtitle: "You can do both later.")
            VStack(spacing: 12) {
                roleCard(.athlete, name: "Athlete", detail: "Follow a plan and log your training.")
                roleCard(.coach, name: "Coach", detail: "Build plans and coach your athletes.")
            }
        }
    }

    private func roleCard(_ value: Role, name: String, detail: String) -> some View {
        let isSelected = role == value
        return Button { role = value } label: {
            VStack(alignment: .leading, spacing: 4) {
                WordmarkText(name, isLime: isSelected)
                Text(detail).font(.subheadline).foregroundStyle(RB.textMute)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glass(in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? RB.accent : RB.line, lineWidth: isSelected ? 1.5 : 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name). \(detail)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    // Coaching step — what they coach
    private var coachingStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepHeader(title: "Your coaching", subtitle: "Athletes see this when they look for a coach.")
            CoachingQuestions(profile: $coaching)
        }
    }

    /// Optional. A match fills in the goal race the coach entered.
    private var codeField: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                RBLabel("Coach's invite code (optional)")
                TextField("", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)
                    .rbField()
                    .accessibilityLabel("Coach invite code")
                    .onChange(of: code) { _, newValue in
                        // Reset resolved state on any change
                        codeResolved = false
                        coachName = ""
                        error = nil
                        resolveTask?.cancel()
                        let trimmed = newValue.trimmingCharacters(in: .whitespaces).uppercased()
                        guard trimmed.count >= 4 else { return }
                        // Debounce 700 ms then resolve
                        resolveTask = Task {
                            try? await Task.sleep(for: .milliseconds(700))
                            guard !Task.isCancelled else { return }
                            await resolve(trimmed: trimmed)
                        }
                    }
            }

            // Inline match banner — coach + the goal they set for you
            if codeResolved {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RB.accent)
                        (Text("Code matches ")
                            + Text("Coach \(coachName)").bold())
                            .foregroundStyle(.white)
                    }
                    if let inviteGoalSummary {
                        Text("Your goal: \(inviteGoalSummary)")
                            .foregroundStyle(RB.textMute)
                            .padding(.leading, 28)
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass(in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(RB.accent.opacity(0.4), lineWidth: 1)
                )
            }
        }
    }

    // ── Pinned bottom button ───────────────────────────────────────────────

    @ViewBuilder
    private var pinnedButton: some View {
        if step < totalSteps {
            Button("Continue ›") { advance() }
                .buttonStyle(VoltButtonStyle())
                .disabled(!currentStepValid)
                .accessibilityLabel("Continue to step \(step + 1)")
        } else {
            VStack(spacing: 12) {
                Button(busy ? (finishing == nil ? "Creating account…" : "Setting up…") : role == .coach ? "Start coaching ›" : "Start training ›") {
                    Task { await signUp() }
                }
                .buttonStyle(VoltButtonStyle())
                .disabled(busy || !currentStepValid)
                .accessibilityLabel(role == .coach ? "Start coaching" : "Start training")
            }
        }
    }

    // ── Sent confirmation screen ───────────────────────────────────────────

    private var sentScreen: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 20) {
                Image(systemName: "envelope.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(RB.accent)
                    .accessibilityHidden(true)
                Text(emailSent ? "Check your email" : "Confirm your email")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text(emailSent
                     ? "We sent a confirmation link to \(email). Confirm it, then come back and sign in."
                     : "Your account is ready, but it needs a confirmation link sent to \(email).")
                    .font(.subheadline)
                    .foregroundStyle(RB.textMute)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 36)

            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.top, 16)
            }

            Spacer()

            VStack(spacing: 14) {
                Button(busy ? "Sending…" : emailSent ? "Resend email" : "Send email") {
                    Task { await resend() }
                }
                .buttonStyle(VoltButtonStyle(prominent: false))
                .disabled(busy)
                .accessibilityLabel(emailSent ? "Resend confirmation email" : "Send confirmation email")

                Button("Go to sign in") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RB.accent)
                    .accessibilityLabel("Go to sign in")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
    }

    // ── Existing-account screen ────────────────────────────────────────────
    // The email already belongs to an account (e.g. a coach going dual-role):
    // no second account is created and no email is sent — say so plainly and
    // route to sign-in. The typed invite code stays queued and is applied
    // automatically on that sign-in.

    private var existingAccountScreen: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 20) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 64))
                    .foregroundStyle(RB.accent)
                    .accessibilityHidden(true)
                Text("You already have an account")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("\(email) is already registered. Sign in with that account's password — no new account or confirmation email is needed.")
                    .font(.subheadline)
                    .foregroundStyle(RB.textMute)
                    .multilineTextAlignment(.center)
                if role == .athlete, !code.isEmpty {
                    Text("Your invite code is saved and will be applied the moment you sign in.")
                        .font(.footnote)
                        .foregroundStyle(RB.textFaint)
                        .multilineTextAlignment(.center)
                }
                if role == .coach {
                    Text("If it doesn't coach yet, tap the add-person icon at the top right of your calendar, then Start coaching.")
                        .font(.footnote)
                        .foregroundStyle(RB.textFaint)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 36)

            Spacer()

            VStack(spacing: 14) {
                Button("Go to sign in") { dismiss() }
                    .buttonStyle(VoltButtonStyle())
                    .accessibilityLabel("Go to sign in")

                Button("Use a different email") { existingAccount = false }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RB.textMute)
                    .accessibilityLabel("Use a different email")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
    }

    // ── Helpers ────────────────────────────────────────────────────────────

    private func stepHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title2.bold())
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(RB.textMute)
        }
    }

    private func goBack() {
        error = nil
        if step > 1 {
            step -= 1
        } else if finishing != nil {
            Task { await session.signOut() }
        } else {
            dismiss()
        }
    }

    private func advance() {
        error = nil
        step += 1
    }

    // ── Network actions ────────────────────────────────────────────────────

    /// Resolve an invite code — called from the debounce on the code step.
    /// A match auto-populates the rest of the wizard from what the coach
    /// entered (name, goal race) — all still editable by the athlete.
    private func resolve(trimmed: String) async {
        busy = true; error = nil
        do {
            let rows: [InvitePreview] = try await Supa.shared
                .rpc("resolve_invite", params: ["p_code": trimmed]).execute().value
            if let hit = rows.first {
                coachName = hit.coachName
                coachInitials = hit.coachInitials
                inviteGoalRace = hit.goalRace
                inviteGoalSummary = [hit.goalRace, hit.goalDistance, hit.goalTime]
                    .compactMap { $0 }.filter { !$0.isEmpty }
                    .joined(separator: " · ")
                if inviteGoalSummary?.isEmpty == true { inviteGoalSummary = nil }
                // Prefill without clobbering anything the athlete already typed.
                if name.trimmingCharacters(in: .whitespaces).isEmpty, let n = hit.athleteName {
                    name = n
                }
                if goalRace.trimmingCharacters(in: .whitespaces).isEmpty, let g = hit.goalRace {
                    goalRace = g
                }
                codeResolved = true
            } else {
                error = "That code is invalid, used, or expired."
            }
        } catch let e as PostgrestError where e.code == "PT429" {
            // Server-side lookup limit (rate_limit_lookups migration).
            self.error = e.message
        } catch {
            self.error = "Could not check the code — are you online?"
        }
        busy = false
    }

    /// Submit sign-up with all wizard data, including experience + goal metadata.
    private func signUp() async {
        if let finishing { await finish(finishing); return }
        if role == .coach { await signUpToCoach(); return }
        busy = true; error = nil
        let trimmedCode = code.trimmingCharacters(in: .whitespaces).uppercased()
        do {
            queueInvite(trimmedCode)
            if let provider {
                // The provider verified the email, so the invite redeems on this
                // first sign-in and the session pipeline replaces this screen.
                try await session.signIn(with: provider, profile: .init(
                    name: name.trimmingCharacters(in: .whitespaces),
                    experienceLevel: experienceLevel ?? "new",
                    primaryGoal: primaryGoal ?? "fit"))
                return
            }
            let res = try await Supa.shared.auth.signUp(
                email: email.trimmingCharacters(in: .whitespaces),
                password: password,
                data: [
                    "name": .string(name.trimmingCharacters(in: .whitespaces)),
                    "experience_level": .string(experienceLevel ?? "new"),
                    "primary_goal": .string(primaryGoal ?? "fit"),
                    "terms_accepted_at": .string(ISO8601DateFormatter().string(from: Date()))
                ],
                redirectTo: Self.confirmRedirect)
            // Existing account (e.g. a coach going dual-role): GoTrue returns
            // 200 with EMPTY identities and sends no email — waiting on a
            // confirmation that will never come stranded users. Say so and
            // route to sign-in (pendingInviteCode stays queued and is applied
            // there). Product call: the signup API exposes this signal to any
            // direct caller anyway, and coach-web's signup already says it —
            // the in-app message adds no meaningful enumeration surface.
            if res.user.identities?.isEmpty ?? false {
                existingAccount = true
            } else {
                emailSent = true; sent = true
            }
        } catch {
            session.pendingInviteCode = nil
            session.pendingGoalRace = nil
            if let provider {
                busy = false
                if !ProviderAuth.isCancel(error) {
                    self.error = "Couldn't sign up with \(provider.label). Please try again."
                }
                return
            }
            self.error = error.localizedDescription.lowercased().contains("already registered")
                ? "That email is already registered — try signing in instead."
                : "Could not create the account. Check your details and try again."
        }
        busy = false
    }

    /// Saves the answers of someone whose account already exists. SessionStore
    /// then opens the app and redeems the invite code, if there is one.
    private func finish(_ profile: Profile) async {
        error = role == .coach ? coaching.problem : nil
        guard error == nil else { return }
        busy = true
        struct Answers: Encodable { let name: String; let experience_level, primary_goal: String? }
        do {
            try await Supa.shared.from("profiles")
                .update(Answers(name: name.trimmingCharacters(in: .whitespaces),
                                experience_level: role == .athlete ? experienceLevel : nil,
                                primary_goal: role == .athlete ? primaryGoal : nil))
                .eq("id", value: profile.id).execute()
            if role == .coach { try await CoachSignup.addCoaching(coaching) }
            else { queueInvite(code.trimmingCharacters(in: .whitespaces).uppercased()) }
            try await Registration.finish()
            // Stay busy: this screen is replaced once the account reloads.
        } catch {
            // The language filter and coach sign-up say what's wrong in words meant for people.
            let said = (error as? PostgrestError)?.message
            self.error = (error as? CoachSignup.Refused)?.message
                ?? (said?.contains("isn't allowed") == true ? said : "We couldn't save that. Check your connection and try again.")
            busy = false
        }
    }

    private func signUpToCoach() async {
        error = coaching.problem
        guard error == nil else { return }
        busy = true
        defer { busy = false }
        let fullName = name.trimmingCharacters(in: .whitespaces)
        do {
            if let provider {
                // SessionStore sends the coaching answers once the account exists.
                try await session.signIn(with: provider, profile: .init(name: fullName), coaching: coaching)
                return
            }
            // An ordinary account, like an athlete's. SessionStore adds coaching
            // on the first sign-in, which needs the email confirmed.
            let res = try await Supa.shared.auth.signUp(
                email: email.trimmingCharacters(in: .whitespaces), password: password,
                data: ["name": .string(fullName), "coaching": coaching.waiting,
                       "terms_accepted_at": .string(ISO8601DateFormatter().string(from: Date()))],
                redirectTo: Self.confirmRedirect)
            // No email goes out for an address that already has an account (see signUp).
            if res.user.identities?.isEmpty ?? false { existingAccount = true } else { emailSent = true; sent = true }
        } catch {
            if let provider {
                if !ProviderAuth.isCancel(error) { self.error = "Couldn't sign up with \(provider.label). Please try again." }
                return
            }
            self.error = error.localizedDescription.lowercased().contains("already registered")
                ? "That email is already registered. Try signing in instead."
                : "We couldn't create the account. Check your details and try again."
        }
    }

    /// The invite code is redeemed on first sign-in (SessionStore). The
    /// athlete's goal-race edit WINS over the invite's default: queue it;
    /// SessionStore applies it right after the redeem seeds the plan.
    private func queueInvite(_ trimmedCode: String) {
        guard role == .athlete, !trimmedCode.isEmpty else { return }
        session.pendingInviteCode = trimmedCode
        let editedRace = goalRace.trimmingCharacters(in: .whitespaces)
        if !editedRace.isEmpty, editedRace != inviteGoalRace {
            session.pendingGoalRace = editedRace
        }
    }

    /// Where confirmation links land. A resend must pass it too: without it the
    /// link falls back to the Site URL, which is the coach web app.
    private static let confirmRedirect = (Bundle.main.object(forInfoDictionaryKey: "EmailConfirmRedirect") as? String)
        .flatMap(URL.init(string:)) ?? URL(string: "https://recbuddy.app/confirmed")

    private func resend() async {
        busy = true; error = nil
        do {
            try await Supa.shared.auth.resend(
                email: email.trimmingCharacters(in: .whitespaces),
                type: .signup,
                emailRedirectTo: Self.confirmRedirect)
            emailSent = true
        } catch { self.error = "We couldn't send the email. Try again in a minute." }
        busy = false
    }
}
