# 09 — Testing and risk matrix

**Status:** plan. Nothing was executed on hardware for this research.
**Rule:** CI, simulator, and emulator results are **not** enforcement evidence. The repository's own standard (`DEVICE-VERIFIED = 0`) is adopted here.

---

## 1. Test levels and what each can prove

| Level | Can prove | Cannot prove |
|---|---|---|
| Unit (JVM / XCTest) | pure logic: compilation, schedules, tiers, derived state | OS behaviour |
| Integration (store + controller, fakes) | transaction, revisions, idempotency | real extension execution |
| Emulator / simulator | navigation, rendering, fixtures, process restart | Screen Time / A11y enforcement, OEM behaviour |
| Hosted Android E2E | consent, authored rule persists, shield appears | OEM battery/force-stop behaviour |
| Physical iOS | Family Controls enforcement, capacity, callbacks | Android |
| Physical Android | A11y/UsageStats, overlay, boot, OEM | iOS |

---

## 2. Coverage matrix

Status keys: **Exists** (already covered today) · **Extend** (existing file gains cases) · **New** · **Manual** (device only).

| Area | iOS | Android | Level |
|---|---|---|---|
| Routine model encode/decode, unknown fields, schemaVersion | New | New | Unit |
| ID grammar / prefix collision | New | New | Unit |
| Compiler determinism (same input → same rules) | New | New | Unit |
| Compiler rejects invalid window/selection | New | New | Unit |
| Allow-list propagation to compiled rule | New | New | Unit |
| Idempotent re-apply (no writes, no re-registration) | New | New | Unit + Integration |
| Edit replaces only owned rules | New | New | Integration |
| Delete removes only owned rules | New | New | Integration |
| Deferred delete on active Hardcore | New | New | Integration |
| Ownership hidden from user rule list | Extend (`RulesView`) | Extend (`BlocklistScreen` filter) | UI/Unit |
| Derived state: idle/scheduled/active/degraded/suspended | New | New | Unit |
| Projection-mode inversion (window allow-list vs manual block-list) | New | New | Unit |
| Named `ManagedSettingsStore` budget (iOS ≤50) | New | N/A | Unit |
| Config-after-rules write failure → reconcile from rules | New | N/A | Integration |
| Non-editor `BlockRulesStore.upsert` cannot reach enforcement (negative test) | N/A | New | Unit |
| Cause churn bounded by stable ids + tombstones | New | New | Unit |
| Tier raise requires disclosure (no auto-escalation) | New | New | Unit |
| Capacity preflight (20 / 3 headroom, transient carriers) | New | N/A | Unit |
| Capacity refusal leaves other rules intact | New | N/A | Integration |
| Protected app blocks during window | Exists (schedules) | Exists (engine) | Unit + E2E |
| Off-task app **not** blocked | Exists | Exists | Unit |
| Overnight window day-shift | Exists (`FlintScheduleValidation`, `ScheduleOccurrences`) | Exists | Unit |
| DST spring/fall endpoints | Exists (`FlintRuleOccurrenceClock`) | Exists (`ScheduleOccurrences`) | Unit |
| Time-zone change | Exists | Exists (`TimeChangeReceiver`) | Unit + Manual |
| Overlapping routine + routine | New | New | Unit |
| Overlapping routine + user schedule | New | New | Unit |
| Routine + Hardcore user cause | New | New | Unit |
| Allow-list vs block-list composition | New | New | Unit |
| Ordinary break during routine | Exists (breaks) | Exists (`afterExemptions`) | Unit |
| Emergency Pass suspends routine cause | New | New | Unit + Manual |
| Routine resumes after recovery | New | New | Unit + Manual |
| Manual session start from routine | New | New | Unit + E2E |
| Double-tap / replay idempotency | Exists pattern (`requestID`) | Exists pattern (`CONTRACT_TIMER`) | Unit |
| Process death mid-apply | New | New | Integration + Manual |
| Reboot with armed routine | Exists (mechanism) | Exists (mechanism) | Manual |
| Permission revocation | Exists (health) | Exists (`PermissionHealthChecker`) | Manual |
| Corrupt routine persistence | New | New | Unit |
| Upgrade (no routines → routines) | New | New | Unit |
| Downgrade (record ignored, rules persist) | New | New | Unit |
| UI: create/edit/delete/empty/degraded | New | New | Fixture/Compose |
| Accessibility (AX5 / TalkBack / VoiceOver) | Manual | Manual | Device |
| Localization | New strings | New strings | Review |
| Managed-policy isolation | New (static) | New (static) | CI |

---

## 3. New test files (proposed)

### iOS (`ios-app/Tests/`)

| File | Focus |
|---|---|
| `FlintRoutineModelTests.swift` | schema, unknown fields, migration gate |
| `FlintRoutineCompilerTests.swift` | determinism, validation, allow-list |
| `FlintRoutineCapacityTests.swift` | budget math incl. transient carriers; refusal never mutates others |
| `FlintRoutineArbiterTests.swift` | ownership, idempotency, deferral, orphan cleanup |
| `FlintRoutineStateTests.swift` | derived states |
| Extend `FlintProtectionReconcilerTests.swift` | routine layer ordering + health domain |
| Extend `FlintSessionControllerTests.swift` | `origin: .automation` + `ownerID` recorded |
| Extend `FlintHistoryTests.swift` | `originRoute == "automation"` |
| Extend `UITests/FlintFixtureUITests.swift` | routine chip → sheet (fixture only) |

