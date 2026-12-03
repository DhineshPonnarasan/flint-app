# Streak semantics decision

Status: implementation note for the streak semantics reconciliation.

## Decision

Three concepts are separate and must not be collapsed:

1. **`currentStreak`** — the user's active consecutive completed/recovered-day run,
   anchored on today or yesterday (or recorded-tomorrow anchor per PR-head rule).
   It is bounded by `historyStart` and the today/yesterday grace rule, but **not**
   capped by the 30-day rolling window.
2. **`bestRecordedStreak`** — the longest retained completed/recovered-day run since
   `historyStart`. Derived only, never a persisted counter. It preserves authenticated
   compaction checkpoints and is **not** capped by the 30-day rolling window. UI label
   remains "Best recorded streak".
3. **`rolling30DayBestStreak`** — the longest completed/recovered-day run inside the
   rolling 30-local-day window (today plus preceding 29 local days in the current
   device zone). It is an independent projection and must never replace or reduce
   `bestRecordedStreak`.

The 30-day window is a **derived calculation window** for rolling best and rolling
continuity projections, not raw-event retention, not the Insights day strip, and not
the durable `historyStart`.

For both platforms:

- Rolling window = today plus the preceding 29 local calendar days in the device's
  **current** time zone. Effective rolling start = `max(stored historyStart, today - 29 local days)`.
- `currentStreak` and `bestRecordedStreak` use days since `historyStart` (lifetime retained history).
- `rolling30DayBestStreak` uses only day keys inside the rolling window. A closed
  compaction checkpoint has no stored date, so it cannot be attributed to the rolling
  window; only retained days and the open tail joined at the window boundary may count.
- A row more than one day ahead is corrupt and never credits; a row exactly one day
  ahead is the PR-head recorded-zone anchor and may credit one day, consuming one of
  the 30 rolling-window days when the window is the binding floor.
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

- Android: `FocusHistoryAggregator` returns `currentStreak`, `bestRecordedStreak` (lifetime),
  and `rolling30DayBestStreak`. `HistoryBestStreak` provides `bestWith` (lifetime) and
  `windowedBestWith` (rolling, no closed-checkpoint date attribution).
- iOS: `FlintHistorySummary` exposes the same three fields. `FlintHistoryAggregator` has
  static helpers `currentStreak`, `bestRecordedStreak` (lifetime), and
  `rolling30DayBestStreak` (windowed).
- Recovery's prior day remains governed by cooldown/history-start rules; no policy or
  committer source was changed.

## UI exposure

The existing Insights "Best recorded streak" UI remains bound to lifetime
`bestRecordedStreak`. `rolling30DayBestStreak` is computed and carried in the summary
for parity/verification but is not exposed as a separate UI field in this change.

## Verification coverage

Android and iOS parity tests cover lifetime best beyond 30 days, rolling best capped at 30,
current streak uncapped by rolling window, day -29/-30 boundary, current-zone boundary
rebucketing, DST fall-back, recorded-tomorrow anchoring vs. further-future rejection,
malformed terminals, compaction/checkpoint lifetime preservation, and production-store
reopen without pruning old events.
