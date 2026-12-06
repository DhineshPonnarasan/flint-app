# 16 — Stage 0 test matrix

**Status:** plan. Nothing implemented.
**Scope:** tests for the experiment harness only. Stage 0 does not test routine behaviour (none exists).

---

## 1. Levels and what each can prove

| Level | Proves | Cannot prove |
|---|---|---|
| Unit | assignment, fingerprint, codec, retention, metric math | real UI, real sessions |
| Integration (view model + study) | arm gating, event emission on state changes, no start-path change | OS behaviour |
| Compose / SwiftUI UI test | chips render, Hardcore disclosure unchanged, decline path | real enforcement |
| Manual device | real start outcomes, share-sheet export, purge across clock changes | statistical results (that is the study) |

---

## 2. Matrix

| # | Area | iOS | Android | Level |
|---|---|---|---|---|
| T1 | Install ID generated once, stable across relaunch | New | New | Unit |
| T2 | Assignment deterministic for a given (installID, salt) | New | New | Unit |
| T3 | Assignment persisted; never re-rolled | New | New | Unit |
| T4 | 50/50 split on 10,000 synthetic IDs (±2%) | New | New | Unit |
| T5 | No study writes before consent | New | New | Unit + UI |
| T6 | Decline → control UI, zero events | New | New | UI |
| T7 | Accept → `study_consent` exactly once | New | New | Unit + UI |
| T8 | JSONL encode/decode round-trip | New | New | Unit |
| T9 | Unknown key rejected (allowlist) | New | New | Unit |
| T10 | Truncated final line ignored | New | New | Unit |
| T11 | Rotation at 5,000 lines / 1 MB | New | New | Unit |
| T12 | Purge removes >90-day lines, keeps newer | New | New | Unit |
| T13 | Fingerprint stable; no raw group ID in output | New | New | Unit |
| T14 | Fingerprint changes when duration/tier/targets change | New | New | Unit |
| T15 | Treatment chip prefills and does not auto-start | New | New | UI |
| T16 | Chip sets group + duration + tier (iOS) | New | N/A | UI |
| T17 | Chip sets apps + duration + tier (Android), partial fallback logged | N/A | New | Compose |
| T18 | `sheet_opened` / `timer_inline` emitted on entry | New | New | UI |
| T19 | `config_changed` emitted once per field per flow | New | New | Unit + UI |
| T20 | `start_submitted` carries correct fingerprint/tier/duration/count | New | New | Unit |
| T21 | `start_result.ok` mirrors the real start outcome | New | New | Integration |
| T22 | `start_result.reasonClass` maps known failures only | New | New | Unit |
| T23 | `session_end` route/bucket emitted on completion and early end | New | New | Integration |
| T24 | `break_used` emitted on ordinary break | New | New | Integration |
| T25 | `export` emits line count and dropped count | New | New | Unit |
| T26 | Logger I/O failure never crashes and never blocks start | New | New | Unit (fault injection) |
| T27 | Metric calculations reproduce fixture datasets | New | New | Unit |
| T28 | Study code has no forbidden imports | New | New | Static |
| T29 | Changed-file allowlist holds | New | New | CI |
| T30 | No new permissions / no network in the study build | New | New | Static + build |

---

## 3. Hardcore protection tests (must be unchanged)

| # | Assertion |
|---|---|
| H1 | The Hardcore disclosure dialog text and buttons are identical in arms A and B (golden string comparison) |
| H2 | A treatment chip never pre-confirms Hardcore; `confirmed` remains `false` until the user acts |
| H3 | Starting Hardcore from a config chip requires the same confirmation as from a manual setup |
| H4 | `start_submitted.tier = hardcore` is emitted **before** the confirmation, and `start_result.ok` only after success — no fabricated success |
| H5 | Cancelling the Hardcore dialog produces no `start_result`, and the flow is counted as abandoned |
| H6 | No study event can cause a Hardcore session to be started, stopped, or weakened |
| H7 | With logging disabled, Hardcore start/stop behaviour is byte-identical (spy on `startBlockNow` arguments) |

---

## 4. Abandonment tests

| # | Assertion |
|---|---|
| A1 | `sheet_opened` with no submit for 10 minutes counts as abandoned exactly once |
| A2 | Opening, editing, and closing without submitting marks `edit_rate` but not `start_submitted` |
| A3 | Reopening creates a new flow; the abandoned flow is not merged |
| A4 | A failed start followed by a retry in the same flow does not count as abandonment |
| A5 | Abandonment on Android (`timer_inline`) is measured from the first interaction, not from screen entry |
| A6 | Force-quitting mid-flow leaves a dangling `sheet_opened`; the analyser treats it as abandoned, never as a start |

---

