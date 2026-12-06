# Flint — Product Roadmap & Implementation Audit

**Date:** 2026-11-19
**Scope:** read-only audit against the founder blueprints, the Smart Routines research package, and repository evidence.
**Audited tree:** `feat/streaks-experience` @ `491afca3` (50 working entries: 49 pre-existing + the research directory).
**Nothing implemented. Nothing committed. No worktree, PR, or review clone touched.**

---

## A. Executive summary

**Current product maturity.**
Flint has a broad, unusually well-specified enforcement core: ADR-012 is implemented as a real policy/arbiter/ledger system on both platforms, with 66 capability rows indexed in `docs/acceptance/v1-capability-ledger.md`. That ledger's own distribution is the honest headline: **ABSENT 12, UNIT-TESTED 31, CI-EMULATOR-VERIFIED 9, SIM-VERIFIED 3, DEVICE-PENDING 5, DEVICE-VERIFIED 0, DEFERRED-BY-DESIGN 6.** The product is feature-broad and evidence-shallow: no capability has physical-device enforcement proof.

**Most important unfinished work.**
1. **Hardware acceptance** — safety floor (R-26), Open credits (R-12), killed-host callbacks, Safari/private-mode, widget/live-activity delivery.
2. **Residual correctness** — R2p2-N03 (iOS fresh-rule bootstrap poisons first Open credit), R2p2-N01 (Android stale-measurement credit charge), R-16 (Android imported Harder skips friction), R-30 (overlay mount failure not reflected in health), plus the partial P0s R-07/R-20.
3. **Release packaging** — iOS legal screens are absent (F09), signing/Family Controls approvals and Android owner signing are human gates.
4. **Routines** — only editor presets exist; the approved Stage 0 experiment has not run.
5. **Every post-v1 feature** in the blueprint (goals, challenges, intentional opening, handoff, companion, social, NFC) is not implemented.

**Biggest engineering risks.**
Unverified enforcement on real devices; iOS `DeviceActivity`/`ManagedSettingsStore` capacity for any routine expansion; Android OEM/Doze/force-stop behaviour and the unresolved Path B cold-start ANR; the in-flight streak work overlapping the same files Stage 0 must touch (`TimerScreen.kt`, `TimerViewModel.kt`).

**Recommended next task.**
Fix **R2p2-N01** (Android can charge an Open credit after a zero-minute Time Limit is added using stale measurement). It is a no-charge-guarantee violation, small in surface, testable without hardware, and independent of the blocked macOS work.

**Overall verdict:** **release-blocked on evidence, not on features.** The correct next phase is reliability closure and device proof, not new product pillars.

---

## B. Roadmap status matrix

Status vocabulary: **COMPLETE**, **PARTIALLY COMPLETE**, **NOT IMPLEMENTED**, **BLOCKED**, **NEEDS VALIDATION**.
Sources: `MB` = MVP Product Blueprint v1.0 (18 Nov 2026); `RB2` = Research-Backed Strategy v2.0 (19 Nov 2026); `LEDGER` = `docs/acceptance/v1-capability-ledger.md`; `SR` = `docs/research/smart-routines/`.

