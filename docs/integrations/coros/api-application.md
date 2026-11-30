# COROS Partner API application

Answers for the COROS API Application form, ready to paste. Kevin decided on
2026-11-29 to apply now as an individual, to request workouts in plus plans out,
and to use support@ plus his Gmail as contacts.

- Form: https://coros-teams.feishu.cn/share/base/form/shrcnLqSduZsaNhbvDJTO2x0Vlf
  (linked from COROS's "Submit an API Application" article)
- COROS also asks for an email to **api@coros.com** with company details,
  technical contacts, and OAuth redirect URIs. That email is drafted below.
- Logos: `docs/integrations/coros/logos/` (144, 102, 120, and 300 px PNGs of
  the neon bolt Kevin picked on 2026-11-29, plus a 1024 px master). The App
  Store icon is still the flat bolt.

## Before submitting

- Read the **COROS API Agreement** (question 21, a PDF on Dropbox) and the
  application terms at the top of the form. Questions 20 and 21 ask whether you
  agree, so only you can answer them.
- COROS lists "registered company" and "established user base" as Partner
  requirements. This application is honest that RecBuddy is run by an individual
  and has fewer than 150 active users. COROS may hold or decline it. If they
  do, the self-service COROS MCP connection needs no approval and covers reading
  workouts and pushing plans for each athlete who connects.
- COROS requires partners to have a login portal and support page for the
  integration before going live. Both get built with the integration.
- The legal gate applies when the integration ships, not now. The privacy
  policy (all three copies) must name COROS as a data source before launch.

## Form answers

| # | Question | Answer |
|---|---|---|
| 1 | Platform / Application Name | RecBuddy |
| 2 | Company Name | RecBuddy (operated by Kevin Zhao, individual developer; LLC in formation) |
| 3 | Primary Contact Email | support@recbuddy.app |
| 4 | Secondary Contact Email | kevinzhao658@gmail.com |
| 5 | Privacy Officer Email | support@recbuddy.app |
| 6 | Company Owner Name and Title | Kevin Zhao, Founder |
| 7 | Platform / Application URL | https://recbuddy.app |
| 8 | Description (100 characters max) | Running coaches build training plans in RecBuddy, and athletes follow them and log every workout. *(97 characters)* |
| 9 | Total Active Users | 0-150 |
| 10 | Primary Region | United States |
| 11 | API functions | Activity / Workout Data Sync (one way, COROS to your platform); Structured Workouts and Training Plans Sync (from your platform to COROS) |
| 12 | Authorized Callback Domain | https://recbuddy.app and https://dclxyvtxwibtilnatyqp.supabase.co |
| 13 | Workout push endpoint URL | https://dclxyvtxwibtilnatyqp.supabase.co/functions/v1/coros-webhook |
| 14 | Service status check URL | https://dclxyvtxwibtilnatyqp.supabase.co/functions/v1/coros-webhook/status |
| 15 | Bluetooth / ANT+ protocol | N/A |
| 16 | Personal or public use | Public |
| 17 | Commercial or non-commercial | Commercial |
| 18 | Intended use of data | See below |
| 19 | Expected Integration Launch Date | Optional. Suggested: March 1, 2027 |
| 20 | Agree to the COROS API Application Terms | Kevin's decision after reading them |
| 21 | Agree to the COROS API Agreement | Kevin's decision after reading it |
| 22 | Your name | Kevin Zhao |
| 23 | Submit Date | The day you submit |
| 24 | Logos | Upload all four PNGs from `logos/` |

Answers 13 and 14 are the planned addresses of the webhook RecBuddy will build.
They don't respond yet, and they must be live before the integration launches.
Answer 12 lists the Supabase domain because the OAuth callback finishes in a
Supabase Edge Function.

### Question 18: intended use of data

> RecBuddy connects runners with their coach. An athlete links their COROS
> account from the RecBuddy app, and RecBuddy imports their completed runs and
> rides (date, distance, duration, pace, and average heart rate) so each one is
> logged against the workout their coach planned for that day. The athlete and
> the coaches on their team see those results; no one else does. In the other
> direction, RecBuddy sends the coach's planned workouts to the athlete's COROS
> watch so they can follow them on the run. We store only the activity fields we
> show, never sell or share the data, never use it for advertising, and delete it
> when the athlete disconnects COROS or deletes their RecBuddy account.

## Email to api@coros.com

Subject: Partner API application: RecBuddy

> Hello COROS API team,
>
> I've submitted the COROS API Application form for RecBuddy, a running-coaching
> app on the App Store. Coaches build training plans on the web, and athletes
> follow them and log results in the iOS app. We'd like athletes to import their
> COROS runs and rides automatically and to receive their coach's planned
> workouts on their watch.
>
> - Company: RecBuddy, operated by Kevin Zhao as an individual developer (LLC in formation)
> - Technical contact: Kevin Zhao, support@recbuddy.app, kevinzhao658@gmail.com
> - OAuth redirect domains: https://recbuddy.app and https://dclxyvtxwibtilnatyqp.supabase.co
> - Workout push endpoint (planned): https://dclxyvtxwibtilnatyqp.supabase.co/functions/v1/coros-webhook
>
> RecBuddy is in an early stage, and we've already identified a small pilot
> group of athletes who will use the COROS integration first. I'm happy to share
> more detail or start with a limited test integration if that helps your review.
>
> Thank you,
> Kevin Zhao
> RecBuddy, https://recbuddy.app
