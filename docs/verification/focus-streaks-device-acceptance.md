# Focus Streaks — physical-device acceptance

Human-run checklist for Insights Focus Streak on **real hardware** (or a disposable
debug install). Unit tests cover aggregation; this script proves presentation and
persistence after real completed sessions.

Record: platform, device model, OS version, timezone, Flint commit SHA, build variant,
and screenshots at each checkpoint below.

## Contract reminders

- A day counts only after a **confirmed completed** focus session ends on that
  **local calendar day** (this device’s **current** time zone).
- Current streak anchors on today if completed, otherwise yesterday if completed;
  otherwise current = 0.
- **Missing a day breaks the streak only after that entire local calendar day has
  elapsed** with no completed session. Checking Insights *during* an incomplete today
  while yesterday completed still shows an active streak (yesterday anchor).
- Best recorded streak is derived from retained history since `historyStart` — not an
  all-time claim. UI label: “Best recorded streak”.
- Event timestamps are absolute instants; changing the device time zone can rebucket
  historical days and change streak numbers without deleting history.

## Setup without touching production history

Prefer a **fresh debug install**, a secondary test device, or clear Focus history from
Insights/Settings on a disposable profile before starting.

Do **not** hand-edit App Group / on-disk history. Do **not** credit Emergency Pass,
schedules, Time Limits, Open Limits, or ended-early sessions.

Use short Easy timer sessions (1–2 minutes) that run to a confirmed completion.

**iOS UI-only preview** (`-FlintUIPreviewHistory`) uses a temp store and is useful for
layout/copy checks only — it does **not** satisfy this acceptance script.

## Script

Assume local calendar days `D0`, `D1`, `D2`, … . Complete at most one qualifying session
per day unless testing same-day multiples.

| Step | When | Action | Expected current | Expected best | Screenshot checkpoint |
| --- | --- | --- | ---: | ---: | --- |
| S1 | Day D0 | Complete focus session #1 | 1 | 1 | A — streak card after first completion |
| S2 | Day D1 | Complete focus session #2 | 2 | 2 | — |
| S3 | Day D2 | Complete focus session #3 | **3** | **3** | B — three-day active streak |
| S4 | Day D3 | **Do not** complete any focus session. Open Insights **during** D3 | **3** (yesterday/today anchor still valid while D2 completed and D3 not yet fully missed) | **3** | C — incomplete today, streak still active |
| S5 | Day D4 (after D3 fully elapsed) | Open Insights with no completion on D3 or D4 yet | **0** | **3** | D — “No active streak”, best still 3, restart footnote, strip preserves history |
| S6 | Day D4 | Complete a new focus session | **1** | **3** | E — restarted streak of 1 |
| S7 | Days D5–D7 | Complete one session each day (four-day run: D4…D7) | **4** | **4** | F — best updates when current exceeds prior best |
| S8 | After S7 | Force-stop / swipe away Flint, relaunch, open Insights | **4** | **4** | G — persistence after restart |

### Break-day timing (corrected)

- After S3 (streak = 3), skipping **all** of day D3 does **not** show current = 0 while
  you are still on D3 if D2 completed — the yesterday/today rule keeps the streak alive
  through the incomplete day.
- Current becomes **0** only once a **full** local day without a completion has passed
  and neither today nor yesterday is a completed day (here: on D4 before the new
  session, after D3 ended with zero completions).

### Optional timezone check

Change the device time zone across a near-midnight completion and reopen Insights.
Numbers may change (rebucket); history events must remain. Screenshot H optional.

## Platform notes

- **iOS:** Insights → Focus streak card (`history.streak`). Use iPhone hardware for
  real session completions; Screen Time authorization required to run sessions.
- **Android:** Insights → Focus streak card. Use a debug build on `flint-test` emulator
  only for layout smoke; acceptance requires a device/user who can complete timers.

## Pass criteria

All of A–G captured on both platforms with the expected current/best values above, no
shaming copy at streak 0, and no loss of historical completed sessions after the break.