| # | Feature / milestone | Source | Status | Evidence | Remaining work | Priority |
|---|---|---|---|---|---|---|
| 1 | M0 Stabilize release (blocking/schedules/NFC fixes) | MB | **PARTIALLY COMPLETE** | Ledger 1.1/1.4/2.x; NFC has **no source** | Device campaign; NFC Phase 1 not started | P0 |
| 2 | M1 Product/architecture audit | MB | **COMPLETE** | This audit + `PROJECT_CONTEXT.md` + `SR/01–06` | Keep current | — |
| 3 | M2 Routines MVP | MB | **NOT IMPLEMENTED** | Only presets: `FlintRoutinePreset.swift`, `RoutinePresets.kt`; Stage 0 not run | Stage 0 experiment (approved, blocked) | P1 |
| 4 | M3 Goals & challenges | MB | **NOT IMPLEMENTED** | No `dailyGoal`/`challenge` model; greps return none | Design + validation | P3 |
| 5 | M4 Intelligent blocking (context rules) | MB | **NOT IMPLEMENTED** | Deterministic schedules/limits exist; no context engine | Not before routines | P3 |
| 6 | M5 Intelligence v1 (weekly aggregates) | MB | **PARTIALLY COMPLETE** | Focus-session history/Insights (`FlintHistorySummary`, `FocusHistoryAggregator`); no routine effectiveness, no general usage | Define metrics from real sources only | P2 |
| 7 | M6 Quick access polish | MB | **PARTIALLY COMPLETE** | iOS widgets + Live Activity (read-only); Android Glance; PR #268 tile open; iOS Shortcuts | Entry actions, deep links, hardware proof | P2 |
| 8 | M7 Public beta & growth | MB | **BLOCKED** | Signing, Family Controls approvals, Android upload key, public policy URLs all human-owned | Human gates | P0 |
| 9 | Control pillar (blocking, tiers, pass, limits) | RB2 | **NEEDS VALIDATION** | Ledger 1.x/2.x, all UNIT-TESTED or better | Device proof; residual fixes | P0 |
| 10 | Automation pillar (routines) | RB2 | **NOT IMPLEMENTED** | `SR/04` alternatives; presets only | Stage 0 → Stage 1 (locked) | P1 |
| 11 | Intentional opening / friction | RB2 | **NOT IMPLEMENTED** | No nudge/one-sec mechanism; only an unrelated `validityNudge` constant | Spike after Stage 0 (D6) | P2 |
| 12 | Screen-free activity handoff | RB2 | **NOT IMPLEMENTED** | No catalogue or handoff code | Defer | P3 |
| 13 | Focus Companion | RB2 | **NOT IMPLEMENTED** | No intention/reflection flow | Defer | P3 |
| 14 | Personal goals & streaks | RB2 | **PARTIALLY COMPLETE** | History-derived streak exists (ledger “Gamification/streaks” UNIT-TESTED); streak UI is unmerged WIP + PR #275 | Merge/validate; define goal model | P2 |
| 15 | Weekly insights | RB2 | **PARTIALLY COMPLETE** | `StatsView`, `FocusHistorySection`, DeviceActivity report (iOS) | Routine/insight attribution; sparse-data rules | P2 |
| 16 | Social / shared focus | RB2 | **NOT IMPLEMENTED** | No friends/leaderboard/share code | Defer | P3 |
| 17 | NFC triggers | MB/RB2 | **NOT IMPLEMENTED / BLOCKED** | Zero NFC code; research says entitlement unapproved and no hardware | Do not start | P3 |
| 18 | Android automation/shortcuts | MB | **NOT IMPLEMENTED** | Ledger 3.2 Android ABSENT | After routines | P3 |
| 19 | Smart Routines (owner/compiler) | SR | **NOT IMPLEMENTED** | Stage 1 locked (`SR/13`); no routine entity | Stage 0 first | P1 |
| 20 | iOS offline legal screens (F09) | MB/LEDGER | **NOT IMPLEMENTED** | Ledger F09 iOS ABSENT; Android implemented | Required for store | P1 |
| 21 | Accessibility (AX5, VoiceOver/TalkBack) | MB | **PARTIALLY COMPLETE** | Fixtures at AX5 (`UITests`, Android large-text tests); UX audit gaps | Hardware a11y pass | P1 |
| 22 | Privacy / local-first boundary | MB | **PARTIALLY COMPLETE** | `verify_local_first_apk.py`, privacy manifests, no analytics | Signed-archive re-inventory | P0 |
| 23 | Onboarding | MB | **PARTIALLY COMPLETE** | iOS `OnboardingView`, Android consent flow | Device/a11y validation | P2 |
| 24 | Cross-device / desktop | MB | **NOT IMPLEMENTED (deferred by design)** | Ledger 3.4 DEFERRED | Out of v1 | — |

