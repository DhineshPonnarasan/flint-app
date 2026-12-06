# 14 — Stage 0 implementation plan

**Status:** preparation only. **Nothing implemented.** Stage 1 remains locked.
**Authorization:** D1–D7 approved 2026-11-19, Stage 0 only (`11-founder-decision-register.md`).
**Companions:** `12` (protocol), `15` (event dictionary), `16` (test matrix), `17` (rollout/rollback).

---

## 1. Scope guard

Stage 0 may add:
- a local experiment assignment,
- a consent surface,
- a local append-only event log,
- a treatment chip row that **prefills existing fields**,
- a local JSONL export.

Stage 0 may **not** add:
- a routine entity, owner, compiler, or routine persistence,
- any new rule, schedule, limit, or session behaviour,
- any change to `FlintRuleArbiter`, `FlintProtectionPolicy`, `FlintSessionController`, `BlockDecisionEngine`, `BlockOverlapPolicy`, `EditorCommitmentStore`, `ActiveRulesBridge`, or the protection contract,
- any new permission, network call, analytics SDK, or identifier.

---

## 2. Repository state at preparation time

| Item | Value |
|---|---|
| HEAD | `491afca3` |
| Branch | `feat/streaks-experience` |
| Working entries | 50 (49 pre-existing + `docs/research/smart-routines/`) |
| Worktrees | main, `flint-nfc-phase1`, `D:/flint-build/prA-worktree`, `D:/flint-build/prB-worktree`, `D:/flint-pr-review/pr-269-docfix` |
| PR worktrees | `D:/flint-pr-review/pr-268-work`, `pr-278-work` — present, untouched |

**Two observations recorded, neither caused by this work:**

1. The brief cites `docs/research/smart-routines/06-implementation-architecture.md`. **That file does not exist.** The package file is `06-architecture-and-repository-map.md`, which was read instead. No file was renamed.
2. `D:/flint-build/prB-worktree` moved from `04bcbfb7` to `eb36b857` between checks — external activity. It was not touched here.

---

## 3. Audit of the existing flows

### 3.1 iOS

| Symbol | Path / line | Behaviour |
|---|---|---|
| `TodayView.presets` | `ios-app/Flint/Features/Today/TodayView.swift:21` | Hard-coded `[("Deep study", 90), ("Reading", 30), ("Workout", 60)]` — **duration only** |
| `TodayView.actions` | `…/TodayView.swift:144–164` | Renders preset chips; tap sets `vm.durationMinutes` then `showStart = true` (`:147–150`) |
| Start entry | `…/TodayView.swift:161` | "Start focus" opens the sheet |
| `StartFocusSheet.durations` | `…/StartFocusSheet.swift:16` | `[25, 45, 60, 90]` chips |
| `durationPicker` | `…/StartFocusSheet.swift:118–147` | Chips + stepper (5…240) |
| `groupChips` | `…/StartFocusSheet.swift:191–206` | `vm.applyGroup(group)`, `Save as group` (`:78`) |
| `SessionViewModel` | `…/SessionViewModel.swift:23–25` | `selection`, `durationMinutes` (default 45), `breakLevel` (default `.harder`) |
| `applyGroup` | `…/SessionViewModel.swift:156` | Copies a saved `FlintAppGroup` selection into `selection` |
| `saveSelectionAsGroup` | `…/SessionViewModel.swift:148` | Persists a group via `FlintGroupStore` |
| `selectionCount` | `…/SessionViewModel.swift:170` | Count used for the empty-selection gate |
| `start(confirmed:)` | `…/SessionViewModel.swift:221–254` | Mints `startRequestID`, calls `prepareStartToken` + `startBlockNow` |
| Failure surface | `…/SessionViewModel.swift:36–37` | `errorText`, `needsProtectionResume` |

**Audit conclusion:** the prefill fields all exist and are public. A treatment chip can be implemented as
`vm.durationMinutes = …; vm.breakLevel = …; vm.applyGroup(group); showStart = true`
with **zero** changes to `SessionViewModel` or FlintCore.

### 3.2 Android