## 5. Crash and failure injection

| # | Injection | Expected |
|---|---|---|
| C1 | Disk full on append | start still succeeds; `dropped` increments; no crash |
| C2 | Corrupt JSONL line | reader skips it; export continues |
| C3 | Permission revoked mid-flow | `start_result.ok = false`, `reasonClass = permission` |
| C4 | Process killed after `start_submitted`, before `start_result` | dangling submit; analyser excludes it from `ok` counts and reports it |
| C5 | Clock moved backwards | events still ordered by `seq`; retention uses `max(ts, lastTs)` to avoid over-purging |
| C6 | Export while a write is in flight | export sees a consistent snapshot (read file after closing append handle) |
| C7 | Consent revoked during a session | logging stops immediately; existing file deleted at next opportunity |

---

## 6. Assignment tests

| # | Assertion |
|---|---|
| R1 | Same install ID + salt always yields the same arm (1,000 iterations) |
| R2 | Different salts on the same install ID may differ (documents reinstall behaviour) |
| R3 | Arm is written once and read thereafter; deleting the arm key does not re-roll within a session |
| R4 | Distribution over 10,000 synthetic IDs is 50 ± 2% |
| R5 | Arm is not derivable from any exported field other than the `arm` value itself |

---

## 7. UI tests

**iOS (`FlintFixtureUITests` style, DEBUG fixtures):**
- treatment chips render only when `arm == B` and consented;
- three chips maximum;
- tapping a chip opens the sheet with duration/tier/group applied;
- decline path shows control UI and no chips;
- Hardcore dialog golden text.

**Android (Compose tests + `testDebug`):**
- chips render in `TimerScreen` when assigned B;
- tapping sets draft apps/duration/tier and does **not** start;
- partial resolution path shows duration+tier only and logs `prefill_partial`;
- consent dialog appears once.

---

## 8. Device testing plan

| Test | Device | Why device |
|---|---|---|
| D1 | iPhone (physical) | Real Screen Time authorization; start success/failure outcomes are real |
| D2 | iPhone | Hardcore disclosure + confirmation under real conditions |
| D3 | iPhone | Share-sheet export and file inspection |
| D4 | Android stock (A15) | Accessibility + UsageStats + overlay; inline start outcome |
| D5 | Android OEM | Force-stop and reboot; verify no duplicate/lost lines beyond the last write |
| D6 | Both | 90-day purge across a real clock change (set device clock forward) |
| D7 | Both | Role-swap sanity: same participant, both arms cannot occur (install-level assignment) |

**Minimum:** 1 iPhone + 1 stock Android. Recommended: + 1 OEM Android.

**Entitlement:** Stage 0 development builds do **not** need the Family Controls *distribution* entitlement. TestFlight distribution of the study build does; direct-to-device installs do not.

---

## 9. What cannot be tested without devices or entitlements

| Item | Blocker |
|---|---|
| Real start success/failure classification (`capacity`, `permission`) | Physical device + granted/revoked permissions |
| Hardcore confirmation under real OS UI | Physical device |
| Export through the real share sheet / FileProvider | Physical device |
| Force-stop line-loss behaviour | Physical Android |
| Retention across a real clock change | Physical device (simulator clock control is unreliable) |
| Any enforcement claim | Out of scope — Stage 0 makes none |
| TestFlight distribution | Apple Developer account; distribution entitlement for the app/extension bundle IDs |

---

## 10. Regression gates

1. `make verify-ios` and `make verify-android` pass unchanged.
2. Existing test suites untouched and green (no assertions deleted or skipped).
3. `verify_local_first_apk` passes (no network permission added).
4. Changed-file allowlist proves no protected file was edited.
5. No existing UI test changes its expected copy except the new chip row.
6. No new dependency in either build file.

---

## 11. Test file proposal

| Platform | File |
|---|---|
| iOS | `ios-app/Tests/Stage0StudyTests.swift` (assignment, fingerprint, codec, retention, metrics) |
| iOS | `ios-app/Tests/Stage0EventAllowlistTests.swift` (schema + forbidden keys) |
| iOS | extend `ios-app/UITests/FlintFixtureUITests.swift` (chips, decline, Hardcore) |
| Android | `feature-blocklist/src/test/.../study/Stage0StudyTest.kt` |
| Android | `feature-blocklist/src/test/.../study/Stage0EventCodecTest.kt` |
| Android | `feature-blocklist/src/test/.../study/Stage0MetricsTest.kt` |
| Android | `feature-blocklist/src/testDebug/.../study/Stage0ChipsTest.kt` (Compose) |
| Android | `feature-blocklist/src/testDebug/.../study/Stage0HardcoreUiTest.kt` |

No device-only test is replaced by these.
