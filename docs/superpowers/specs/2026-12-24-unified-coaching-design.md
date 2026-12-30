# One App for Athletes and Coaches: Design

**Date:** 2026-12-24
**Branch:** `feat/unified-coaching` (off `dev`)
**Status:** approved by Kevin
**Mockups:** `2026-12-24-unified-coaching-mockups.html`, in this folder. The mockups set the look, and this document sets the behavior. Where they disagree, this document wins. One known difference is that the mockups show access as read-only for the athlete, but the athlete can change it.

Choices marked **(my call)** are Claude's. Kevin decided everything else.

## Why

Coaches can only work from the website today. A coach who signs in to the iPhone app is told to use the web. Kevin wants coaches to open the app, see all their athletes, and change a workout from wherever they are.

He doesn't want a second app inside the first. Everyone is a user with the same calendar. A coach is a user who can also open the calendars of the athletes linked to them.

## Goals

- A coach signs in on iPhone and lands on a list of their athletes.
- A coach can open an athlete's calendar, add workouts, and edit them.
- An athlete can add and edit their own workouts with the same screens.
- Coaches and athletes each control who may change the workouts they created.
- A coach can celebrate a completed workout, and the athlete sees and feels it.

## Non-goals

- The workout library, drag and drop, week duplication, and goal editing for an athlete on iPhone. Those stay on the web.
- Read receipts, and separate read marks for each coach in a team chat. Kevin chose to leave these out for now.
- Workouts linked across days, so that changing one changes the rest.
- Other new notification types, the people directory, and the new App Store icon. Each is separate work.

## Anti-goals

Shipping any of these counts as a failure.

- One person's workouts, runs, widget, or Health sync show up under another person.
- The app hides a button, but the server would still accept the change.
- An athlete who doesn't coach has to learn something new to do what they do today.
- A released version of the app (1.1 or 1.2) breaks when the database changes.
- The legal documents lag the feature.

## Screens

### Navigation

- The app detects coaches with `profiles.is_coach`.
- Everyone has two tabs: Calendar and Chat. The app opens on Calendar. (Kevin, 2026-12-26: the Calendar and Athletes tabs became one.)
- For a coach, the Calendar tab opens on the athlete list. Tapping a person opens their calendar, and it stays open, even after a visit to Chat, until the coach goes back to the list. The app opens on the list again after a restart.
- Tapping a celebration opens the coach's own calendar, whoever was open before. **(my call)**
- Tapping a notification goes to its target instead of the landing tab. **(my call)**
- A coach-only account gets its own empty calendar. Adding a first workout there creates its plan and turns on `is_athlete`. The app doesn't ask that account for Health access before then. **(my call)**
- The "coaches use the web app" screen goes away.
- Tabs are named in the code, never numbered. Notifications, swiping, and hiding the tab bar all use the names.

- The athlete list, Chat, and every calendar share one header: photo, title, and one spot on the right, always in the same position. In Chat the photo opens Settings, as it does on the list. (Kevin, 2026-12-26)

**Swiping between tabs**

- Everyone can swipe left or right to move to the next or previous tab, in the same order as the tab bar. Tapping the bar still works.
- The screen follows the finger, and the bar's highlight moves with it. A short swipe springs back. The first and last tabs don't wrap around. **(my call)**
- Swiping across the calendar card changes the week, or the month when it's open, and swiping left on a chat still shows its actions. Those win over switching tabs. **(my call)**
- Inside a conversation, a swipe from the left edge goes back instead of switching tabs. On a calendar a coach opened from the list, swiping left goes to Chat and swiping right goes back to the list. Swiping is off while a sheet is open. **(my call)**
- With Reduce Motion on, the tab changes without the slide. **(my call)**
- Every tab stays loaded, as today, so switching never reloads a screen or drops live chat.

### Calendar

- One calendar screen serves every person. It takes the person being viewed.
- Health sync, the widget, confirming activities, and coach requests live in a separate owner-only layer. It wraps your own calendar and never loads for someone else's. The shared calendar has no access to them.
- The profile photo always sits left of the date. The race countdown sits on the right.
- An athlete's calendar has a bar in the app's lime across the top, just below the clock, with their name in black, which stays while the page scrolls. Your own never has it (Kevin, 2026-12-29).
- On your own calendar, the photo opens Settings. The Health sync button sits left of the countdown when Health is connected.
- On an athlete's calendar, a back arrow, their photo, and their name appear. The photo opens that athlete's coaches. There is no sync button and no chat button.
- **Add workout** spans the full width. It's hidden for a coach with Read access.