**Do not read “UNIT-TESTED” as product-complete.** It means the cited logic passes tests; it does not establish shields, callbacks, or OEM behaviour.

---

## C. Reliability report

### C.1 Existing protections (verified in source)

| Protection | Implementation |
|---|---|
| Single policy authority | iOS `FlintProtectionPolicy`, `FlintRuleArbiter`; Android `CommitmentPolicy`, `EditorCommitmentStore` |
| Safety floor | Android `SafetyFloorGate`/`NeverBlockSurfaces`; iOS OS-level + `FlintSelectionValidation` |
| Tier semantics | Easy confirm / Harder 60-300-900 waits / Hardcore deny + pass |
| Scoped breaks | 300 s grants, frozen cause scope (`FlintOrdinaryBreaks`, `OrdinaryProtectionPolicy`) |
| Emergency Pass | Rolling 7-day, global 60-min recovery, suspension/resume |
| Clock/reboot | iOS monotonic checkpoints, carrier repair; Android `ClockChangeGuard`, anchored editor, boot rearm |
| Fail-closed storage | `StorageState.Unavailable` retains last good; arming health records refusals |
| Local-first | No network permission in release; APK verifier |

### C.2 Known failure modes (from the ledger's open register)

| ID | Platform | Severity | State |
|---|---|---|---|
| R-07 | iOS | P0 residual | Partial — no-anchor upgrade wall-time weakening |
| R-20 | iOS | P0 residual | Partial — pre-migration session authority |
| R2p2-N03 | iOS | P1 | Open — fresh-rule bootstrap poisons first Open credit |
| R-04 | iOS | P1 residual | Partial — legacy predecessor can block pass scope |
| R-16 | Android | P1 | Open — imported Harder skips friction via legacyRights |
| R2p2-N01 | Android | P1 | Open — stale Time-Limit measurement can charge a credit |
| R-30 | Android | P1 residual | Partial — overlay mount failure not in Armed health |
| Path B ANR | Android | P1 scope | Partial — cold-start root cause unproven |
| iOS capacity | iOS | Risk | ~20 activities observed, 3 headroom, undocumented |

### C.3 Missing tests

- Physical iOS: killed-host callbacks, Screen Time revocation, Safari/private-mode, shield copy, Live Activity delivery.
- Physical Android: stock + OEM (Samsung/Xiaomi), Doze, force-stop, reboot, positive-budget Time Limit accuracy, Path B latency.
- Safety: phone/dialer/in-call/SOS under allow-list (R-26).
- Open credits: killed-host 300 s expiry, midnight, re-registration, lock contention (R-12).
- Routine-specific: none exist (feature absent).

### C.4 Cross-platform differences (must be documented, not smoothed)

| Area | iOS | Android |
|---|---|---|
| Website enforcement | Safari + ManagedSettings | Supported browsers via a11y; Path B app-only |
| Private browsing | OS side effect | Absent |
| App PIN | Present | Absent |
| Focus Filter / Shortcuts | Present | Absent |
| Run-now allow-list | Absent | Engine supports, UI absent |
| Uninstall guard | Optional Hardcore-derived | Never (policy) |
| Boundary activation | OS-scheduled | Reactive evaluation, no boundary event |

### C.5 Critical release blockers

1. **R-26 safety floor** on signed iOS hardware.
2. **R-12 Open credits** on signed iOS hardware, or disable `shieldCreditAcceptanceEnabled` one-line revert.
3. iOS signing + five Family Controls approvals; Android owner signing + Play declarations.
4. Public HTTPS privacy/support URLs.
5. `DEVICE-VERIFIED = 0` across the entire ledger.

---

## D. Smart Routines readiness

### D.1 Existing implementation vs research architecture