| Symbol | Path / line | Behaviour |
|---|---|---|
| `TimerScreen` | `android-app/feature/feature-blocklist/.../TimerScreen.kt:114` | Today tab; no sheet — start is in-place |
| `todayPresets` | `…/TimerScreen.kt:793–794` | `["deep-study","reading","workout"]` from `timerPresets` |
| Preset chips | `…/TimerScreen.kt:413–416` | `onPreset(preset.id)` → `viewModel.selectPreset(id)` |
| `onStart` | `…/TimerScreen.kt:203, 219, 621` | `viewModel.start()`; enabled by `state.canStart` and `startPrerequisite` |
| `selectApps` | `…/TimerViewModel.kt:246` | Accepts `List<InstalledApp>` |
| `selectDuration` | `…/TimerViewModel.kt:262` | Sets draft minutes |
| `selectPreset` | `…/TimerViewModel.kt:267` | Sets preset id + duration |
| `selectBreakLevel` | `…/TimerViewModel.kt:275` | Sets tier |
| `start` | `…/TimerViewModel.kt:279` | Commits the session through the existing gate |
| Start readiness | `TimerUiState.canStart` | `canEdit && validTimerDraft` |
| Templates rail | `…/BlocklistScreen.kt:521–534`, `647` | Schedule templates, unrelated to Timer |

**Audit conclusion:** duration and tier are directly settable. Applying a saved group is **not** a direct call — `selectApps` needs `InstalledApp` objects. A treatment chip must resolve the group's `AppRef` packages against the loaded installed-app list; if any package is missing, the chip must prefill duration + tier only and log `prefill_partial = true`.

### 3.3 What the treatment actually changes

| | Control (A) | Treatment (B) |
|---|---|---|
| iOS Today | 3 duration chips | Same + up to 3 **configuration** chips (group + duration + tier) |
| iOS sheet | unchanged | unchanged, prefilled |
| Android Today | 3 duration chips | Same + up to 3 configuration chips that set apps + duration + tier |
| Rules tab | unchanged | unchanged |
| Enforcement | unchanged | unchanged |

No chip starts a session automatically on either platform. The user still presses the existing start action.

---

## 4. Smallest implementation surface

### iOS (5 files: 3 new, 2 modified, 1 build setting)

| File | New/Mod | Responsibility |
|---|---|---|
| `ios-app/Flint/Features/Experiment/Stage0Study.swift` | **New** | install ID, salt, arm, consent state, config store, JSONL logger, retention purge |
| `ios-app/Flint/Features/Experiment/Stage0ConsentView.swift` | **New** | consent sheet (exact field list, retention, export, withdraw) |
| `ios-app/Flint/Features/Experiment/Stage0ConfigChips.swift` | **New** | treatment chip row (~60 lines) |
| `ios-app/Flint/Features/Today/TodayView.swift` | Modify | render chips when `arm == B && consented`; log `sheet_opened` |
| `ios-app/Flint/Features/Today/StartFocusSheet.swift` | Modify | log `config_changed`, `start_submitted`, `start_result` by observing `vm.active` / `vm.errorText` |
| `ios-app/project.yml` | Modify | `SWIFT_ACTIVE_COMPILATION_CONDITIONS: STAGE0` for the research configuration only |

**Explicitly not modified:** `FlintCore` (any file), `SessionViewModel`, `FlintApp.swift` body beyond presenting the consent sheet, `FlintSessionController`, the arbiter, the policy.

Hook point for consent/purge: `RootView` `.task` already exists (`FlintApp.swift:50`) — present the sheet and purge there, behind `#if STAGE0`.

### Android (4 files: 2 new, 2 modified, 1 build setting)

| File | New/Mod | Responsibility |
|---|---|---|
| `feature-blocklist/.../study/Stage0Study.kt` | **New** | install ID, salt, arm, consent, config store, JSONL logger, retention |
| `feature-blocklist/.../study/Stage0ConsentDialog.kt` | **New** | consent dialog |
| `feature-blocklist/.../TimerScreen.kt` | Modify | treatment chips; log events by observing `uiState` |
| `app/src/main/kotlin/com/flint/peakfocus/MainActivity.kt` | Modify | present consent once; run purge |
| `app/build.gradle.kts` | Modify | `buildConfigField("boolean", "STAGE0", "true")` for the research variant only |

