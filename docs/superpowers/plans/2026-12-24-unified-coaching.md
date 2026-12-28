# Unified Coaching Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let coaches use the iPhone app to see their athletes and plan workouts, let athletes add their own, and enforce who may change what in the database.

**Architecture:** Postgres owns every permission through one function, `can_edit_workout`, which both apps read as a computed field. The iPhone gets one shared calendar that takes the person being viewed, wrapped by an owner-only layer for Health and the widget. The website keeps its queries and gains the same rules.

**Tech Stack:** Supabase (Postgres, RLS, Deno edge functions), SwiftUI on iOS 17, React 18 with TanStack Query and Tailwind v4, Vitest, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-24-unified-coaching-design.md`. Mockups are beside it. The spec wins over the mockups, and over this plan.

## Global Constraints

- Work in `/Users/kevinzhao/Documents/CodingProject/RecBuddy-unified` on `feat/unified-coaching`. One PR into `dev`, merged with a normal merge commit. Ask Kevin before any push, PR, deploy, or prod access.
- Commit with explicit pathspecs, Conventional Commits, and the session's attribution line.
- Never reset or seed the shared local database. Apply migrations with `npx supabase migration up --local`. Tests create their own users.
- New tables have RLS. Privileged functions are `security definer set search_path = public, pg_temp`, revoked from `public` and `anon`, and granted to `authenticated`.
- iOS 1.1 and 1.2 must keep working. Don't rename or drop a column, RPC, parameter, or return column they use.
- iOS deployment target 17.0. Copy the three gitignored `Config.*.xcconfig` files into the worktree, then run `xcodegen generate` after adding files.
- Web: no `supabase` calls in components, Tailwind tokens only, icons not emoji for controls. Celebration emojis are content, so they are allowed.
- In-app text follows `~/.claude/writing/writing.md`. Colors come from `RB` (iOS) and `theme.css` (web).
- Default titles, verbatim: Easy Run, Long Run, Intervals, Tempo Run, Recovery Run, Cross Training, Rest Day, Other.
- The race ring, header photo, and Health sync button are 40 points.

**Commands used below**

| Name | Command |
|---|---|
| DB | `npx supabase migration up --local && npm test -- <file>`, from the repo root, with OrbStack and `npm run db:start:lean` running |
| WEB | `npm test -- <file>`, from `apps/coach-web` |
| IOS | `xcodebuild test -project RecBuddy.xcodeproj -scheme "RecBuddy Dev" -destination "id=C80BC8CA-8D92-405F-8CC4-7A85E406C954" -only-testing:RecBuddyTests/<Suite>`, from `apps/athlete-ios` |

"Run red" means the new test fails because the behavior is missing. "Run green" means it passes and the rest of that suite still passes.

## Review Focus

1. **A refused save looks like success.** RLS drops a refused update without an error. Both apps must treat zero changed rows as a failure. Pinned in Tasks 3 and 6.
2. **A `unique` constraint on `plans.athlete_id` breaks the live website.** PostgREST would return `plans` as an object instead of a list in the roster query. Use a unique index, never a constraint. Pinned in Task 2.
3. **Coach's data lands on an athlete.** Opening an athlete's calendar must not sync Health or write the widget. Pinned in Task 9.
4. **Creator names leak.** `created_by_name` must not reveal a profile to someone who can't read the workout, even from a forged row. Pinned in Task 1.
5. **Slow taps and lost access.** A double tap on Save must not add two workouts, and a coach removed mid-edit gets a clear message. Pinned in Task 13.

## Plan-level decisions

These settle details the spec leaves open.

- Copies made while editing are new workouts, so they belong to whoever made them.
- `update_my_goal` creates the plan when there isn't one. Otherwise a person with no coach can't set a race goal.
- Unblocking a coach restores the link and role as today. **Can edit workouts I add** comes back off.
- Celebrations are read through RPCs. Only the athlete can select the table directly, which live rain needs.

## File Structure

**Database** (`supabase/migrations/`): `20261226100000_workout_rules.sql`, `20261226110000_one_plan.sql`, `20261226120000_save_workout.sql`, `20261226130000_team_rules.sql`, `20261226140000_coach_settings.sql`, `20261226150000_my_athletes.sql`, `20261226160000_celebrations.sql`. Tests go in `supabase/tests/`, one file per migration.

`coach_settings` is needed by `can_edit_workout`, so Task 1 creates that table and Task 5 adds its validation and access tests.

**iOS** (`apps/athlete-ios/RecBuddy/`)

| Path | Responsibility |
|---|---|
| `App/AppTab.swift` | Tab names, order, and landing rule |
| `App/TabPager.swift` | Swiping between tabs that stay loaded |
| `Lib/CalendarPerson.swift` | Whose calendar this is, and the viewer's access |
| `Lib/RaceCountdown.swift` | Days left, progress, and window |
| `Lib/WorkoutDraft.swift` | Form state: title rule, solving, days |
| `Lib/WorkoutsAPI.swift`, `Lib/TeamAPI.swift`, `Lib/CoachSettingsAPI.swift`, `Lib/CelebrationsAPI.swift` | One server boundary each, with an injectable client |
| `Stores/AthletesStore.swift`, `Stores/CoachSettingsStore.swift`, `Stores/CelebrationsStore.swift` | Observable state |
| `Views/Calendar/PersonCalendarView.swift` | The shared calendar |
| `Views/Calendar/OwnCalendarScreen.swift`, `AthleteCalendarScreen.swift` | The two wrappers |
| `Views/Calendar/CalendarHeader.swift`, `MonthGridView.swift` | Pieces split from `CalendarView.swift`, which is deleted |
| `Views/Components/RaceRing.swift`, `PersonAvatar.swift` | Shared pieces |
| `Views/Workout/WorkoutFormView.swift`, `DialSheets.swift`, `DayPickerSheet.swift` | Add and edit |
| `Views/Athletes/AthletesView.swift`, `InviteAthleteSheet.swift` | Athletes tab |
| `Views/Coaches/TeamListView.swift`, `CoachDetailView.swift` | Used by both coach and athlete |
| `Views/Settings/*` | Settings list, its pages, and Coach settings |
| `Views/Celebrations/CelebrateBar.swift`, `CelebrationBadges.swift`, `EmojiRain.swift` | Celebrations |

**Edge functions:** `supabase/functions/notify-celebration/index.ts`, plus helpers in `notify-message/recipients.ts`.

**Web** (`apps/coach-web/src/`): `lib/workoutTitle.ts`, `lib/queries/celebrations.ts`, `features/editor/CelebrateBar.tsx`, and edits to existing files.

---

## Step 1: Database rules and website changes

### Task 1: Who can change a workout

**Files:** Create `20261226100000_workout_rules.sql`, `supabase/tests/workout_rules.test.ts`. Modify `supabase/tests/rls.test.ts` where it expects a coach to write `workout_actuals`.

**Interfaces — Produces:**
- `workouts.created_by uuid null references profiles on delete set null`, `workouts.created_by_coach boolean null`
- `coach_athlete.can_edit_athlete_workouts boolean not null default false`
- `coach_settings(coach_id uuid primary key references profiles on delete cascade, athletes_can_edit boolean not null default false, celebration_emojis text[] not null default '{🎉}', race_window_weeks int default 2)`
- `is_head_coach_of(_athlete uuid) returns boolean`
- Computed fields `can_edit_workout(workouts) returns boolean` and `created_by_name(workouts) returns text`

- [ ] **Step 1: Write the failing tests.** Build a team with the service client: head Dani (admin), assistant Marcus (edit), Lena (read), athlete Maya. Insert workouts through each person's own client. A `tryEdit(client, id)` helper updates `note` and returns the number of rows from `.select('id')`.

| Test name | Expect |
|---|---|
| `a coach with edit changes another coach's workout` | Marcus edits Dani's: 1 row |
| `a read coach changes nothing` | Lena: 0 rows |
| `an athlete can't change a coach's workout` | 0 rows, and delete leaves it in place |
| `the planning coach's switch lets the athlete in` | Dani's `athletes_can_edit = true`: Maya edits Dani's (1), not Marcus's (0) |
| `a coach can't change an athlete's workout until allowed` | Dani 0. Link switch on: 1. Switch on with Read: 0 |
| `older workouts follow the head coach` | Both creator columns null: Maya 0. Dani's switch on: 1. No head coach: 1 |
| `a departed coach's workout is the athlete's` | Remove Marcus's link: Maya edits his workout |
| `a deleted coach's workout is the athlete's` | Delete Marcus's auth user: `created_by` null, `created_by_coach` true, Maya edits |
| `a self-coached person edits everything of their own` | 1 row each |
| `nobody changes a completed workout` | `status = 'done'`: edit, move, and delete change 0 rows for athlete and head. After `mark_workout_status(id, 'planned')`: 1 row |
| `creator fields can't be set or changed` | Insert claiming another `created_by` records the caller. Updating either column errors |
| `a workout can't move to another athlete` | Updating `athlete_id` errors |
| `only the athlete writes logged runs` | Dani's insert and update on `workout_actuals` fail. Maya's succeed |
| `creator names stay private` | Maya reads "Dani" by computed field. A stranger's `rpc('created_by_name')` with a forged row returns null |

- [ ] **Step 2: Run red.** DB `supabase/tests/workout_rules.test.ts`. Expected: failures on the missing columns.
- [ ] **Step 3: Implement the migration.** The decision function fixes the rule order:

```sql
create function can_edit_workout(w workouts) returns boolean
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_decider uuid;
begin
  if auth.uid() is null or w.status = 'done' then return false; end if;
  if auth.uid() <> w.athlete_id then
    return coach_can_edit(w.athlete_id)
       and (w.created_by_coach is distinct from false
            or exists (select 1 from coach_athlete where athlete_id = w.athlete_id
                       and coach_id = auth.uid() and can_edit_athlete_workouts));
  end if;
  if w.created_by_coach is false then return true; end if;
  if w.created_by_coach then
    select coach_id into v_decider from coach_athlete
     where athlete_id = w.athlete_id and coach_id = w.created_by;
  else
    select coach_id into v_decider from coach_athlete
     where athlete_id = w.athlete_id and relationship = 'head' limit 1;
  end if;
  if v_decider is null or v_decider = w.athlete_id then return true; end if;
  return coalesce((select athletes_can_edit from coach_settings where coach_id = v_decider), false);
end $$;
```

  - Replace `workouts_coach_write` with separate insert, update, and delete policies. Insert: `athlete_id = auth.uid() or coach_can_edit(athlete_id)`. Update and delete: `using (can_edit_workout(workouts))`. Update's `with check` is the insert rule plus `status <> 'done'`, so only the RPC completes a workout. Insert also refuses `status = 'done'`.
  - Trigger `workouts_creator`, before insert or update. On insert with a signed-in user, set `created_by = auth.uid()` and `created_by_coach = (auth.uid() <> athlete_id)`. With no signed-in user (service role), keep what was given. On update, raise if `athlete_id` or `created_by_coach` changes, or if `created_by` changes, except to null once that profile no longer exists.
  - `created_by_name` looks the workout up by `id` and returns a name only if the caller is the athlete or `is_coach_of(athlete_id)`.
  - Replace `actuals_write` with an athlete-only rule. Keep its check that the workout belongs to the same athlete.
  - `coach_settings`: RLS lets a coach select, insert, and update only their own row. Add `block_suspended_writes` to it, and to `workouts` and `plans` if they lack it.
- [ ] **Step 4: Run green,** then the full `npm test`. A test that asserted the old coach write on `workout_actuals` now asserts a refusal.
- [ ] **Step 5: Commit** `feat(supabase): decide who can change a workout in one place`.

### Task 2: One plan per athlete

**Files:** Create `20261226110000_one_plan.sql`, `supabase/tests/one_plan.test.ts`. Modify `apps/coach-web/src/lib/queries/plan.ts:71-78` and `plan.test.ts`.

**Interfaces — Produces:** `ensure_plan(p_athlete_id uuid) returns uuid`

- [ ] **Step 1: Write the failing tests:** `two people adding a first plan at once get one plan` (parallel `ensure_plan` calls return the same id); `a stranger can't create a plan`; `a read coach can't create a plan`; `the roster query still gets plans as a list` (`Array.isArray` on `profiles.select('*, plans(*)')`); `an invite fills a missing race`; `an invite never replaces the athlete's race`; `a person with no plan can set a race goal`. In `plan.test.ts`: `getOrCreatePlanId reads the plan another person just created` (insert fails with code `23505`, second select returns it).
- [ ] **Step 2: Run red** in both suites.
- [ ] **Step 3: Implement.**
  - `create unique index plans_one_per_athlete on plans (athlete_id)`, with a comment explaining why it isn't a constraint. Drop the old plain index.
  - `ensure_plan` allows the athlete or `coach_can_edit`. It inserts with `on conflict (athlete_id) do nothing`, then selects. For the athlete's own plan it also sets `is_athlete = true`.
  - `redeem_invite`: after the plan insert, update the race fields only `where goal_race is null and goal_date is null`. The rest is unchanged from `20260719120000`.
  - `update_my_goal`: call `ensure_plan(auth.uid())` first, and drop the "no plan yet" error.
- [ ] **Step 4: Run green.**
- [ ] **Step 5: Commit** `feat(supabase): keep one plan per athlete`.

### Task 3: Save a workout to several days

**Files:** Create `20261226120000_save_workout.sql`, `supabase/tests/save_workout.test.ts`.

**Interfaces — Consumes:** Tasks 1 and 2. **Produces:** `save_workout(p_athlete_id uuid, p_days date[], p_fields jsonb, p_workout_id uuid default null) returns setof workouts`. `p_fields` keys: `type`, `title`, `dist`, `pace`, `est_minutes`, `dur`, `note`, `sets`.

- [ ] **Step 1: Write the failing tests:** `adds an independent copy on each day`; `an athlete's first workout creates their plan`; `editing keeps the original when its day is still selected`; `editing moves the original to the earliest selected day` (id moves, other days get copies); `copies belong to the person who made them`; `a refused edit raises and saves nothing` (message `you can't change this workout`, no copies left); `one bad day saves nothing`; `rejects no days, more than 62 days, and an empty title`; `a rest day is saved with status rest`.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement** as `security invoker`, so RLS stays the only rule. Sort and de-duplicate the days. Status is `rest` for type `rest`, otherwise `planned`. Raise when the update returns no row.
- [ ] **Step 4: Run green.**
- [ ] **Step 5: Commit** `feat(supabase): save a workout to several days at once`.

### Task 4: Roles and access

**Files:** Create `20261226130000_team_rules.sql`, `supabase/tests/team_rules.test.ts`. Modify existing tests that let a non-head Admin change access or remove coaches.

**Interfaces — Produces:** `set_coach_role(p_coach_id uuid, p_athlete_id uuid, p_role text)`, `set_coach_can_edit_mine(p_coach_id uuid, p_allowed boolean)`. `get_team` also returns `can_edit_athlete_workouts boolean`. `set_coach_permission` keeps its signature.

- [ ] **Step 1: Write the failing tests:** `the head coach and the athlete can set access`; `another admin coach can't set access`; `only the head coach changes roles`; `a new head coach gets admin and the old one stays as an admin assistant`; `the athlete can name a head coach when there is none, and can't otherwise`; `a head coach can't demote themselves`; `there is never a second head coach`; `the athlete, the head coach, or the coach on the link can delete it`; `another admin can't delete a link`; `nobody inserts or updates coach_athlete directly`; `only the athlete sets the can-edit-mine switch`; `an admin coach can still invite another coach`.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** Drop `team_insert` and `team_update`. Rewrite `team_delete`. Add `create unique index coach_athlete_one_head on coach_athlete (athlete_id) where relationship = 'head'`. `set_coach_role` locks the athlete's links `for update`, then demotes before promoting. Drop and recreate `get_team` with the extra column last, and re-grant it.
- [ ] **Step 4: Run green,** including `admin_console`, `unblock_restore`, `link_requests`, and `invites`.
- [ ] **Step 5: Commit** `feat(supabase): head coach controls roles, athlete keeps access`.

### Task 5: Coach settings and the athlete list

**Files:** Create `20261226140000_coach_settings.sql`, `20261226150000_my_athletes.sql`, `supabase/tests/coach_settings.test.ts`, `supabase/tests/my_athletes.test.ts`.

**Interfaces — Produces:**
- `is_celebration_emoji(p text) returns boolean`, immutable
- `my_athletes()` returning `athlete_id uuid, name text, initials text, avatar_url text, relationship team_role, permission coach_permission, goal_race text, goal_date date, start_date date, plan_week int, plan_weeks int, unread boolean`

- [ ] **Step 1: Write the failing tests.**
  - Emoji accepts 🎉, ❤️, 👍🏽, 👨‍👩‍👧, 🇺🇸, 🏴󠁧󠁢󠁥󠁮󠁧󠁿, and 1️⃣. It rejects `''`, `a`, `7`, `🎉🎉`, `🎉 `, `hi🎉`, `<b>`, and a 41-byte string.
  - Settings: `a coach reads and writes only their own`; `a non-coach can't create a row`; `one to four emojis`; `the window is 1 to 4 or null`.
  - Athletes: `lists each linked athlete once with their race`; `leaves out the coach's own link`; `unread is true for the athlete's team message and one-to-one message`; `another coach's team message isn't unread`; `reading clears it`; `a non-coach gets nothing`.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** The emoji check is one anchored regex that allows a single symbol: a flag pair, a keycap, a tag flag, or a base symbol with an optional skin tone or variation selector, joined by U+200D. It also requires `octet_length(p) <= 40`. Use it in the `coach_settings` check constraint. `my_athletes` is one set-based query. It reuses `my_team_threads()` for team unread, and `thread_members.last_read_at` for active two-person chats.
- [ ] **Step 4: Run green.**
- [ ] **Step 5: Commit** `feat(supabase): coach settings and athlete list`.

### Task 6: Website follows the rules

**Files:** Create `lib/workoutTitle.ts` and its test. Modify `lib/types.ts`, `lib/queries/plan.ts`, `lib/queries/team.ts`, `features/plan-grid/WeekGrid.tsx`, `DayCard.tsx`, `MonthDayModal.tsx`, `features/editor/WorkoutEditor.tsx`, `WorkoutResults.tsx`, `features/team/TeamPopover.tsx`, `routes/CoachPage.tsx`, and their tests.

**Interfaces — Produces:** `Workout` gains `can_edit_workout: boolean`, `created_by_coach: boolean | null`, `created_by_name: string | null`. `defaultTitle(type: WorkoutType): string`. `titleAfterTypeChange(title: string, from: WorkoutType, to: WorkoutType): string`. `WORKOUT_SELECT = '*, can_edit_workout, created_by_name'`.

- [ ] **Step 1: Write the failing tests:** `a save that changes no rows throws` (also move and delete; message "You can't change this workout. Ask the person who planned it."); `a workout I can't edit can't be dragged or deleted, and opens read-only`; `it can still be copied by a coach with edit access`; `shows Planned by Dani Brooks`, `shows Added by Maya`, and `shows neither for older workouts`; `the title follows the type until it's typed over`; `a cleared title saves as the default`; `only the head coach sees role, access, and remove controls`; `making a new head coach asks first`.
- [ ] **Step 2: Run red.** WEB.
- [ ] **Step 3: Implement.** Use `WORKOUT_SELECT` in every workout read. Add `.select('id')` to update, move, and delete, and throw on an empty result. Pass `disabled: !workout.can_edit_workout` to `useDraggable`. `TeamPopover` takes `isHead` for controls and keeps `isAdmin` for inviting.
- [ ] **Step 4: Run green:** `npm test && npm run build && npm run lint`. In the browser, sign in as a head coach and an Admin assistant, and check a planned, an athlete-added, and a completed workout.
- [ ] **Step 5: Commit** `feat(coach-web): follow the new workout and team rules`.

---

## Step 2: Tabs, Athletes list, and shared calendar

### Task 7: Named tabs and swiping

**Files:** Create `App/AppTab.swift`, `App/TabPager.swift`, `RecBuddyTests/AppTabTests.swift`. Modify `App/RootView.swift:41,74,120-229`, `Stores/SessionStore.swift:14,99`, `Push/AppRouter.swift`.

**Interfaces — Produces:**
```swift
enum AppTab: Hashable {
    case calendar, athletes, chat
    static func available(isCoach: Bool) -> [AppTab]
    static func landing(isCoach: Bool, hasTarget: Bool) -> AppTab
    func neighbor(_ step: Int, in tabs: [AppTab]) -> AppTab?
}
// AppRouter
var tab: AppTab
var atTabRoot: Bool   // false inside a conversation or an athlete's calendar
```

- [ ] **Step 1: Write the failing tests:** coaches get calendar, athletes, chat, and others get calendar, chat; coaches land on athletes, others on calendar; a notification target lands on chat; neighbors stop at both ends; `a coach-only account signs in` (session state is no longer `.wrongRole`).
- [ ] **Step 2: Run red.** IOS `AppTabTests`.
- [ ] **Step 3: Prove the pager before building on it.** Use a horizontal `ScrollView` with an `HStack` (not lazy), `.scrollTargetBehavior(.paging)`, and `.scrollPosition(id:)`, with scrolling disabled when `!atTabRoot`. In the simulator, check the week strip, the chat row's Hide action, vertical scrolling, pull to refresh, the keyboard, and safe areas. If the week strip loses its swipe, disable the pager while a touch is on the strip. If safe areas or the keyboard break, use an offset `HStack` with a simultaneous `DragGesture` that locks to one axis after 12 points. Record which one shipped in the commit message.
- [ ] **Step 4: Implement** the tab bar, with its highlight following the scroll position. With Reduce Motion, change tabs without animation. Replace every numbered tab. Remove `.wrongRole` and `CoachJoinAsAthleteView`.
- [ ] **Step 5: Run green,** then repeat the Step 3 checks from every tab.
- [ ] **Step 6: Commit** `feat(athlete-ios): named tabs with swiping`.

### Task 8: Race ring

**Files:** Create `Lib/RaceCountdown.swift`, `Views/Components/RaceRing.swift`, `Views/Components/PersonAvatar.swift`, `RecBuddyTests/RaceCountdownTests.swift`.

**Interfaces — Produces:**
```swift
struct RaceCountdown: Equatable {
    let days: Int; let progress: Double; let isClose: Bool; let spokenText: String
    init?(raceName: String?, raceDate: String?, startDate: String?,
          planWeek: Int?, planWeeks: Int?, windowWeeks: Int?, today: String)
}
struct RaceRing: View { let countdown: RaceCountdown }
struct PersonAvatar: View { let initials: String; let url: String?; var size: CGFloat = 40 }
```

- [ ] **Step 1: Write the failing tests:** 14 days with a 2-week window is close, and 15 is not; a nil window is never close; race day gives 0 and progress 1; the day after gives nil; no race gives nil; progress uses the start date, falls back to plan weeks, and stays within 0 to 1; a start date after today gives 0; days are right across a daylight-saving change; speech reads "10 days until Harbor City Half", "1 day until …", and "Race day: …".
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** Count days with `Week`'s UTC calendar. Draw the flag with `Canvas`, about four checks across, in a lime to mint gradient at about 20% opacity. The ring is one accessibility element that reads `spokenText`.
- [ ] **Step 4: Run green,** and compare previews at 0, 10, 45, and 116 days with the mockup.
- [ ] **Step 5: Commit** `feat(athlete-ios): race countdown ring`.

### Task 9: One calendar for every person

**Files:** Create `Lib/CalendarPerson.swift`, `Views/Calendar/PersonCalendarView.swift`, `OwnCalendarScreen.swift`, `AthleteCalendarScreen.swift`, `CalendarHeader.swift`, `MonthGridView.swift`, `RecBuddyTests/CalendarPersonTests.swift`. Delete `CalendarView.swift`. Modify `Stores/PlanStore.swift`, `Lib/Models.swift`, `RecBuddyTests/OwnDataTests.swift`.

**Interfaces — Produces:**
```swift
struct CalendarPerson: Hashable, Identifiable {
    enum Access: Hashable { case own, coach(permission: String) }
    let id: String, name: String, initials: String, avatarUrl: String?
    let access: Access
    var canAdd: Bool     // own, or a coach with edit or admin
    var isOwn: Bool
}
// Workout gains: canEdit: Bool?, createdByCoach: Bool?, createdByName: String?
// PlanStore.init(athleteId:client:onDayLoaded: ((String, [Workout]) -> Void)? = nil)
// PersonCalendarView(person:store:windowWeeks:onPhoto:refresh:trailing:banners:)
```

- [ ] **Step 1: Write the failing tests:** `a read coach can't add`; `every workout request asks for can_edit_workout and created_by_name`; `loading an athlete's week never writes the widget` (no `onDayLoaded` means no snapshot write); `loading my own week does`; `the week and month requests name the viewed athlete`.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Move, then change.** First split `CalendarView` into the new files with no behavior change, and run the full suite. Then make the header photo left, ring right.
  - `OwnCalendarScreen` alone holds `HealthSyncService`, the sync button, activity confirmation, link requests, the no-coach banner, and the widget closure. It skips Health when the profile isn't an athlete.
  - `AthleteCalendarScreen` has the back arrow and name, and sets `atTabRoot = false`. If a refresh finds the link gone, it returns to the list with "You no longer coach Maya."
  - `PersonCalendarView` must not mention `HealthSyncService`, `TodaySnapshot`, or `LinkRequestsAPI`. Check with grep.
- [ ] **Step 4: Run green,** the full IOS suite. Then sign in as an athlete and confirm the calendar works as before.
- [ ] **Step 5: Commit** the move and the change separately: `refactor(athlete-ios): split the calendar screen`, then `feat(athlete-ios): one calendar for any person`.

### Task 10: Athletes tab

**Files:** Create `Stores/AthletesStore.swift`, `Views/Athletes/AthletesView.swift`, `Views/Athletes/InviteAthleteSheet.swift`, `RecBuddyTests/AthletesStoreTests.swift`. Modify `App/RootView.swift`.

**Interfaces — Consumes:** `my_athletes()`, `RaceRing`, `AthleteCalendarScreen`. **Produces:** `AthletesStore` with `athletes: [AthleteRow]`, `load() async`, `filtered(_ query: String) -> [AthleteRow]`, and `static func sorted(_:today:)`.

- [ ] **Step 1: Write the failing tests:** soonest race first, then no race and past races by name; search matches names without case or accents; `a failed reload keeps the current list and sets an error`; `an unread row says unread message`.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** "Me" first, a light line, then athletes. Unread names are bold and white, others regular in `RB.textMute`. Reload on appearing, on returning from a calendar or chat, and when the app becomes active. Invite calls `create_invite` and shows the code with a share button. The empty state explains invites and has the button.
- [ ] **Step 4: Run green.** With a coach account, open an athlete, go back, and invite.
- [ ] **Step 5: Commit** `feat(athlete-ios): athletes tab for coaches`.

---

## Step 3: Adding and editing workouts

### Task 11: Form rules

**Files:** Create `Lib/WorkoutDraft.swift`, `RecBuddyTests/WorkoutDraftTests.swift`. Modify `Views/Components/TypeBadge.swift` for names.

**Interfaces — Produces:**
```swift
struct WorkoutDraft: Equatable {
    var type: String; var title: String; var days: Set<String>
    var miles: Double?; var paceSeconds: Int?; var minutes: Int?
    var note: String; var steps: [[String]]
    init(newOn day: String); init(editing: Workout)
    mutating func setType(_:); mutating func setTitle(_:)
    mutating func setMiles(_:); mutating func setPace(_:); mutating func setMinutes(_:)
    mutating func toggleDay(_:)         // never removes the last day
    var fields: [String: AnyJSON] { get } // p_fields for save_workout
    static func defaultTitle(_ type: String) -> String
}
```

- [ ] **Step 1: Write the failing tests:** the title follows the type until typed over; clearing it restores the default; a custom or race title survives a type change; setting two of distance, pace, and time solves the third, using the same cases as `WorkoutFields.test.tsx`; cross and other send null distance and pace; an untouched 13.11 miles stays 13.11, and an untouched km value doesn't drift; the last day can't be removed; `dur` passes through unchanged when editing.
- [ ] **Step 2: Run red. Step 3: Implement. Step 4: Run green.**
- [ ] **Step 5: Commit** `feat(athlete-ios): workout form rules`.

### Task 12: Dials and day picker

**Files:** Create `Views/Workout/DialSheets.swift`, `DayPickerSheet.swift`, `RecBuddyTests/DialTests.swift`. Modify `MonthGridView.swift` to accept a selection.

**Interfaces — Produces:** `TypeDial`, `DistanceDial`, `PaceDial`, `TimeDial`, each with a `Binding`. `DayPickerSheet(days: Binding<Set<String>>, store: PlanStore)`. `enum DialMath { static func split(_ value: Double) -> (whole: Int, tenth: Int); static func join(whole: Int, tenth: Int) -> Double }`.

- [ ] **Step 1: Write the failing tests:** 9.96 splits to 10 and 0; every tenth from 0.0 to 100.0 round-trips; pace dials cover 3:00 to 20:59 per mile, and an existing value outside that is kept.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement** with wheel pickers. A fixed "." sits between the distance dials and a fixed ":" between the pace dials. Ranges: distance 0 to 100, time 0 to 12 hours. Tenths, seconds, and minutes loop. Each dial has a VoiceOver label and value. The day picker keeps its selection when the month changes.
- [ ] **Step 4: Run green,** and compare with the mockup at the largest text size.
- [ ] **Step 5: Commit** `feat(athlete-ios): workout dials and day picker`.

### Task 13: Add and edit screens

**Files:** Create `Lib/WorkoutsAPI.swift`, `Views/Workout/WorkoutFormView.swift`, `RecBuddyTests/WorkoutsAPITests.swift`. Modify `PersonCalendarView.swift`, `Views/Calendar/WorkoutDetailSheet.swift`, `Stores/PlanStore.swift`.

**Interfaces — Produces:** `WorkoutsAPI.save(athleteId:draft:workoutId:) async throws -> [Workout]`, `WorkoutsAPI.delete(id:) async throws`. Both throw `WorkoutError.notAllowed(plannerName: String?)` when refused.

- [ ] **Step 1: Write the failing tests:** the RPC request body has the exact parameter names and sorted days; a delete that returns no rows throws `notAllowed`; `a second save while one is running is ignored`; `a failed save keeps the draft`; `Edit shows only when canEdit is true`; the attribution line reads "Planned by …", "Added by …", or nothing.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** Add workout spans the full width when `person.canAdd`. The button reads "Add 3" for three days. Delete asks first. Refusals read "You can't change this workout. Dani Brooks planned it." After the first workout on a coach-only account, reload the profile so `is_athlete` takes effect.
- [ ] **Step 4: Run green.** With a coach and an athlete in two simulators, try every row of the spec's permission table.
- [ ] **Step 5: Commit** `feat(athlete-ios): add and edit workouts`.

---

## Step 4: Settings and coaches

### Task 14: Coaches pages

**Files:** Create `Lib/TeamAPI.swift`, `Views/Coaches/TeamListView.swift`, `CoachDetailView.swift`, `RecBuddyTests/TeamRulesTests.swift`. Delete `Views/Account/CoachesView.swift` after moving its join code, requests, and blocked list.

**Interfaces — Produces:** `struct TeamControls { let role: Bool; let access: Bool; let editMine: Bool; let remove: Bool; let block: Bool; init(viewerId: String, athleteId: String, member: TeamMember, team: [TeamMember]) }`

- [ ] **Step 1: Write the failing tests** for `TeamControls`: the head coach gets role, access, and remove for others; another coach gets nothing, except remove on their own row; the athlete gets access, editMine, remove, and block, plus role only with no head coach; the head coach sees no role control for themselves.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement** plain rows with a light line under the head coach. Confirm before removing, blocking, and naming a new head coach. A failed change puts the control back and explains why. Reach the list from Settings, and from the photo on an athlete's calendar.
- [ ] **Step 4: Run green. Step 5: Commit** `feat(athlete-ios): coaches list and coach pages`.

### Task 15: Settings and Coach settings

**Files:** Create `Lib/CoachSettingsAPI.swift`, `Stores/CoachSettingsStore.swift`, and in `Views/Settings/`: `SettingsView.swift`, `SettingsRow.swift`, `PreferencesPage.swift`, `PrivacyPage.swift`, `AccountPage.swift`, `HelpPage.swift`, `BlockedPeoplePage.swift`, `CoachSettingsPage.swift`, `WorkoutEditingPage.swift`, `CelebrationEmojisPage.swift`, `RaceCountdownPage.swift`. Add `RecBuddyTests/CoachSettingsTests.swift`. Delete `AccountSheet.swift`. Modify `NameProfileView.swift` to hide athlete-only fields for non-athletes.

**Interfaces — Produces:** `CoachSettings(athletesCanEdit: Bool, celebrationEmojis: [String], raceWindowWeeks: Int?)` with `static let defaults`. `CoachSettingsStore.settings`, `load()`, `update(_:) async throws`.

- [ ] **Step 1: Write the failing tests:** a missing row gives the defaults (off, 🎉, 2); a null window decodes as never, not as the default; one to four emojis, with no duplicates; a failed save restores the old value; every destination in today's `AccountSheet` is reachable from the new list.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement** the spec's rows in order: Profile, Race goal, Coaches, Preferences, Notifications, Apps and devices, Privacy, Account, Coach settings (coaches only), Help and legal, Sign out. Rows are plain, with no cards. Delete account stays under Account. Pass `raceWindowWeeks` to rings on the Athletes tab and athletes' calendars. A person's own calendar uses 2 unless they coach.
- [ ] **Step 4: Run green.** Test Delete account with a throwaway coach account on the dev project.
- [ ] **Step 5: Commit** `feat(athlete-ios): one settings list with coach settings`.

---

## Step 5: Celebrations and notifications

### Task 16: Celebration rules

**Files:** Create `20261226160000_celebrations.sql`, `supabase/tests/celebrations.test.ts`.

**Interfaces — Produces:** table `workout_celebrations` per the spec, with `id uuid` and `created_at default clock_timestamp()`. RPCs `celebrate_workout(p_workout_id uuid, p_emoji text)`, `workout_celebrations_for(p_workout_id uuid)` returning `emoji, coach_id, coach_name, created_at`, `my_unseen_celebrations()` returning `id, workout_id, emoji`, and `mark_celebrations_seen(p_ids uuid[])`.

- [ ] **Step 1: Write the failing tests:** `a read coach can celebrate`; refused for a stranger, the athlete themselves, an unfinished workout, text, and a sixth emoji; `the same emoji twice counts once`; `six sent at once store five`; `a blocked coach's celebrations disappear for everyone`; `marking not done hides them and done brings them back`; `only the athlete marks them seen`; `nobody writes the table directly`; `rows go when the workout or coach is deleted`; `a suspended coach can't celebrate`.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** `celebrate_workout` locks the workout row, which makes the limit and first-emoji check safe. Select policy: the athlete, unless they blocked that coach. Add the table to `supabase_realtime`.
- [ ] **Step 4: Run green. Step 5: Commit** `feat(supabase): workout celebrations`.

### Task 17: Pushes

**Files:** Create `supabase/functions/notify-celebration/index.ts`. Modify `notify-message/recipients.ts`, `notify-message/index.ts`, `notify-message/apns.ts`, `supabase/config.toml`, `supabase/tests/notify_recipients.test.ts`, iOS `App/RecBuddyApp.swift:44-55`, `Push/AppRouter.swift`.

**Interfaces — Produces:** `recipients(thread, members, fromUserId, coachIds: string[])`, `celebrationAlert(coachName, emoji, title): Alert`, `isFirstCelebration(record, earliestId): boolean`. `push()` takes an optional last argument `extra?: Record<string, string>`. `AppRouter.openWorkoutId: String?`.

- [ ] **Step 1: Write the failing tests:** team messages go to the athlete and every coach except the sender; a self-coached person gets one push, not two; `celebrationAlert` gives "🎉 Dani celebrated your Tempo Run"; only the earliest row pushes; iOS decodes `workout_id` into `openWorkoutId`, and a `thread_id` still opens chat.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** `notify-message` loads linked coaches for team threads, and applies the existing block filter to each. The new function copies `notify-reaction`'s secret check, lookup retries, and dead-token cleanup. Set `verify_jwt = false`. A tap opens the workout's day and sheet on your own calendar, including from a cold start.
- [ ] **Step 4: Run green. Step 5: Commit** `feat(push): celebrations, and team messages for coaches`.

### Task 18: Celebrate on iPhone

**Files:** Create `Lib/CelebrationsAPI.swift`, `Stores/CelebrationsStore.swift`, `Views/Celebrations/CelebrateBar.swift`, `CelebrationBadges.swift`, `EmojiRain.swift`, `RecBuddyTests/CelebrationsTests.swift`. Modify `WorkoutDetailSheet.swift`, `RootView.swift`.

**Interfaces — Produces:** `struct BadgeStack { let shown: [(emoji: String, count: Int)]; let hiddenCount: Int; init(_ items: [Celebration]) }`

- [ ] **Step 1: Write the failing tests:** most sent first, ties by earliest; four shown and the rest counted; a sent emoji is disabled; a failed send enables it again; a … pick replaces the … circle; unseen emojis play once and are marked seen; `an event that arrives twice rains once`; Reduce Motion marks them seen without rain.
- [ ] **Step 2: Run red.**
- [ ] **Step 3: Implement.** Rain is one overlay above the tabs with hit testing off, drawn in `Canvas` for about three seconds and capped at 60 emojis. It loads when the app becomes active and listens live while open. The … circle opens the system emoji keyboard and keeps the first emoji typed. Badges list the coaches' names below.
- [ ] **Step 4: Run green.** In two simulators, celebrate as the coach and watch the athlete's screen with the app open, then after reopening it.
- [ ] **Step 5: Commit** `feat(athlete-ios): celebrate completed workouts`.

### Task 19: Celebrate on the website

**Gate:** Build a mockup of the completed-workout panel and get Kevin's approval before Step 1.

**Files:** Create `lib/queries/celebrations.ts`, `features/editor/CelebrateBar.tsx`, and tests. Modify `WorkoutResults.tsx`.

**Interfaces — Produces:** `useCelebrations(workoutId)`, `useCelebrate(workoutId)`, `useCoachSettings()`.

- [ ] **Step 1: Write the failing tests:** shows the coach's saved emojis, or 🎉 with none saved; a sent emoji is disabled; a failure enables it and shows the error; hidden on the coach's own workouts; each button is labeled, such as "Celebrate with 🎉".
- [ ] **Step 2: Run red. Step 3: Implement the approved mockup. Step 4: Run green,** with build and lint.
- [ ] **Step 5: Commit** `feat(coach-web): celebrate completed workouts`.

---

## Step 6: Legal, store copy, and release

### Task 20: Legal and store copy

**Files:** `docs/appstore/privacy-policy.md`, `docs/appstore/terms.md`, `docs/appstore/listing.md:169,190`, `apps/coach-web/src/routes/legal/PrivacyPage.tsx`, `TermsPage.tsx`, `apps/athlete-ios/RecBuddy/Views/Account/TermsView.swift`, `supabase/scripts/seed-review.ts`.

- [ ] **Step 1: Extend the legal page tests** to expect the new date and a sentence on celebrations and on athlete-added workouts. Run red.
- [ ] **Step 2: Write the copy** listed in the spec's "Legal and store copy", in all three places, with one "Last updated" date. Re-check the privacy nutrition label. Add a coach demo sign-in to the review seed and notes, keeping its password in `.env.prod` only. Don't run the seed.
- [ ] **Step 3: Run green. Step 4: Show Kevin the wording. Step 5: Commit** `docs(legal): cover athlete workouts and celebrations`.

### Task 21: Full check and release

- [ ] **Step 1: Run everything:** root `npm test`; web `npm test && npm run build && npm run lint`; the full IOS suite.
- [ ] **Step 2: Try the old app.** Run the released 1.2 code against the local database. Sign in, load the week, log a run, mark done, chat, change a coach's access, and remove a coach.
- [ ] **Step 3: Work through the spec's "By hand" list** in two simulators, and with an account that both coaches and trains. Check that account's widget and Health sync.
- [ ] **Step 4: Run one fresh whole-branch review,** and fix what it finds.
- [ ] **Step 5: Ask Kevin, then push and open the PR** into `dev`.
- [ ] **Step 6: Before the prod release, with Kevin's go-ahead,** count athletes with two plans or two head coaches on dev and prod. The query only reads. Show Kevin any found, and don't change them without his answer. The migrations fail if duplicates remain.
- [ ] **Step 7: Release in order:** database and website, then the `notify-celebration` webhook on dev and prod (INSERT on `workout_celebrations`, same secret), then the App Store build. Check pushes, rain, and the ring's small "days" text on Kevin's iPhone before he submits.