### Race countdown

- A small hourglass, then the days left, such as "85 days". It's the same in the header and the athlete list. This replaced the ring and checkered flag on 2026-12-26.
- VoiceOver reads the full countdown, such as "10 days until Harbor City Half".
- It is white, and turns lime inside the window the coach set. The default window is two weeks.
- On an athlete's own calendar the window is always two weeks, because athletes have no setting for it. **(my call)**
- On race day it says "Race day". With no race, or after it, nothing shows. **(my call)**

### Calendar layout and background (added 2026-12-26)

- **Order:** header, weekly mileage bar, today's workout, Add workout, then one calendar card. Sections are 24 points apart, with 40 points above and below the day's workouts so they stand apart (2026-12-27); Add workout is 16 points below the workout. A calendar left open overnight moves on to the new day.
- **Every workout shows in full,** top to bottom: type icon beside the name, then distance, pace, and time in three equal columns. Text is the same size on every day, with one workout or several. A long name keeps its size, wraps to a second line, and then ends in "…" (Kevin, 2026-12-27). The workout's own page shows the whole name, on as many lines as it needs. A "-" marks a value that isn't set, so the columns line up down the day (Kevin, 2026-12-27). The text is centered, with a short line between workouts. Done circles share one column on the left, beside the widest workout, each level with the middle of its workout. Pressing a workout opens it.
- **Type:** workout names are the only heavy text at the top of the screen. The day, and the titles of Athletes and Chat, are light. Numbers are regular.
- **Finishing one:** the done circle is small (24 points, with a 44-point target). The workout fades, then moves to the end. A finished circle opens the workout, where it can be undone.
- **One folding calendar** replaces the Month/Week switch. It opens on the week. Pulling down or tapping the heading unfolds the month; pushing up or tapping a day folds it to that day's week.
- **Finished workouts fade** in the week's row, both the icon and its distance (Kevin, 2026-12-29). The month still marks them with a check.
- **The fold:** the week is a row of the month. The other weeks unroll from above and below that exact row, its icons shrink into the month's dots, and the card follows the finger. With Reduce Motion it switches without moving. Folded, a sideways swipe slides the weeks under the finger, already filled in, and a flick carries on at its own speed (Kevin, 2026-12-27). For about a second after a swipe, the space below the card still changes weeks, so quick swipes in one spot never switch tabs by accident. **(my call)**
- **Glass everywhere:** every sheet, settings page, conversation, and sign-in screen shows the same scene, slightly darker. Cards, buttons, fields, received messages, and the tab bar are all clear Liquid Glass (frosted before iOS 26). Solid lime is kept for main buttons, selections, and your own messages.
- **Workout stats:** the three tiles use one smaller size, and each value stays on one line.
- **Calendar heading:** centered, with Today on the left and the month arrows on either side of the month's name.
- **Back to today:** a Today button in the calendar heading, or tapping the Calendar tab again.
- **Cards:** Apple's clear Liquid Glass on iOS 26 and later, frosted glass before that. Read names are 85% white so they stay legible over bright parts of the scene; unread ones are bold and full white.
- **Text (2026-12-26):** no all-caps labels in either app, except the main pill buttons, which are heavy italic capitals on iPhone and web (Kevin, 2026-12-27). Workout stats (planned, logged, and in chat) are centered in equal columns.
- **Data checks (2026-12-27):** the database refuses negative distances and times, heart rates outside 20 to 300, and a workout on another athlete's plan. Paces, times, and goal fields stop at 20 characters. Messages are indexed by workout and by sender.
- **Text limits (2026-12-26):** workout titles 35 characters, race and chat names 40, people's names 50, step names 40, step details 100, 30 steps, notes 1,000, messages 4,000. **(my call on the numbers)** The database enforces them in triggers, only on text that changed, so older rows can still be marked done or moved. Both apps stop typing at the same numbers. Sign-up shortens a long name. Before release, count longer titles on prod: copying one would be refused.
- **Background (2026-12-26):** eight scenes from Kevin's photos, chosen in Settings, where each shows all of its pictures. Aurora is the default and has only a night picture. The others follow the phone's clock: day 8 to 5, sunset 6 to 8 and 5 to 8, night otherwise. So text stays easy to read, day and sunset are darkened 70% and night 50%. Hayward Field is called "Stadium track". `AppScene` holds the scenes.
- **Vignette (Kevin's pick, 2026-12-27: "Soft"):** on calendars only, the background darkens gently toward the edges. The rest of the scene stays as dark as before.
- **Own photo (2026-12-26):** people can use their own photo all day. It stays on the phone, belongs to one account, is darkened 50% to 70% by how bright it is, and is removed with the account.
- **(my call)** Arrows appear beside the month name, and the icon legend is gone from the calendar. It stays in the day picker.

### Athlete list (a coach's Calendar tab)

- **Two cards (2026-12-26):** The coach's own row has its own card under a "Your training" heading, labeled with their name, not "Me" (2026-12-27). A "Your athletes" heading and a second card follow. This replaces the separator line.

- The coach's own row is first, labeled with their name, and opens their own calendar. There are no lines between athletes.
- A coach who is linked to themselves on the web appears only in "Your training". **(my call)**
- Each row shows the photo, name, race, and countdown. A search field sits on top.
- Athletes are sorted by soonest race. Athletes without a race come last and read "No race set". **(my call)**
- When an athlete has sent a message the coach hasn't read, in the team chat or a one-to-one chat, their name is bold and white. Other names are regular weight and light gray. There are no dots or badges. VoiceOver adds "unread message".
- The **+** button opens a menu (Kevin, 2026-12-28): **Add an athlete** makes an invite code, using the existing `create_invite`; **Add a coach** takes a code from your own coach, using `redeem_invite`. An athlete's own calendar has the same Add a coach sheet behind a person-with-plus button, so it isn't confused with Add workout **(my call)**.
- **Waiting codes (Kevin, 2026-12-29):** the Add an athlete sheet opens full height and lists every code nobody has used yet under "Waiting to join", with the athlete's name, the code, and when it expires. Each row can be copied or deleted. Deleting asks first, because the code stops working. The keyboard opens by itself only when no codes are waiting **(my call)**. The website lists waiting codes in its sidebar.
- **Codes expire (Kevin, 2026-12-29)** after 14 days **(my call)**. Expired codes leave the list. Unused codes from before this release get 14 days from the release. Creating a code deletes the coach's own unused codes that expired more than 30 days ago; until then, entering one says it expired.
- With no athletes, someone who registered as a coach (`role = coach`) sees a card with an invite button. Someone who added coaching later sees only their own row (Kevin, 2026-12-28). The "Your athletes" section appears with the first athlete; the + in the header adds them.

### Workout screen

- It says "Planned by Dani Brooks" or "Added by Maya". Workouts created before this release show neither. **(my call)**
- Edit appears only when the server says this person may edit.
- Completed workouts can't be edited, moved, or deleted by anyone, in either app. The athlete can mark one as not done first.
- **Logging with dials (2026-12-27):** distance, pace, total time, heart rate, power, and swim meters use the same boxes and dials as planning a workout. A run's time still comes from its distance and pace. Opening a dial never changes a saved number; only turning it does.
- Logging, marking done, and messaging work as they do today, and only the athlete can log or mark done.

### Add and edit

- **Type and title.** A small box labeled "Type" shows the type's icon, left of the title. It opens a dial of the eight types: easy, long, intervals, tempo, recovery, cross, rest, and other. The title follows the type until someone writes their own. Clearing the title restores the default.
- **Default titles.** Easy Run, Long Run, Intervals, Tempo Run, Recovery Run, Cross Training, Rest Day, and Other.
- **Days.** The app's own month view, with its workout markers. Any number of days can be selected.
- **Distance.** Two dials, whole number and tenths, with a fixed decimal point.
- **Pace.** Minutes and seconds dials with a fixed colon.
- **Time.** Hours and minutes dials.
- Setting any two of distance, pace, and time works out the third, as on the web. Cross and other hide distance and pace.
- Steps and the note work as on the web. Units follow the viewer's setting.
- A value the dials can't show exactly, such as 13.11 miles, stays as it is unless that dial is moved. **(my call)**
- An existing race keeps its type and name unless someone changes them. Race isn't in the dial.
- **Adding to several days** makes an independent copy on each. **(my call)**
- **Editing days** leaves the workout on exactly the selected days. If the original day is still selected, the original stays there. If not, it moves to the earliest selected day, and the other days get copies. At least one day must stay selected. **(my call)**
- Saving is all or nothing. If it fails, the form stays open with everything the person entered.

### Coaches lists

- Both the coach's view of an athlete's coaches and the athlete's own Settings > Coaches show plain rows with name, role, and access. A light line separates the head coach from the others.
- Tapping a coach opens their page. The head coach can change role and access there, and can remove the coach from the athlete. Other coaches see it read-only.
- The athlete can change access, but not role. Their version of the page also has **Can edit workouts I add**, Remove coach, and Block. Those work on every coach, including the head coach.

### Settings

- One list for everyone, in plain, evenly spaced rows and three groups: Profile, Race goal, and Coaches; **Personalization** with Background, Accessibility, Units and storage, and Notifications; then Apps and devices, Privacy, Account, Coach settings, Help and legal, and Sign out.
- **Accessibility (2026-12-26):** Text size (Same as iPhone, Larger, Largest), High contrast (solid cards on a darker background), and Less motion (no emoji rain, few animations). Each is also on when the matching iPhone setting is. They're kept on the phone.
- Only coaches see **Coach settings**. It is a short list. Each row shows its current value and opens its own page.

| Row | Default | What it controls |
|---|---|---|
| Workout editing | Off | Whether athletes can edit workouts this coach planned |
| Celebration emojis | 🎉 | Up to four saved emojis |
| Race countdown | 2 weeks | When the countdown turns lime: 1, 2, 3, or 4 weeks, or never |

These three are saved on the coach's account, so they follow the coach to a new phone.

### Celebrations

Coaches can celebrate from the iPhone app and the website. The website needs its own mockup, approved by Kevin, before that part is built. It sends the coach's saved emojis, which are changed in the iPhone app's Coach settings. **(my call)**

- On a completed workout, the coach's saved emojis appear as circles under the Message button, spread across its width. A **…** circle at the end picks any other emoji.
- Pressing one sends it. It fades and can't be pressed again on that workout. There is no undo. Coaches can send several.
- An emoji picked with **…** isn't saved to Coach settings. It joins the row faded, just before the … circle, which stays (Kevin, 2026-12-26). One coach can send up to five per workout **(my call)**; then the whole row fades.
- Any linked coach can celebrate, including one with Read access. Coaches can't celebrate their own workouts. **(my call)**
- The athlete gets a notification such as "🎉 Dani celebrated your Tempo Run". Each coach triggers one notification per workout, however many emojis they send. **(my call)** Tapping it opens that workout.
- The next time the athlete opens the app, every unseen emoji rains down the screen together. It lasts about three seconds, plays once, and never blocks a tap. If the app is already open, it plays right away. **(my call)**
- With Reduce Motion on, the rain is skipped and counts as seen. **(my call)**
- On the workout, matching emojis stack into one badge with a count. Up to four badges show, most sent first, then a **…** bubble with the count of the rest. Tapping the bubble shows them all. The coaches' names appear below.
- If the athlete marks the workout as not done, its celebrations are kept but hidden until it's done again. **(my call)**

## Who can change a workout

The athlete has master rights over their plan. The one exception is a workout created by a coach who is still on their team.

| Workout | Who can change it by default | Who can adjust that |
|---|---|---|
| Planned by a coach | That athlete's coaches with Edit or Admin access | The head coach or the athlete, by changing a coach's access |
| Planned by a coach, changed by the athlete | Nobody | The coach who planned it, in Coach settings |
| Added by the athlete | Only the athlete | The athlete, for each coach |

"Change" covers editing, moving, and deleting. These details complete the rules.

- A coach needs Edit or Admin access **and** the athlete's switch to change a workout the athlete added. All linked coaches can always see it.
- Editing someone's workout doesn't change who planned it. **(my call)**
- Once the coach who planned a workout has left, been removed or blocked, or deleted their account, the athlete can always edit it.
- Workouts from before this release have no recorded creator, but only coaches could create them. They follow the head coach's switch, or are the athlete's to edit if there's no head coach. **(my call)**
- An athlete with no coaches can edit everything.
- When a coach coaches themselves, they can edit everything on their own calendar. **(my call)**

**Roles.** Read sees the plan, messages, and celebrates. Edit also adds and changes workouts. Admin also invites other coaches.

- Only the head coach sets another coach's role. The head coach and the athlete can both set access.
- An athlete has at most one head coach. Naming a new one asks for confirmation, gives them Admin, and makes the old head an assistant who keeps Admin access. **(my call)**
- If there is no head coach, the athlete can set roles. **(my call)**
- The athlete can always remove or block any coach, including the head coach.
- Any coach can remove themselves. **(my call)**

**This changes the live product.** Today any Admin coach can set access and remove coaches. Admin coaches who aren't the head coach lose both, on iPhone and web. Athletes keep what they have.

## Data and access

The database is the only place these rules live. Clients ask it and never work the answer out themselves.

### Changes

- **`workouts.created_by`**: references `profiles` and is cleared when that account is deleted.
- **`workouts.created_by_coach`**: true or false, and null for workouts from before this release. It stays after `created_by` is cleared, so a deleted coach's workout isn't confused with an older one. A trigger fills both on insert and refuses later changes, except clearing the ID when an account is deleted.
- **`plans`**: a unique index allows one per athlete. Check prod for duplicates first, and show Kevin any that turn up before changing them.
- **`coach_athlete.can_edit_athlete_workouts`**: boolean, default false.
- **`coach_settings`**: one row per coach, holding `athletes_can_edit`, `celebration_emojis` (one to four), and `race_window_weeks` (1 to 4, null for never). A missing row means the defaults. Coaches read and write only their own.
- **`workout_celebrations`**: `workout_id`, `athlete_id`, `coach_id`, `emoji`, `created_at`, and `seen_at`. The combination of workout, coach, and emoji is unique. Rows are deleted with their workout or coach.

### Rules

- One function, `can_edit_workout`, decides every update and delete on `workouts`, including the lock on completed ones. Marking a workout done or not done keeps its own RPC. It is exposed as a computed field so that both apps can request it with each workout.
- Inserts are allowed for the athlete, or for a coach with Edit or Admin access.
- A `save_workout` RPC takes the fields and the list of days, creates the plan if there isn't one, and saves everything in one transaction. The iPhone app uses it. The web keeps its current queries, which the same rules cover, and its plan creation must handle another person creating the plan first.
- Joining with an invite never changes workouts. If the athlete already has a plan, `redeem_invite` fills in the invite's race details only when the plan has no race. It never replaces a race the athlete set.
- Only the athlete can write their logged runs in `workout_actuals`. Coaches with Edit access can today, but neither the website nor the new screens need it.
- Direct updates and inserts on `coach_athlete` are closed. Changes go through RPCs: `set_coach_role` for the head coach, `set_coach_permission` for the head coach and the athlete, and `set_coach_can_edit_mine` for the athlete. Invites and requests already use RPCs.
- Deleting a link is allowed for the athlete, the head coach, and the coach on that link.
- A partial unique index enforces one head coach per athlete. Check prod for duplicates before adding it.
- A `celebrate_workout` RPC checks that the workout is done, the coach is linked and not blocked, the value passes the emoji check, and the limit of five isn't passed. The emoji check allows only a very short value with no letters, spaces, or plain numbers. Saved emojis in `coach_settings` use the same check. A `mark_celebrations_seen` RPC is for the athlete.
- Celebrations from a coach the athlete has blocked are hidden everywhere, including the rain and the counts.
- The suspended-account write block and account deletion must cover both new tables.

### Fixed ahead of this build

The iPhone app used to load workouts, plans, and runs without naming the person, so anyone who both coaches and trains could see athletes' workouts as their own. PR #103 fixed that and is merged. It gives `PlanStore` an `athleteId`, which the shared calendar builds on, and makes other people's workouts view only.

The widget and Health sync only ever use the signed-in person's own data.

**Widget (Kevin, 2026-12-28):** just the day's workouts, each with its small type icon on the left, the same icons as the app. Each leads with its distance (or time) in bold, then the title at the same size in regular weight. Finished ones are crossed out. No slogans. My calls: an icon is grey while its workout is pending and glows lime once it's done; a rest day shows the grey moon; the app shares up to two weeks ahead so the widget doesn't go blank overnight; distances follow the miles or kilometers setting.

## Notifications

- **Team chat.** `notify-message` pushes team messages only to the athlete, because coaches had no app. It will push to the athlete and every linked coach except the sender, with the existing block filter. Shared runs are team messages, so coaches get those too.
- **Celebrations.** A new `notify-celebration` function runs from a database webhook. It uses the same secret and shared helpers as `notify-reaction`, and pushes only for a coach's first emoji on a workout.
- The webhook is set up by hand in the Supabase dashboard for dev and prod.

## Website changes

- Hide Edit, drag, and delete on any workout the coach can't change, including completed ones. Show "Planned by" and "Added by".
- Limit role, access, and remove controls in `TeamPopover` to the head coach.
- Add celebration buttons to completed workouts, once the web mockup is approved.
- Give new workouts the same title default. Today they always start as "Easy Run", whatever the type.

## Known limit

Team chats store one "read" mark per message, shared by everyone. When one coach reads an athlete's message, it stops being bold for that athlete's other coaches too. The website's unread badge already works this way. Kevin chose to leave it for now.

## Errors and empty states

- A failed load keeps what's on screen and offers a retry.
- If a coach loses access while viewing an athlete, the app returns to the list and says so.
- If a permission changes while someone is editing, the save fails, and the message says who can change it.
- Offline celebrations fail visibly, and the emoji becomes pressable again.

## Legal and store copy

All of this ships in the same PR, with the "Last updated" dates bumped.

- **Privacy Policy** (manuscript and web page): who can see and change workouts an athlete adds, celebrations, and the new role rules.
- **Terms** (manuscript, web page, and `TermsView.swift`): athletes can create workouts, and coaches may let athletes change theirs. RecBuddy doesn't review either.
- **App Store listing**: replace "coaches build training plans from the web app", and update the reviewer notes with a coach demo account. Re-check the privacy nutrition label.
- All in-app text follows Kevin's writing rules.

## Testing

- **Database:** every row of the permission table, from both sides, including the older, departed, deleted, and self-coached cases. Also completed workouts, logged runs, two people adding a first workout at once, invites with and without an existing race, and text sent as an emoji. Also that direct table writes can't get around the RPCs.
- **Mixed data:** an account that coaches and trains sees only its own workouts on its own calendar, widget, and Health sync. Viewing an athlete's calendar never starts Health sync or changes the widget.
- **iPhone:** title defaults, solving the third value, unit conversion, day selection, badge stacking, landing tab, and which tab a swipe leads to.
- **Push:** who receives team messages, and one push per coach per workout.
- **By hand:** swiping from every tab, including over the week strip, a chat row, and a scrolling list. Also a coach and an athlete in two simulators, then a real iPhone for pushes and rain.
- **Old app:** 1.2 still signs in, loads, logs runs, and chats against the new database. Athletes can still change a coach's access from it. They get the celebration notification, but see the celebration only after updating.

## Build order

Each step works and is tested before the next begins.

1. Database rules and website changes.
2. The tabs and swiping between them, the Athletes list, and the shared calendar.
3. Adding and editing workouts.
4. Settings, Coach settings, and the coaches pages.
5. Celebrations and notifications, on iPhone and then the website.
6. Legal documents, store copy, and a full check.

The database and website go live before the App Store build, because the app depends on them.

## Left to the builder

File layout, names not given here, dial ranges, animation timing, and how the person being viewed is passed through the calendar.

## Motion (Kevin's picks, 2026-12-27)

- **Opening, "First light":** starts from the still launch frame, then the chosen background brightens from the horizon up and settles into the calendar. 1.5 seconds. While sign-in is slow, the light eases down and up. The tagline under the logo, here and on sign-in, is "UNLEASH YOURSELF" in the logo's slanted letters with normal spacing (Kevin's pick, 2026-12-27).
- **Finishing a workout, "Miles go in":** the circle closes, the distance flies into the weekly bar, the bar fills and glows, then the workout fades to the end. It plays once per workout, only when the calendar is in view: after a tap on the circle, after closing the log form, after a Health sync, or on the next open if the run synced while the app was closed. A workout with no run distance gets the check and the fade. Only today's synced runs play (my call). Coaches don't see it on an athlete's calendar.
- **Up to date, "Date line flips":** when a refresh the person asked for changes nothing, the date rolls to "Up to date, 10:41 AM" for 2.5 seconds. It doesn't show if Health couldn't be read or a run is waiting to be confirmed. Calendars only.
- **Pull to refresh, "Neon bolt":** pulling draws the bolt's outline. While loading, light travels clockwise around it; it never pulses. Used on calendars, Athletes, Chat, and conversations.
- **Less motion** turns off the opening, the flying miles, the traveling light, and the full week's light.

