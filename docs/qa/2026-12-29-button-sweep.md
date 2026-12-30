# Button and field test, 2026-12-29

Every screen of the iPhone app, as an athlete on a small iPhone (SE size) and as a coach on an iPhone 17, against the local server. All nine bugs are fixed and were retested unless noted.

| # | Where | What was wrong |
|---|---|---|
| 1 | Sign-up | An error could show out of view, so the main button seemed to do nothing. It now shows beside the button. |
| 2 | Sign-up | "Enter your name first." stayed after the name was filled in. |
| 3 | Sign-up, Profile | Tapping the middle of an experience card did nothing. The same gap was closed on the month's days, the effort and sport choices, report reasons, and the buttons for confirming a synced activity (not retested: that screen needs Apple Health). |
| 4 | Workout form | Save is at the top, but its error showed at the end of the page. Not retested: it needs a failed save. |
| 5 | Settings > Email | "Resend in a minute" never turned back on, and a failed resend said nothing. Not retested: the local server can't send email. |
| 6 | Profile photo | Photos over 5 MB were refused, and HEIC photos were uploaded labeled as JPEG. Every photo is now converted and shrunk. |
| 7 | App-wide | "Are you sure?" questions opened as small bubbles, some with no Cancel. They are now centered pop-ups. |
| 8 | Chat photos | They uploaded up to three times wider than intended. |
| 9 | Workout page | After "Mark as not done", completing the workout again erased its heart rate, effort, and note. They are now filled in. |

Not testable on a simulator: real Apple and Google sign-in, push notifications, Apple Health data, and confirmation emails.
