# 18 — Stage 0 protocol amendment 01 (pre-implementation)

**Status:** proposed amendment, requires founder acknowledgement before implementation.
**Amends:** `12-stage-0-prefill-experiment.md` §8.2 (guardrails) and `15-stage-0-event-dictionary.md` §4.6–4.7.
**Does not change:** the registered primary metric `repeat14`, the arms, the randomisation, the sample size, or the decision thresholds.

---

## 1. Why an amendment is needed

The approved file allowlist (`14` §4) cannot emit two registered guardrails:

- `break_used`: there are **no break events anywhere in `feature-blocklist`**; breaks originate in `blocking-overlay` and are recorded in `core-history`.
- `session_end` with a real route: outcomes live in `TimerViewModel` (carrying staged user work) and in the history projection, not in the allowlisted screen.

Founder condition §3 is explicit: retain a guardrail **only** if an existing read-only, privacy-safe source can measure it; otherwise document its removal. This amendment resolves both without adding hooks, without touching user WIP, and without inventing proxies.

---

## 2. Source evidence

| Fact | Evidence |
|---|---|
| Break grants are persisted as history events | `HistoryEventType.BREAK_STARTED` / `BREAK_ENDED` (`core-history/HistoryEvent.kt:8`); emitted from `ProtectionLifecycleKind.BREAK_STARTED` by `app/.../ProtectionHistoryEventAdapter.kt:143–147`; produced by `blocking-overlay/.../OrdinaryProtectionPolicy.kt:83` |
| Session outcomes are computed, not inferred | `FocusHistoryAggregator.kt:8` (`SessionOutcome { RUNNING, COMPLETED, ENDED_EARLY, SUPERSEDED, UNCONFIRMED }`), `FocusSession.outcome`, `FocusSummary.sessions` |
| Per-session break count exists and is nullable | `FocusSession.breaks: Int?` (`FocusHistoryAggregator.kt:20`) — null means unknown, never zero |
| The projection is available read-only to the app | `FocusHistoryBridge.summaries` (`core-history/FocusHistoryBridge.kt`), already consumed by `TimerHistoryViewModel` and `StatsViewModel` |

No new event, permission, or write path is required.

---

## 3. Amended metric definitions

| Metric | Source | Formula | Availability |
|---|---|---|---|
| **`repeat14` (primary)** | study log `start_result(ok)` | unchanged: ≥3 starts sharing one fingerprint within 14 days of first start | **Measured** |
| `completion_rate` | `FocusSummary.sessions` at export | `COMPLETED ÷ (COMPLETED + ENDED_EARLY + SUPERSEDED)` | **Measured** over terminal sessions |
| `break_rate` | `FocusSession.breaks` at export | `Σ breaks ÷ terminal sessions`, where `breaks != null`; sessions with `breaks == null` counted as unknown and excluded from the numerator/denominator | **Measured with a reported unknown count** |
| `hardcore_share` | study log `start_submitted.tier` | unchanged | **Measured** |
| `session_end` event | — | **removed** from the study log | Replaced by the export summary |
| `break_used` event | — | **removed** from the study log | Replaced by the export summary |

**Not measured (must be reported as unavailable, never as zero):**
- any screen-time or wellbeing outcome;
- breaks for sessions whose history record has `breaks == null`;
- any participant who cleared focus history during the window (their denominator is incomplete — reported, not silently dropped).

**`completion_rate` is explicitly not "completed-history-only":** the denominator includes early ends, supersessions and (separately reported) unconfirmed records. `RUNNING` sessions are excluded from the denominator and reported as a count.

---

## 4. Change to the export

The participant export gains one derived block, computed **at export time** from the local history projection:

```json
{"kind":"guardrail_summary","v":1,
 "terminalSessions":12,"completed":7,"endedEarly":4,"superseded":1,
 "unconfirmed":1,"running":1,
 "breakSessions":3,"breaksTotal":5,"breaksUnknownSessions":2,
 "historyStartEpochMs":1761000000000,"historyCleared":false}
```

Rules:
- Counts only. No session names, no app names, no timestamps of individual sessions, no durations.
- Written to the same export file as the event lines, or as a sibling `summary.json` in the same export.
- `historyCleared` is a best-effort inference (`historyStartEpochMs` later than the first study event); if it cannot be determined, emit `null` and report as unknown.
- No raw history leaves the device.

---

## 5. Privacy impact

| Check | Result |
|---|---|
| New data collected | No new field about the person; the summary is derived from data Flint already stores |
| New permissions | None |
| Network | None; export remains participant-initiated |
| Re-identification risk | Counts only; no app identifiers, no timestamps per session |
| Retention | Summary lives inside the export only; the device keeps no new file |

---

## 6. Baseline test failure (recorded, not fixed)

| Field | Value |
|---|---|
| Test | `AppDetailCopyTest > times show the weekday only when not today` |
| Platform | Android, `:feature:feature-blocklist:testDebugUnitTest` |
| Symptom | `expected:<1:30[?]PM> but was:<1:30[ ]PM>` — narrow no-break space (U+202F) vs regular space |
| Cause | JDK/CLDR locale-data formatting difference; not a product defect |
| Host observed | Windows, JDK 17.0.17, `Eastern Standard Time` |
| Action | **Do not modify** the test or production formatting to force green |
| macOS check | Reproduce with `./gradlew :feature:feature-blocklist:testDebugUnitTest --tests '*AppDetailCopyTest*'` and record the host locale/JDK. If it passes on macOS, record the platform difference; if it fails, it is the same known baseline failure. |
| Reporting | New failures are reported separately from this one |

---

## 7. Change log

| # | Change | Reason |
|---|---|---|
| A1 | `break_rate` sourced from `FocusSession.breaks` (nullable, unknown-aware) | No break events in the allowlisted screen; existing history already records them |
| A2 | `completion_rate` defined over terminal outcomes, not completion-only | Founder condition: real outcomes required |
| A3 | `session_end` and `break_used` removed from the study log | Unemittable within the allowlist; replaced by the export summary |
| A4 | Export gains a counts-only `guardrail_summary` | Needed to compute A1/A2 without network or raw history |
| A5 | Primary metric, arms, randomisation, sample size, thresholds unchanged | Preserve the registered protocol |

---

## 8. Approval requested

Acknowledge A1–A5 before implementation. Without it, Stage 0 would either ship without guardrails or require hooks outside the approved allowlist.