### Android

| File | Focus |
|---|---|
| `core-model/src/test/.../routine/RoutineCompilerTest.kt` | pure compile |
| `core-model/src/test/.../routine/RoutineIdTest.kt` | grammar, collisions |
| `core-datastore/src/test/.../RoutineStoreTest.kt` | codec, corrupt record |
| `feature-blocklist/src/test/.../RoutineViewModelTest.kt` | apply, gating, double-tap |
| `feature-blocklist/src/test/.../RoutineOwnershipTest.kt` | hide/own/delete |
| `blocking-overlay/src/test/.../RoutineCauseAttributionTest.kt` | cause label/kind |
| `app/src/androidTest/.../FlintSmokeTest.kt` | E2E routine → shield |

### CI

| Check | Purpose |
|---|---|
| `scripts/check-routine-isolation.*` | fail if `ManagedRulePolicy`/`ManagedCacheStore` reachable from routine/enforcement source sets |
| `make verify-ios` / `make verify-android` | existing gates, unchanged thresholds |

---

## 4. Scenario detail (the cases most likely to break)

| # | Scenario | Expected | Level |
|---|---|---|---|
| T1 | Two routines, same app, different tiers | strongest blocks; both listed; no mutation | Unit |
| T2 | Routine window starts while a Hardcore session runs | both causes; session unchanged; routine enforces | Unit |
| T3 | User deletes routine during active Hardcore occurrence | deferred until occurrence end; protection continues | Integration |
| T4 | Re-apply identical routine | zero mutations; `incarnation` unchanged | Unit |
| T5 | 19 durable registrations, save 2-slot routine (iOS) | refused; existing 19 untouched | Unit |
| T6 | Overnight window across DST spring-forward | one occurrence; 26h cap enforced | Unit |
| T7 | Device zone changes while window active | instants do not move; display updates | Unit |
| T8 | Reboot while window active | iOS: monitor re-applies; Android: boot rearm | Manual |
| T9 | Screen Time / A11y revoked | state becomes degraded; no "protected" claim | Manual |
| T10 | Pass used during routine | routine suspended; resumes; one spend | Unit + Manual |
| T11 | Corrupt routine record | unavailable; owned rules still enforce | Unit |
| T12 | Downgrade to build without routines | record ignored; compiled rules enforce | Unit |
| T13 | Force-stop (Android) | A11y unbound; status degraded; no false protection | Manual |
| T14 | Allow-list routine keeps dialer/maps reachable (iOS) | R-26 safety row passes | Manual (safety) |

---

## 5. Risk register

| # | Risk | Severity | Likelihood | Mitigation | Owner |
|---|---|---|---|---|---|
| R1 | iOS registration exhaustion breaks existing user rules | **Critical** | Medium | preflight + headroom + refusal; never delete others; test T5 | iOS |
| R2 | Routine ownership mutates a non-owned rule | **Critical** | Low | prefix ownership + arbiter-only writes + test | iOS/Android |
| R3 | "Automatic" promise on Android is false | High | High | copy states reactive enforcement; no boundary claim | Product |
| R4 | Run-now allow-list divergence confuses users | High | Medium | hide unsupported path; explicit copy | Product |
| R5 | Deferred delete loses protection or leaves orphans | High | Medium | pendingDeletion intent + reconcile + test T3 | both |
| R6 | Derived state drifts from actual enforcement | High | Medium | derive from arming/session, never store | both |
| R7 | Routine overlap confuses | Medium | High | headline + "also active" list; limited templates | Design |
| R8 | Inherited residuals (R-07, R-20, R2p2-N03, R2p2-N01, R-16, R-30) surface via routines | High | Medium | do not bundle limits; keep session path unchanged; regression suite | both |
| R9 | Managed coupling creeps in | Medium | Low | static CI check + review rule | Android |
| R10 | Feature duplicates existing schedules, adds no value | **High (product)** | Medium | Stage 0 experiment before build | Founders |
| R11 | Streak work in flight collides | Medium | Medium | separate branch/worktree; do not touch streak files | both |
| R12 | Device verification never happens, feature ships unproven | High | Medium | device acceptance gate; no marketing claim | Founders |

---

## 6. Release gates for the routine feature

1. All new unit/integration tests pass on both platforms.
2. `make verify-ios` and `make verify-android` pass unchanged.
3. Static isolation check passes.
4. No regression in existing schedule/session/limit/sleep tests.
5. Device matrix executed: one iPhone, one Android (stock + one OEM if available):
   - window arms while app closed,
   - capacity refusal,
   - reboot,
   - DST/zone change,
   - permission revocation,
   - pass suspend/resume,
   - allow-list safety (R-26).
6. No unresolved high-severity finding from independent review.
7. Documentation matches observed behaviour.

**Until 5 is complete, the feature may ship only behind an off-by-default flag or not at all.**

---

## 7. Evidence status today

| Area | Status |
|---|---|
| Existing iOS unit suite | 84 files, ~1,331 test methods **[V]** |
| Existing Android unit suite | 241 `*Test*.kt` files **[V]** |
| Hosted Android E2E | 4 smoke cases + history + 2 Glance **[V]** |
| iOS UI fixtures | 10 tests, fixture-only, no enforcement **[V]** |
| Routine tests | **none — feature does not exist** |
| Device verification | **none for routines; repo-wide `DEVICE-VERIFIED = 0`** |

No statement in this document should be read as evidence that routines work.