| Research requirement | Current state |
|---|---|
| Persisted routine owner | **Absent** — only `FlintRoutinePreset` / `ROUTINE_PRESETS` templates |
| Compiler into existing causes | **Absent**; precedent exists (Sleep compiles to fixed-ID rules) |
| Per-projection targets (window allow-list vs manual block-list) | Not modelled; research requires separate target records |
| Capacity accounting | Partial — `FlintArmingHealth` advisory only; `startBlockNow` passes literal capacity `true` |
| Derived state | Absent; status projections have no routine kind |
| Android commitment path | Existing and mandatory (`EditorCommitmentStore`); direct `BlockRulesStore` writes prohibited |
| Managed isolation | Verified dormant; no routine path may touch it |

### D.2 Stage 0 readiness

| Item | State |
|---|---|
| Protocol | `SR/12` (approved) |
| Amendment 01 (guardrails from history) | Written (`SR/18`); **awaiting founder acknowledgement** |
| Implementation plan, event dictionary, tests, rollout | `SR/14–17` |
| macOS runbook | `SR/19` |
| Host access | **Blocked** — no macOS/T3 route from the current Windows session |
| Pre-existing baseline failure | `AppDetailCopyTest` U+202F/space on JDK 17; recorded, not fixed |
| File overlap risk | `TimerScreen.kt`/`TimerViewModel.kt` already carry uncommitted streak work |

### D.3 Missing prerequisites

1. Founder acknowledgement of Amendment 01 (A1–A5).
2. A macOS/T3 session with `device_list` and Xcode.
3. A clean Stage 0 worktree at `491afca3` (Path A).
4. Physical iPhone + Android device for the D1–D7 matrix.

### D.4 Platform-specific risks

- **iOS:** capacity (~20 activities, plus 50 named stores) and the impossibility of a scheduled session start; allow-list is window-only.
- **Android:** no exact boundary trigger; per-package limits preclude routine-owned limits; OEM/FGS reliability.

### D.5 Go / no-go

- **Stage 0: GO WITH CONDITIONS** — proceed once Amendment 01 is acknowledged and a macOS host is available.
- **Stage 1 (persistent owner): NO-GO** — locked until Stage 0 meets `SR/12` §9 (≥+15 pp repeat use **and** an owner signal).

---

## E. Prioritized backlog

Format: priority · scope · user outcome · dependencies · files · acceptance · tests · complexity.

### E1. Fix R2p2-N01 — stale-measurement credit charge (P0)

- **Scope:** Android credit acceptance must not charge when the Time-Limit observation is stale or predates a newly added zero-minute limit.
- **Outcome:** a user is never charged a credit for access that the next evaluation immediately blocks.
- **Deps:** `#225` trusted period/floor API (landed).
- **Files:** `blocking-overlay/.../BlockScreenCoordinator.kt` (contract break/credit path), `.../TimedOpenCreditPolicy.kt`, `.../TrustedTimeLimitReader.kt`, `core-datastore/.../ProtectionTransactionStore.kt`.
- **Acceptance:** no charge on stale/zero-minute edit; explicit refusal reason; next evaluation still blocks; fresh path unchanged.
- **Tests:** `TimedOpenCreditPolicyTest`, `ProductionCreditDeadlineTest`, `TrustedTimeLimitCoordinatorTest`, `OpenCreditStoreTest`, plus a new race test.
- **Complexity:** Medium.

### E2. Hardware acceptance campaign D01–D09 (P0, blocked on hardware)

- **Scope:** run `docs/acceptance/device-acceptance-plan.md` on signed iOS + stock/OEM Android.
- **Outcome:** first real `DEVICE-VERIFIED` rows; safety and Open-credit gates closed.
- **Deps:** physical devices, signed entitlement, host.
- **Complexity:** Large (coordination, not code).

### E3. Fix R2p2-N03 — iOS fresh-rule bootstrap poisoning (P1)

- **Scope:** first Open-credit migration must not be poisoned by a fresh rule bootstrap.
- **Files:** `FlintOpenCreditMigration*`, initialization/ledger code, `FlintRuleInitialization`.
- **Acceptance:** fresh install + immediate credit use migrates correctly; no quota loss; explicit unavailable state otherwise.
- **Tests:** `FlintOpenCreditMigrationTests`, new bootstrap-order fixtures.
- **Complexity:** Medium.