**Explicitly not modified:** `TimerViewModel`, `core-datastore`, `blocking-engine`, `blocking-overlay`, `blocking-accessibility`, `blocking-usagestats`.

### Files that must NOT appear in any diff

`FlintRuleArbiter.swift`, `FlintProtectionPolicy.swift`, `FlintSessionController.swift`, `FlintSchedulesController.swift`, `FlintLimitsController.swift`, `BlockDecisionEngine.kt`, `EditorCommitments.kt`, `DataStoreEditorCommitments.kt`, `ActiveRulesHolder.kt`, `ActiveRulesBridge.kt`, `ProtectionContract.kt`, `RuleClockProjection.kt`, any migration, any manifest permission.

A CI check can enforce this by diffing the changed-file list against an allowlist.

---

## 5. Randomisation and stable assignment

| Step | Rule |
|---|---|
| Install ID | Random UUIDv4 generated on first launch of the research build, stored in private prefs (`stage0.installID`). **Not** IDFV, IDFA, Android ID, or any OS identifier |
| Salt | 32 random bytes, base64, stored locally (`stage0.salt`), never exported |
| Assignment | `digest = SHA256(installID + ":" + salt + ":arm")`; `arm = digest[0] < 128 ? A : B` |
| Persistence | `stage0.arm` written once and reused; never re-rolled on later launches |
| Reinstall | New install ID → new assignment. Documented as a limitation |
| Backup restore | Restores the old install ID and arm — acceptable and documented |
| Exposure | Arm only applies after consent. Before consent: no logging, control UI |
| Balance | Verify on synthetic IDs (10,000) that the A/B split is 50 ± 2% |

No server, no remote config, no blocking on network availability.

---

## 6. Consent, storage, export, retention

**Consent screen must state, in plain language:**
- what is logged (counts, durations, tier, boolean prefills; **no app names, no content**),
- why (does prefill increase repeat use),
- that it is local-only and never uploaded automatically,
- retention (90 days),
- export is manual and participant-initiated,
- withdrawal deletes everything immediately,
- declining leaves the app fully usable in the control flow.

**Storage**
- iOS: Application Support `stage0/events.jsonl` (app-private, excluded from iCloud backup via `isExcludedFromBackup`).
- Android: `filesDir/stage0/events.jsonl` (app-private).
- Append-only, one JSON object per line, UTF-8, newline-terminated.
- Rotate at 5,000 lines or 1 MB, keep at most 3 files.

**Export**
- Share sheet / `ACTION_SEND` with `FileProvider`.
- Filename `flint-stage0-<8 hex of SHA256(installID)>.jsonl`.
- Export trims events older than 90 days first.

**Retention**
- Purge on launch and before export: delete lines with `ts` older than 90 days.
- "Delete study data" removes the directory and marks consent withdrawn.

**Failure isolation**
- Logging is best-effort: any I/O error is swallowed and a single in-memory counter (`dropped`) is incremented; the app must never crash or block on the logger.
- Logging happens off the main thread where the platform allows.

---

## 7. Metric → event mapping

Summarised here; exact schema, types and formulas are in `15-stage-0-event-dictionary.md`.

| Metric | Events used | Calculation |
|---|---|---|
| `repeat14` (primary) | `start_result(ok)` | ≥3 starts sharing one `fingerprint` within 14 days of first start |
| `repeat7` | `start_result(ok)` | same, 7-day window |
| `adopt_prefill` | `sheet_opened.prefill`, `start_submitted` | prefilled starts ÷ all starts (B only) |
| `time_to_first_start` | `study_consent`, first `start_result(ok)` | median seconds |
| `sheet_to_start_ms` | `sheet_opened`, `start_submitted` | median delta, paired by `sessionSeq` |
| `edit_rate` | `config_changed` | prefilled starts with ≥1 change ÷ prefilled starts |
| `abandon_rate` | `sheet_opened`, `start_submitted` | opens with no submit within 10 min ÷ opens |
| `distinct_configs` | `start_result(ok)` | distinct fingerprints per participant |
| `completion_rate` | `session_end.route` | `completed` ÷ starts |
| `break_rate` | `break_used` | breaks ÷ started sessions |
| `hardcore_share` | `start_submitted.tier` | Hardcore starts ÷ starts (guardrail) |

