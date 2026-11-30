# Google and Apple sign-in, linked to one account

## Intent

A person should reach the same RecBuddy profile whichever way they sign in:
email and password, Google, or Apple. Today only email and password exist, and
the coach web login has a dead "Continue with Google" button. Phone sign-in is
deferred to a later feature.

## Goals

- Athlete iOS app: "Sign in with Apple" and "Continue with Google" on the sign-in
  screen and on the account step of the signup wizard.
- Coach web: the same two buttons on the login and signup pages.
- One account per person. Signing in with Google or Apple when the provider's
  verified email matches an existing account opens that account (Supabase links
  identities with the same verified email automatically).
- Settings on both apps lists the sign-in methods and lets a signed-in person
  connect or disconnect Google and Apple. This covers the case automatic linking
  misses: Apple "Hide My Email" relay addresses, or a Google account on a
  different email.
- Account deletion works for people who have no password (App Store 5.1.1(v)),
  and revokes the Apple token when the account used Sign in with Apple.
- Legal docs disclose the sign-in providers (release gate in CLAUDE.md).

## Non-goals

- Phone number sign-in (deferred).
- Google sign-in through Google's iOS SDK. The web OAuth flow inside the app
  (ASWebAuthenticationSession) needs no extra dependency.

## Anti-goals

- Two accounts for one person because they used a different button.
- A path that creates an account without the person agreeing to the Terms.
- A hijacked session deleting an account without re-verifying the person.

## How it works

### Providers
- **Apple on iOS** is native: `ASAuthorizationAppleIDProvider` with a SHA-256
  nonce, then `auth.signInWithIdToken(provider: .apple)`. Apple sends the name
  only on the first authorization, so the app writes it to the profile then.
- **Google on iOS** uses `auth.signInWithOAuth(provider: .google)` with the
  `recbuddy://login-callback` redirect.
- **Both on web** use `supabase.auth.signInWithOAuth` with a redirect back to the
  page that started it.
- `config.toml` enables Apple locally for the native iOS flow (bundle ID, no
  secret). Google stays off locally until someone sets its env vars, because
  the CLI won't start without a client ID. Hosted projects are configured in
  the Supabase dashboard.
- `enable_manual_linking = true` so Settings can connect a provider.
- Both apps read `/auth/v1/settings` and show a button (and its divider and
  terms line) only for providers the backend has on. A button for a provider
  that's off would land on Supabase's raw "provider is not enabled" page.

### New accounts
- `handle_new_user` takes the name from `name`, then `full_name` (what Google
  and Apple send), then the email prefix.
- **iOS sign-in screen:** a first-time Google or Apple user becomes a solo
  athlete, the same as "Sign up solo". The buttons carry the line "By
  continuing you agree to the Terms and Privacy Policy".
- **iOS signup wizard:** the account step offers the two buttons in place of
  email and password. The wizard queues the invite code, goal race, experience
  level, and primary goal before the sign-in. After sign-in, the session store
  redeems the code (provider emails are already verified) and writes the
  experience level and goal to the profile.
- **Coach web signup:** "Sign up with Google or Apple" returns to `/signup`
  signed in. The page then asks only for a coaching title and the captcha, and
  calls `coach-signup` with the caller's token in `{ sso: true }` mode. The
  function makes an account created in the last 30 minutes with no athlete
  data coach-only (matching email signup). Otherwise it adds the coach role, as
  the password path does today.
- **Coach web login:** a Google or Apple user who isn't a coach sees "This
  account isn't a coach account yet" with "Finish coach signup" and "Sign out".

### Settings: sign-in methods
- Shows Email (with "Set a password" for accounts without one, which sends the
  existing reset email), Google, and Apple, each Connected or not.
- Connect: Google through `linkIdentity` OAuth; Apple through native
  `linkIdentityWithIdToken` on iOS and OAuth on web.
- Disconnect: `unlinkIdentity`, offered only when another identity remains.
- The existing "Change password" form shows only when the account has an email
  identity.

### Account deletion
- `delete-account` accepts either `{ password }` (unchanged) or a fresh sign-in:
  the caller's `last_sign_in_at` within the last 10 minutes. A stolen session
  can't produce a fresh sign-in without the person's Google or Apple account.
- iOS asks for the password when the account has an email identity. Otherwise
  it re-runs Apple or Google sign-in first. When Apple is linked it always runs
  Sign in with Apple and sends the authorization code.
- With `apple_authorization_code` and the Apple key secrets set
  (`APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_CLIENT_ID`), the
  function exchanges the code and calls Apple's `/auth/revoke` before deleting.
  Revocation failure is logged and does not block deletion.
- Web: the password when there is one; otherwise "Verify with Google/Apple"
  redirects through the provider and returns to the settings delete step.

### Legal
Privacy Policy "Account information" adds sign-in providers (what Google and
Apple share: name, email, a provider user ID; Apple relay addresses). It's
updated in all three places with a new date. App Store label is unchanged (email,
name, user ID are already declared).

## Manual setup (owner)
1. Apple Developer: enable Sign in with Apple on `app.recbuddy.athlete`; create a
   Services ID for web (return URL `https://<project>.supabase.co/auth/v1/callback`);
   create a Sign in with Apple key (.p8); register `recbuddy.app` sending domains
   in "Sign in with Apple for Email Communication" so relay addresses receive mail.
2. Google Cloud: OAuth consent screen and a Web client with the Supabase callback.
3. Supabase dashboard (dev and prod): enable Apple with client IDs
   `app.recbuddy.web,app.recbuddy.athlete` (Services ID first: the web OAuth flow
   uses the first ID) and the secret JWT from the key, which expires after at most
   6 months; enable Google; add `recbuddy://login-callback` and the web origins to
   redirect URLs; turn on manual linking.
4. Edge function secrets for Apple revocation.
5. The Apple secret lasts at most six months. The "Renew Apple sign-in
   secret" workflow renews it for dev and prod on the 1st of each month, using
   the `APPLE_SIWA_KEY` (the .p8's contents) and `SUPABASE_ACCESS_TOKEN` GitHub
   secrets. To renew by hand: `npm run apple:secret -- --key <path to .p8> --apply`.