### E4. Fix R-16 — imported Harder friction (P1)

- **Scope:** imported Harder contributors must not skip ordinary-break friction through `legacyRights`.
- **Files:** `CommitmentPolicy.kt`, `EditorCommitments.kt`, coordinator exemption path.
- **Acceptance:** imported Harder requires the same wait as native; migration preserves only genuine legacy rights.
- **Tests:** `ProtectionPoliciesTest`, `EditorCommitmentStoreTest`, migration fixtures.
- **Complexity:** Medium.

### E5. Improve R-30 health honesty (P1)

- **Scope:** overlay mount failure must surface in Armed/health, not only in logs.
- **Files:** `BlockScreenCoordinator`, `TargetRuntimeHealth`, `ProtectionStatusProjection`.
- **Acceptance:** mount failure → `degraded` with reason; recovery clears it.
- **Tests:** `TargetRuntimeHealthTest`, coordinator mount-failure tests.
- **Complexity:** Small–Medium.

### E6. iOS offline legal screens F09 (P1, release)

- **Scope:** bundled privacy policy + licenses in You.
- **Files:** `SettingsView.swift`, `project.yml` resources, new legal views.
- **Acceptance:** offline, matches policy, reachable without network.
- **Tests:** UI fixture.
- **Complexity:** Small.

### E7. Store packaging (P1, human)

- **Scope:** signing, Family Controls approvals, Play declarations, public URLs.
- **Deps:** owner accounts.
- **Complexity:** Large (non-engineering).

### E8. Stage 0 prefill experiment (P1, blocked)

- **Scope:** consent + assignment + JSONL + chips + export.
- **Deps:** Amendment 01 ack, macOS host, clean worktree.
- **Complexity:** Medium.

### E9. Goals/streaks completion (P2)

