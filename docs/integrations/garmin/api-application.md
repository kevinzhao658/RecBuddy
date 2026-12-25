# Garmin Connect Developer Program application (Starter)

Answers for Garmin's Starter access request form, ready to paste. Drafted
2026-11-29 to match the COROS application (`../coros/api-application.md`).

- Form: https://www.garmin.com/en-US/forms/StarterGarminConnectDeveloperAccess/
- Garmin paused new applications from spring to October 2026 and then reopened
  the program with two business tiers. **Starter** is the one open to
  individual developers and startups. It covers the Activity and Training APIs
  with push delivery only, no historical backfill, and a limited number of
  users. **Enterprise** (unlimited users, pull, history) is requested later
  through the developer portal.
- Under Starter, Garmin labels the app "unverified" until it reviews it, and
  may limit new user connections during that review. A public website and
  privacy policy are required (both exist).
- The legal gate applies when the integration ships. The privacy policy (all
  three copies) must name Garmin as a data source before launch, and Garmin's
  attribution rules apply wherever Garmin data appears.

## Still needed from Kevin

- **Mailing address, city, state, and postal code.** The form requires a
  business address. Use the one you want Garmin to have on file.

## Form answers

| Field | Answer |
|---|---|
| Company Name | RecBuddy (operated by Kevin Zhao, individual developer; LLC in formation) |
| Company Website URL | https://recbuddy.app |
| Company Privacy Policy URL | https://recbuddy.app/privacy |
| Contact Name | Kevin Zhao |
| Job Title | Founder |
| Email address | support@recbuddy.app |
| Address, City, Country & State, Postal Code | *Kevin to provide* |
| Primary business service | Coaching & Training Programs |
| Industry | Personal Training & Coaching |
| APIs | Activity API, Training API |
| Connected Garmin users in 12 months | 0-100 |
| Contact with Garmin already | No |

### Overview of the application

> RecBuddy is a running-coaching app on the App Store and the web. Coaches build
> training plans in the RecBuddy web app, and athletes follow them in the iOS
> app, log results, and message their coaching team. An athlete connects their
> Garmin account from RecBuddy's settings. With the Activity API, each completed
> run or ride arrives automatically and is logged against the workout the coach
> planned for that day, so neither the athlete nor the coach re-enters it. With
> the Training API, the coach's planned workouts are sent to the athlete's
> Garmin Connect calendar so they can follow them on their watch. The athlete
> can disconnect Garmin at any time in Settings.

### Business model

> RecBuddy is free for coaches and athletes today. We plan to offer paid athlete
> subscriptions through Apple's in-app purchase system. Garmin data is used only
> to provide the coaching features to the athlete and their own coaches. We do
> not sell it, share it with advertisers, or use it to train AI models.

### Third parties that process Garmin data

> - Supabase: our database, authentication, and serverless functions. Garmin
>   activity data is received by a Supabase Edge Function and stored in our
>   Supabase Postgres database.
> - Vercel: hosts the RecBuddy coach web app, which displays the stored results
>   to the athlete's coaches. Vercel does not store Garmin data.
>
> No analytics, advertising, or AI providers receive Garmin data.