---

## 8. Implementation checklist

| # | Task | Verification |
|---|---|---|
| 1 | Land `STAGE0` build flag for the research configuration | default/release builds unaffected; `make verify-*` unchanged |
| 2 | `Stage0Study`: install ID, salt, arm, persistence | unit: stable across relaunch; 50/50 on synthetic IDs |
| 3 | Consent surface + decline path | UI: decline leaves control UI and zero writes |
| 4 | JSONL logger + rotation + purge + delete | unit: schema round-trip, retention boundary, corrupt line tolerated |
| 5 | Fingerprint (salted hash) | unit: stable, no raw group ID in output |
| 6 | iOS treatment chips | UI: 3 chips max; tap prefills and opens sheet; no auto-start |
| 7 | iOS event hooks in sheet | UI: config_changed, submitted, result; Hardcore disclosure unchanged |
| 8 | Android treatment chips | Compose: prefills apps/duration/tier; partial fallback logged |
| 9 | Android event hooks in `TimerScreen` | Compose: no auto-start; readiness gate unchanged |
| 10 | Consent presentation + purge on launch | UI: once only; no repeated prompts |
| 11 | Export via share sheet | manual: file opens, filename has no install ID |
| 12 | Static non-interference check | CI: diff contains no protected files |
| 13 | Privacy check | no new permissions; `verify_local_first_apk` still passes |
| 14 | Documentation: researcher runbook | export instructions, deletion, consent script |

---

## 9. Effort

| Work | Engineer-days |
|---|---|
| iOS study core + consent + chips + hooks | 5–6 |
| Android study core + consent + chips + hooks | 4–5 |
| Tests (unit + UI) | 2–3 |
| Research runbook + recruitment materials | 1–2 |
| **Total** | **12–16 engineer-days** (~2.5 weeks single developer; ~1.5 weeks with two) |

No enforcement work, no migrations, no device work beyond smoke testing.

---

## 10. Unresolved decisions

| # | Question | Recommendation |
|---|---|---|
| U1 | Compile-time `STAGE0` flag vs runtime-only gate | **Compile flag + runtime consent** — guarantees release builds contain no study code |
| U2 | Treatment configs pre-seeded at onboarding, or created by the user ("save this setup")? | **Pre-seeded from the user's last start** to keep the build tiny |
| U3 | Max configs on the chip row | **3** (matches Today row width) |
| U4 | Does the control arm see the consent screen? | **Yes** — same consent, same logging, for symmetry |
| U5 | Android group→installed-app resolution | Resolve when possible; otherwise duration+tier only with `prefill_partial` |
| U6 | Participant payment and recruitment channel | Founders/research owner |
| U7 | Whether to ship Stage 0 on both platforms simultaneously | **Yes**; analyse per platform |

---

## 11. How we prove the experiment does not affect protection

**Invariants (must hold in review):**
1. No writes to any rule store, ledger, arming health, or session record.
2. No calls to the arbiter, policy, session controller, or editor store from study code.
3. No new `DeviceActivity` registration, `ManagedSettingsStore`, Accessibility event, or overlay.
4. No change to tier defaults, disclosure, confirmation, breaks, or pass behaviour.
5. No new permission or network capability.

**Evidence:**
- Static: changed-file allowlist; `rg` over `Stage0*` for forbidden imports must return none.
- Unit: with logging disabled and enabled, the same start inputs produce the same `startBlockNow` arguments (test seam: a spy on `SessionViewModel.start` / `TimerViewModel.start`).
- Behavioural: UI test asserting the Hardcore confirmation dialog text and flow are byte-identical between arms.
- Build: `make verify-ios` / `make verify-android` unchanged; `verify_local_first_apk` still passes.
- Manual: start/stop/complete a session in both arms; compare shield and session screens.

---

## 12. Dependencies

Detailed in `16` (device matrix) and `17` (distribution/rollback). Summary:
- no Family Controls distribution entitlement needed for Stage 0 (development builds work), but the physical iPhone still needs Screen Time authorization;
- one physical iPhone and two Android devices for smoke testing;
- TestFlight / Play internal track for distribution;
- no NFC hardware.
