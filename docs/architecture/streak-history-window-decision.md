# Streak history-window decision

Status: implementation note for the 30-day streak requirement.

## Decision

The 30-day value is a **derived streak calculation window**, not raw-event retention,
the Insights day strip, or the durable `historyStart` used for eligibility history.

For both platforms:

- Window = today plus the preceding 29 local calendar days in the device's **current**
  time zone.
- Effective streak start = `max(stored historyStart, today - 29 local days)`.
- Current streak, best recorded streak, and recovered-day continuity use only day keys
  inside that window. Two further rules apply at the edge: a row more than one day ahead is
  corrupt and never credits; a row exactly one day ahead is the PR-head recorded-zone anchor
  (a completion stamped in a zone ahead of the device) and may credit one day. This preserves
  PR #275's recorded-zone behavior while still capping the run at 30 creditable days.
- Stored event timestamps remain absolute instants and are never rewritten or pruned by
  this rule. The existing 400-day retention policy is unchanged.

## Evidence

Exact repository and PR evidence does **not** state which of the four candidate meanings
was intended. The statements below establish what the 30-day value is *not*:

| Source | Exact wording | Consequence |
| --- | --- | --- |
| `docs/architecture/focus-history.md`, FH-14 | "retention drops sessions whose last event is older than 400 days, never half a session" | 30 days is not raw-event retention. |
| `docs/verification/focus-streaks-device-acceptance.md:19-20` | "Best recorded streak is derived from retained history since `historyStart` — not an all-time claim. UI label: “Best recorded streak”." | Best is derived, but bounded by `historyStart`, not a stored counter. |
| Same file, lines 21-22 | "Event timestamps are absolute instants; changing the device time zone can rebucket historical days and change streak numbers without deleting history." | The window must be computed in the current zone; events stay untouched. |
| `docs/architecture/focus-history.md:229-231` | "Number of consecutive local days, ending today — or ending yesterday when today has no completed session yet — each with at least one recorded `completed` terminal ... Days before history start break the streak." | Streak is a projection over local day keys. |
| PR #275 body | "Best recorded streak is the longest retained run, derived from history." | Confirms derived best, not an all-time claim. |
| PR #275 body | "Days are computed in the device's current time zone on every aggregation; changing zone rebuckets without rewriting stored timestamps." | Confirms current-zone rebucketing. |
| PR #275 added `docs/architecture/streak-best-retention.md` | "It is the only carrier of the rolling 30×24 h allowance once Clear History has removed session rows; recovery rows are no longer retained for the cooldown." | The PR's explicit 30-day rule is the recovery cooldown, not the streak window. |
| PR #275 inline review, `FocusHistoryStore.kt:612` | "... while the 30-day allowance is consumed ..." | Again refers to the recovery allowance. |

The seven-day strip remains presentation-only: `FocusHistoryAggregator.summarize`
defaults to `today - 6..today` on Android and `dayCount: Int = 7` on iOS. Clear-history
and eligibility `historyStart` remain durable store facts; this change only narrows the
derived day-key set used for streak continuity.

Because repository/PR text does not choose among the four interpretations, this
implementation follows the explicit 30-local-day requirement supplied with the task and
records the ambiguity here instead of inventing an unsupported product claim.

## Cross-platform behavior

- Android: `FocusHistoryAggregator.STREAK_HISTORY_WINDOW_DAYS = 30`,
  `streakWindowStart(today)`, and `effectiveStreakHistoryStart(historyStart, today)`.
- iOS: `FlintHistoryAggregator.streakHistoryWindowDays = 30`,
  `streakWindowStart(today:calendar:)`, and
  `effectiveStreakHistoryStart(historyStart:today:calendar:)`.
- Recovery's prior day (`today - 2`) is always inside a 30-day window when it is inside
  retained history; no policy or committer source was changed.

## Verification coverage

Android and iOS parity tests cover day -29 included, day -30/-31 excluded, a 31-day
retained run capped at 30, current-zone boundary rebucketing, DST fall-back, recorded-tomorrow
anchoring vs. further-future rejection, malformed terminals, and production-store reopen
without pruning old events.