- **Scope:** merge streak UI (PR #275), define a goal model only after Stage 0 evidence.
- **Deps:** PR #275 review; no shame-based mechanics.
- **Complexity:** Medium.

### E10. Intentional opening spike (P2)

- **Scope:** platform-feasibility spike only (iOS Shield/Shortcuts constraints; Android overlay).
- **Deps:** Stage 0 result; D6.
- **Complexity:** Large/uncertain.

### E11–E13. Handoff, Companion, Social (P3) — defer.

---

## F. Execution roadmap

**Immediate (next task):** E1 — R2p2-N01.

**Next 7 days (dependency order):**
1. E1 (no dependencies; unblocks Open-credit correctness).
2. E5 (small, same coordinator area; do after E1 to avoid churn).
3. E3 (iOS, parallel; independent files).
4. Record baseline; prepare device campaign scripts; acknowledge Amendment 01; secure macOS access.

**Next 30 days:**
1. E2 device campaign (requires hardware + signing) — the only path to closing P0 gates.
2. E4 (Android friction parity).
3. E6 iOS legal screens.
4. E8 Stage 0 execution once the host and amendment are ready.
5. E7 store packaging in parallel (human-owned).

**Later / defer:** goals/challenges, intentional opening, handoff, Companion, social, NFC, cross-device, ML.

**Dependencies that must not be reordered:**
- E2 requires signed iOS hardware; no code path can substitute.
- E8 cannot start without macOS/T3 access; it must not be moved to a Windows host.
- Stage 1 cannot start before Stage 0 results.
- PR #275 (streaks) must not be merged into Stage 0 work; separate worktrees.

---

## G. Deferred work (and why)

| Work | Why defer |
|---|---|
| NFC triggers | Zero code; iOS entitlement unapproved; no physical NFC hardware; WVU/Brick already occupy the category |
| Social / shared focus | No evidence of demand; requires identity/sync that violates the no-account posture |
| Focus Companion | Depends on routines existing and on evidence that users want reflection |
| Screen-free handoff | Content/product work with no validated demand; risks becoming a feed |
| Goals & challenges | Blueprint marks P2; streak work is still in flight; no validated goal model |
| Intelligent/context blocking | New sensors/permissions; contradicts "deterministic, explainable rules" without evidence |
| Cross-device sync | Needs a sync design that conflicts with local-first; explicitly out of v1 |
| Sleep audio | Content production, not a blocking control |
| Android PIN / automation parity | Platform divergence accepted; no demand evidence |
| Full Pomodoro chain | Ledger F01 ABSENT; not required for the routine primitive |

---

## H. First implementation task

### H.1 Problem statement

Android can accept and charge an Open credit using a Time-Limit measurement that predates a newly added zero-minute Time Limit. The same evaluation then blocks, so the user pays a credit without receiving access. Ledger R2p2-N01: “Credit acceptance can charge after a zero-minute Time Limit is added using stale measurement; the next evaluation still blocks, so this is a no-charge violation.”

### H.2 Scope

- Re-validate Time-Limit state at credit **commit** time, not just at read time.
- Refuse the credit (no charge) when the observation is stale or a blocking zero-minute limit exists that was not part of the measurement.
- Surface an explicit, non-charging refusal reason.
- No changes to pass semantics, break durations, or tier rules.

**Exclusions:** iOS, UI redesign, limit lifecycle redesign (#186/#222 stay parked), new permissions, history schema.

### H.3 Relevant architecture

`BlockScreenCoordinator.requestContractBreak` / credit path → `TimedOpenCreditPolicy` → `TrustedTimeLimitReader` (`TimeLimitUsageStore`, saved zone) → `ProtectionTransactionStore` atomic commit; refusal copy in `block_screen` state.

### H.4 Acceptance criteria

1. Stale observation + newly added zero-minute limit ⇒ **no credit charged**, explicit reason.
2. Fresh observation ⇒ credit behaves exactly as today.
3. Concurrent limit edit between read and commit cannot mint a charge.
4. Next evaluation still blocks; no bypass.
5. No double charge, no quota mint, no pass interaction change.

### H.5 Regression risks

- Over-refusing credits (frustration) if freshness is too strict.
- Threading/atomicity in the coordinator.
- Interaction with `ProtectionTransactionStore` generation/revision checks.
- Existing tests asserting the current acceptance path.

### H.6 Test plan

- Unit: stale/fresh matrix; zero-minute addition; unreadable store; clock uncertainty.
- Integration: editor commit between read and accept; transaction rollback.
- Regression: `TimedOpenCreditPolicyTest`, `ProductionCreditDeadlineTest`, `TrustedTimeLimitCoordinatorTest`, `OpenCreditStoreTest`, `ProductionCreditDeadlineTest`.
- Manual (device): add a zero-minute limit mid-flow; verify no charge.
- No new `DEVICE-VERIFIED` claim from unit/emulator results.

### H.7 Definition of done

Code merged behind normal review; targeted and full Android unit suites green (excluding the known `AppDetailCopyTest` baseline); a written test proves the no-charge race; no change to iOS or to the protection contract; ledger row R2p2-N01 updated to reflect source closure **without** claiming device verification.

---

## Appendix — unavailable evidence

1. **macOS/T3 host** — not reachable from this session; no iOS build, test, or device run was possible.
2. **Physical devices** — none attached; `DEVICE-VERIFIED` remains 0.
3. **Signed entitlements** — Family Controls distribution approvals and signing are owner-held.
4. **CI run logs** — cited in the ledger but not re-fetched here; treated as recorded evidence, not re-verified.
5. **Ledger freshness** — the ledger checkpoint is 2026-10-30 (`6f1170b`), earlier than HEAD `491afca3`; later merges and the uncommitted streak work are not reflected in its counts.
6. **Blueprint word document** — read in full at `C:\Users\diino\Downloads\Flint_Research_Backed_Product_Strategy_and_Implementation_Blueprint_v2.docx` (v1.0 + v2.0); no separate “Flint MVP Product Blueprint” file exists.