## Default avatars (Kevin's pick, 2026-12-27)

People without a photo get their initials on clear glass with a bright rim, the same for everyone, on iPhone and the website. Overlapping avatars have a small gap between them. High contrast makes the circle solid. New message and the conversation's people list now show photos too.

## Dots on the weekly bar (Kevin, 2026-12-27)

Three small dots mark 25%, 50%, and 75% of the week's planned miles, with none at either end. They're light until the green passes them, then dark. The Cross view has none, because cross training has no planned distance.

## A full week (Kevin's pick, 2026-12-27: "Quarter lights")

When a run fills the weekly bar, one light travels inside it. It spills softly along the bar's length instead of in circles, swells at each quarter, and fades slowly. It plays only for the run that reaches 100%. The glow is drawn once in the background while the miles fly, and Core Animation slides a soft window across it at up to 120 frames a second, so the page never stalls. When the light reaches the end it blooms once, softly and in lime, and a wave runs back through the bar with a single tap of haptics. The bar then stays lit, with a bright line inside and a soft glow around it, for as long as the week is complete. No sparks or rays: Kevin wants it minimal, modern, and invigorating. "Week complete" then replaces "Weekly mileage" in lime for that week. With Less motion on, only the words change.

## Sign-up and Find coaches (Kevin, 2026-12-28)

