# Analytics events

Sent to Firebase Analytics only from release builds and only while the user
shares usage data (Settings). Only fixed names and numbers, never anything
the user typed. Code: `AppEvents` (`lib/src/domain/usage/app_events.dart`).
Add each new event to the code and to this table in the same change.

| Event | When | Params |
|---|---|---|
| `pro_view` | The paywall opened while not Pro | none |
| `pro_buy` | Buy on the paywall finished | `result` (`purchased`, `cancelled`, `pending`, ... from `PurchaseResult`) |
| `pro_restore` | Restore on the paywall finished | `result` |
| `review_prompt` | A good moment for the rating prompt (`ReviewPrompter.moment`) | `source` (the app's own enum: list its values here), `result` (`cooldown`, `few_moments`, `too_soon`, `unavailable`, `requested`), `moments` (good moments since the start or the last ask, this one included) |

User property `pro`: `yes` or `no` (`Analytics.setPro`), set at start and on
each change, so every report can compare the two groups.

Notes:

- Some names are reserved: Firebase refuses `notification_open`, `ad_click`,
  `ad_reward`, `error` and others with an error, in release builds too
  (`_reservedEventNames` in `firebase_analytics`).
- Register each param (and `pro`, user-scoped) as a custom dimension before
  the build that sends it: reports never show it for the time before.
- Screens are logged by `App` (`logScreen`, route patterns such as
  `/settings`), not here.
- Log what a decision needs, not every action: a count per tap is noise.
  A summary at the end (a score, a total) beats one event per step.
- Firebase limits: names up to 40 characters, 25 params each. A param shows
  in reports only once registered as a custom dimension.
- A purchase left pending and finished later is not logged.
- `review_prompt`: the template calls `moment` nowhere, so it logs nothing
  until the app does. `result` is the first check that held it back, in
  this order: asked in the last 120 days, fewer than 3 moments, under 3 days
  since the first one. `unavailable`: the store could not ask. `requested`
  does not mean the card showed: the stores limit it and never say. Many
  `few_moments` and few `requested` means the moments are too rare.