Release 1.3 waits for this.

- **Sign-up:** "Create an account" is the only way in. The first step asks athlete or coach, labeled in the wordmark's lettering. Then the account step, then running questions (athlete, with an optional invite code) or coaching questions (coach).
- **A first Apple or Google sign-in from the sign-in screen** creates the account, then asks the same questions before the app opens (Kevin, 2026-12-29): athlete or coach, name and Terms, then running or coaching. Leaving partway brings them back next time. Accounts that already existed go straight in.
- **Coaching questions:** specialties, more than one allowed: Running, Biking, Swimming, Strength, Physio, Other. Then organization, website, and bio, all optional (50, 200, and 300 characters, checked by the server too; the language filter covers them). Then "Let athletes find me", on by default for new coaches. Specialties replace the old titles (Head Coach and so on), which clashed with the head coach role.
- **Human check:** on the website only (Kevin, 2026-12-29). On iPhone, coaching turns on only for an account with a confirmed email or an Apple or Google sign-in, and the server enforces it. An email sign-up keeps its coaching answers on the account, and the app sends them on the first sign-in.
- **Find coaches:** search by name or organization, then send a request. Tapping a coach shows their bio and website, with Report or block. The coach accepts or declines; nothing is shared before that. A code still connects right away. The first coach becomes head coach, later ones assistants, the same as with a code.
- **Listing:** only coaches who turned it on are found. Everyone who already coaches starts hidden.
- **Athletes** open to their own calendar and never see the Athletes screen. A small add-person icon in the top right, above the race countdown, opens Find coaches directly, where a small line under the invite code offers Start coaching (Kevin, 2026-12-29: no menu for athletes). A coach's own calendar has the same icon and Find coaches button (Kevin, 2026-12-29), and asking for a coach makes them an athlete too. For a coach, the icon opens one sheet everywhere, with tabs for Add an athlete and Find coaches, and no dropdown menus. Tapping Requested asks in a centered alert whether to cancel. Their own calendar opens it on Find coaches; the Athletes screen and an athlete's calendar open it on Add an athlete. Until someone has a coach, a Find coaches button sits between the day's workouts and the calendar. Start coaching asks the coaching questions.
- **An athlete who starts coaching** keeps their calendar as the first screen until they have an athlete or a request **(my call: a request counts, or they'd never see it)**.
- **Requests** show at the top of the coach's Athletes screen and on the website, with small Accept and Decline buttons.
- **Coach settings** has a Coach profile page to change the coaching answers later.
- **Primary goals:** Get fit, Stay consistent, First race, Beat a PR, Get faster, Go longer, Triathlon, Have fun.
- **Widget icons** use the app's color for each workout type, faded once the workout is done.
- **The first tab** is named Training Plans for everyone.
- **Limits (my calls):** an athlete can have up to 10 requests waiting. Two letters are needed to search. Co-coach search (`search_coaches`) is for coaches only.
