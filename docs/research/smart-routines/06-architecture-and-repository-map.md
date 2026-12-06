# 06 — Architecture and repository map

**Status:** proposal. No source changes.
**Repository:** `flint-app` @ `491afca3` (`feat/streaks-experience`), 49 modified/untracked entries preserved.
**Labels:** **[V]** verified in source · **[P]** proposal · **[U]** unknown.

---

## 1. Architecture decision

**Adopt the owner/compiler model — but sequence it behind a cheaper experiment.**

The owner model is correct *if* routines are built:

```
Trigger (UI / OS window / intent)
   → Routine orchestrator (thin, new)
   → existing mutation authority (arbiter / editor store)
   → existing cause model (schedule rule, session, limit)
   → existing enforcement (managed settings / a11y / usagestats / overlay)
```

It is *not* correct to treat this as the first move. The red-team finding is decisive: the P0 capability chain already exists as presets → schedule → session, and no evidence shows users need a new owner rather than a prefill. Therefore:

- **Stage 0 (recommended first):** ship "saved definition that prefills" using the existing preset mechanism, instrument repeat-use.
- **Stage 1 (only if Stage 0 shows repeat-use):** promote the saved definition to an owner that compiles into one schedule rule and can start a session.

Both stages share the same model and validation; Stage 1 adds the compiler, ownership and reconciliation.

```mermaid
flowchart TB
  subgraph UI["Authoring surfaces (existing screens)"]
    T[Today chips]
    S[Start focus sheet]
    R[Rules tab]
  end

  subgraph NEW["New: routine layer (thin)"]
    RM[Routine model]
    RC[Compiler / diff]
    RS[Derived state reader]
  end

  subgraph EXISTING["Existing authority (reused, unchanged)"]
    ARB[iOS FlintRuleArbiter]
    ECS[Android EditorCommitmentStore]
    SCH[iOS FlintSchedulesController.applyBatch]
    SES[iOS FlintSessionController.startBlockNow]
    TIM[Android TimerViewModel / commitTimer]
    BRG[Android ActiveRulesBridge]
  end

  subgraph ENFORCE["Native enforcement (unchanged)"]
    DA[DeviceActivity + ManagedSettings]
    A11Y[AccessibilityService]
    USG[UsageStats FGS + overlay]
  end

  T --> RM
  S --> RM
  R --> RM
  RM --> RC
  RC --> ARB
  RC --> ECS
  ARB --> SCH
  RM --> SES
  ECS --> BRG
  RM --> TIM
  SCH --> DA
  SES --> DA
  BRG --> A11Y
  BRG --> USG
  RS -. reads .-> ARB
  RS -. reads .-> BRG
```

**Hard rules (unchanged by this document):** no second engine, no second scheduler, no new `ActiveRulesHolder` source, no managed-authority use, no bypass of the protection contract.

---

## 2. iOS repository map (verified)

| Layer | Files / symbols | Relevance to routines |
|---|---|---|
| App shell | `ios-app/Flint/FlintApp.swift` (`RootView`, `FlintTab`, `FlintTabBar`) | Today/Rules/Insights/You; session covers above tabs |
| Design system | `DesignSystem/FlintUI.swift` (`ChipButtonStyle`, `FlintCard`, `FlintRow`, `FlintSegmented`, `EmberButtonStyle`, `FlintSheetGrabber`), `FlintBrand.swift` (tokens) | Reuse only; no new identity |
| Session authority | `FlintSessionController.swift` (`startBlockNow`, `requestStop`, `reconcile`, `prepareStartToken`) | Manual projection |
| Session model | `FlintActiveSession.swift` (`origin`, `ownerID`, logical time) | Ownership + `originRoute` |
| Rule model | `FlintScheduleRule.swift`, `FlintLimitRule.swift`, `FlintRuleProtection.swift` | Compiled targets |
| Mutation gate | `FlintRuleArbiter.swift` (`Mutation`, `mutate`, `applyQueued`) | **Only** write path |
| Schedule CRUD | `FlintSchedulesController.swift` (`applyBatch`, `reload`, `armPlan`) | Compile + arm |
| Limits CRUD | `FlintLimitsController.swift` | Excluded in v1 (see §6) |
| Sleep precedent | `FlintSleepRulesController.swift` (fixed IDs `sleep.night`/`sleep.morning`) | Template for ownership |
| Policy | `FlintProtectionPolicy.swift` (`decideStart`, `issue(forNew:)`, `FlintCauseState`) | Conflict + tier gates |
| Capacity | `FlintArmingHealth.swift` (20 / 3 / 17) | Preflight |
| Lifecycle | `FlintProtectionReconciler.swift`, `FlintProtectionLiveLayers.swift` (`shared` layers) | Add a routine layer |
| Status | `FlintProtectionStatusSnapshot.swift` (`Kind` has no routine), `FlintProtectionStatusBuilder` | Derived state |
| History | `FlintHistoryEvent.swift` (`originRoute` string), `FlintHistoryStore.swift` | Attribution |
| Extensions | `Extensions/DeviceActivityMonitorExtension/FlintMonitor.swift` | Boundary enforcement |
| Tests | `ios-app/Tests/*` (84 files, ~1,331 test methods) | Seams to extend |

---

## 3. Android repository map (verified)

| Layer | Files / symbols | Relevance |
|---|---|---|
| Shell | `app/.../MainActivity.kt` (`FlintTabGlyph`; `Detail { QuickBlock, Account }`) | Navigation |
| Wiring | `FlintApplication.kt`, `ActiveRulesBridge.kt`, `EnforcementServices.kt` | Publication + services |
| Model | `core-model/Models.kt` (`BlockRule`, `Schedule` ISO, `BlockTargets`, `Verdict`) | Compiled target |
| Mutation gate | `core-datastore/EditorCommitments.kt` (`EditorChange`, `EditorCommitmentStore.request/confirm/requestEnabled/reconcileRules`), `DataStoreEditorCommitments.kt` | **Only** write path |
| Stores | `BlockRulesStore.kt`, `LimitsStore.kt`, `GroupsStore.kt`, `FlintPreferences.kt` | Persistence |
| Engine | `blocking-engine/BlockDecisionEngine.kt` | Unchanged |
| Overlap | `blocking-overlay/BlockOverlapPolicy.kt` | Unchanged |
| Detection | `FlintAccessibilityService.kt`, `UsagePoller.kt` | Unchanged |
| Recovery | `BootReceiver.kt`, `DetectorRearm.kt`, `TimeChangeReceiver.kt`, `EditorReconciler.kt` | Routine recovery inherits |
| UI | `feature-blocklist/BlocklistScreen.kt` (`BlocklistDestination`, Templates rail at ~521–534), `TimerScreen.kt` (presets ~413), `EditorCommitmentDialog.kt` | Insertion points |
| Presets | `RoutinePresets.kt` (`ROUTINE_PRESETS`) | Stage 0 seed |
| Widget | `glance/*` | Display only |
| Tests | 241 `*Test*.kt`; `app/src/androidTest` E2E | Seams |

---

## 4. Resolved precondition 1 — iOS capacity

**Verified:** the pool is shared by schedules, limits, open limits, sessions, ordinary breaks, open credits and pass recovery **[V]** (`FlintRuleArbiter.swift:564`, `FlintRuleMonitor.swift:142`, `FlintSessionController.swift:1516`, `FlintOrdinaryBreaks.swift:207`, `FlintOpenCredit.swift:195`, `FlintEmergencyPassLive.swift:65`). `FlintArmingHealth` exposes `observedActivityThreshold = 20`, `capHeadroom = 3`, `isNearCap` at ≥17 **[V]**.

**What the source actually supports [V]:**
- `FlintArmingHealth` is a **post-hoc ledger** of the last reload, not a live count; `isNearCap` is explicitly advisory ("empirical warning threshold, not an Apple contract").
- `startBlockNow` passes a literal `capacityAvailable: true` to `decideStart`; nothing consults real capacity.
- Refusal is discovered only when `startMonitoring` throws; the registration reconciler records the failure and deliberately keeps the last-good registration and shield.

**Revised preflight [P]** — a predictive counter, not a gate that pretends to know Apple's limit:

```
predictedUsed = enabledScheduleRules + enabledLimits + enabledOpenLimits
              + (activeSession != nil ? 1 : 0)
warn when predictedUsed + needed >= 17
hard-refuse only after a real registration attempt fails
```

- Save/edit: show the warning, allow the save (the OS has not refused yet). Do not invent a hard cap.
- Arm: if `prepare` / `armPlan` reports a failure, record it in the `routines` health domain and offer "save as manual only".
- Run-now: unchanged session behaviour.

**Safe failure:** never delete or disable another rule; keep the last-good registration and shield; explain the shortfall with the "about 20; Apple doesn't publish the number" caveat.

**Store budget [V]:** every schedule rule also owns `ManagedSettingsStore` `flint.<id>`; iOS 16 caps named stores at 50. Routine windows must be counted against **both** budgets.

**Unknown [U]:** real cap per iOS version; whether the pool is per app or per extension bundle; whether a grant can evict a durable registration; whether refusal throws or silently no-ops.

---

## 5. Resolved precondition 2 — window vs timed session

| | Recurring window | Manual timed session |
|---|---|---|
| User intent | "Protect 09:00–12:00 on weekdays" | "Protect the next 50 minutes" |
| iOS | `FlintScheduleRule` → one `DeviceActivitySchedule`; monitor applies/clears shield at boundaries; works with the app closed **[V]** | `startBlockNow` → `flint.session.<token>`; ends at logical deadline or stop **[V]** |
| Android | `BlockRule.schedule`; enforced whenever the engine evaluates (foreground/poll); no boundary event **[V]** | `session-timer-v2-*` rule with `expiresAtEpochMs` **[V]** |
| Failure | unarmed registration → degraded | arming preflight / capacity → refused |
| UI language | "09:00–12:00" | "Start for 50 minutes" |

**No action scheduler is introduced.** A routine cannot "start a timer at 09:00" on either platform; that is a deliberate product boundary, not a gap to close.

---

## 6. Resolved precondition 3 — ownership and lifecycle

### 6.1 Identity

```
routineID   := UUID (hyphen-free, lowercase)
component   := window | focus
ruleID      := "routine." + routineID + "." + component
ownerID     := "routine." + routineID      (iOS session ownership)
```

- iOS user rule ids are 8-char UUID prefixes; Android user rule ids are UUIDs; reserved prefixes already exist (`session-`, `session-timer-v2-`, `sleep-`, `blocklist`) **[V]**. A `routine.` prefix cannot collide.
- IDs are immutable across edits; revisions change, identity does not.

### 6.2 Owned vs user-created

- Enforcement treats them identically (required; otherwise arbitration forks).
- Authoring hides them: iOS filters `id.hasPrefix("routine.")` in `RulesView`; Android extends the existing filter at `BlocklistScreen.kt:408`.
- No `isRoutine` field is added to rule models — attribution is by prefix only. This avoids schema and migration risk.

### 6.3 Edit / delete

| Operation | iOS | Android |
|---|---|---|
| Edit | `FlintRuleArbiter.mutate([Mutation(id:, proposed:, action: .edit, expectedRevision:)])` **[V]** | `EditorChange(upserts, label)` **[V]** |
| Add component | `creating: true` mutation | upsert new id |
| Remove component | delete mutation for that id | `deleteIds` |
| Delete routine | delete owned ids; drop record only when none remain | same |
| Deferred delete | `deferRequired(until:)` for active Hardcore **[V]** → `pendingDeletion` intent | `stopAtOccurrenceEnd` **[V]** |

`pendingDeletion` is an **intent**, never enforcement state.

### 6.4 Idempotency

Compile is deterministic; apply is a diff. Re-applying unchanged input produces **zero** mutations — no revision churn, no `DeviceActivity` re-registration, no detector wake. Test: apply twice, assert no write and unchanged `incarnation`/`activityRevision` **[V model support]**.

### 6.5 Why active state is not persisted

ADR-012 §1 requires that an unarmed rule is never presented as protecting; §8 requires fail-closed reconciliation. A stored boolean would be a second source of truth and would let the UI lie. State is derived:

| State | Derivation |
|---|---|
| idle | no owned rule occurrence; no owned session |
| scheduled | owned rule reports next occurrence |
| activeWindow | owned rule occurrence contains now |
| activeSession | `activeSession.ownerID == ownerID` (iOS) / owned expired rule active (Android) |
| degraded | owned rule enabled but unobserved/unarmed, or status unavailable |
| suspended | pass recovery active |
| failed | last apply returned a failure |

### 6.6 Reboot / process recovery

- iOS: registrations survive; monitor re-applies; host reconcile runs on launch/foreground/time/config **[V]**. Routine layer reconciles owned rules and health.
- Android: `BootReceiver` warms legacy projection and runs hooks; `EditorReconciler.rearm`; `ActiveRulesBridge` republishes DataStore rules **[V]**. Routine record is inert.

### 6.7 originRoute

- iOS session start: `origin: .automation`, `ownerID`; the controller records `origin.rawValue`, so history receives `originRoute = "automation"` **[V]**.
- **Do not add** `.routine` to `FlintSessionSource`/`FlintSessionEndRoute`: raw values are wire-stable and unknown raw values throw on decode **[V]**.
- Window occurrences keep their existing routes; routine attribution in Insights is derived from the ID prefix, not stored.

### 6.8 Emergency Pass suspension

No new logic. Routine-owned causes are ordinary causes:
- iOS: the ledger pass applies globally; the routine reads `FlintProtectionStatus.pass` **[V]**.
- Android: `GlobalRecoveryPolicy` iterates `snapshot.rules`, including routine-owned rules **[V]**.

Requirement: routine UI never computes eligibility; it reads status. Test: routine cause suspends and resumes with no extra pass spend.

---

## 7. Resolved precondition 4 — allow-list scope

| Case | iOS | Android |
|---|---|---|
| Scheduled allow-list | Supported (`FlintScheduleRule.allowListMode`) **[V]** | Supported (`BlockTargets.allowListMode`; engine branch) **[V]** |
| Run-now allow-list | **Not supported** — no parameter, no controller reference **[V]** | Engine supports; `TimerDraft`/`timerRule` omit it **[V]** |

- **iOS run-now allow-list is a contract change:** it touches `startBlockNow`, `FlintProtectionSnapshot.mode`, dominance (`impact(comparedTo:)` treats mode change as weakening), the replacement matrix, shield copy and removal-guard eligibility. Not a UI change.
- **Android run-now allow-list is contained:** add a draft flag, set it in `timerRule`, require a non-empty allow set, add copy + tests. No engine or store change.
- **v1 decision:** allow-list is **window-only on both platforms**. Do not claim parity.

---

## 8. Resolved precondition 5 — managed policy isolation

### 8.1 Exact routine publication path (Android)

```
RoutineViewModel.apply()
  → RoutineCompiler.compile(routine) = EditorChange(label, upserts, deleteIds)
  → EditorCommitmentStore.request(change, now, safety)
  → DataStoreEditorCommitments writes BLOCK_RULES + editor sidecar
  → ActiveRulesBridge.start()/reconcileAndPublish()
  → store.reconcileRules(now)
  → ActiveRulesHolder.publishState(SOURCE_DATASTORE, Ready(rules))
  → FlintAccessibilityService / PathBQueryRuntime
  → BlockDecisionEngine.decide(...)
  → BlockScreenCoordinator.evaluateBlockCause
  → BlockOverlapPolicy.strongest(...)
```

**Prohibited write path [V].** `BlockRulesStore.upsert` writes the same `PrefsKeys.BLOCK_RULES` key as the editor but skips `validation`, `CommitmentPolicy` and `apply`. A routine must **never** use it: it can replace or weaken an active Hardcore rule, and it can push causes past `MAX_EDITOR_CAUSES` (2,000), after which `materialize` throws and the editor wedges. Add a negative test asserting that no routine source references `BlockRulesStore`.

### 8.2 Proof of non-coupling (verified)

`ManagedRulePolicy` and `ManagedCacheStore` appear **only** in:

- `blocking-engine/.../ManagedRulePolicy.kt` (+ its test)
- `core-datastore/.../ManagedCacheStore.kt` (+ its test)
- `feature-connected/...` (debug authoring; release-excluded)

No reference exists in `ActiveRulesHolder`, `BlockDecisionEngine`, `BlockScreenCoordinator`, `FlintAccessibilityService`, `UsageStatsForegroundService`, `feature-blocklist`, or `core-model` **[V]**.

### 8.3 Preventing future coupling

1. Place routine types in `core-model` (no dependency on `core-datastore` or `feature-connected`).
2. Add a repository CI check that fails if `ManagedRulePolicy`/`ManagedCacheStore` are reachable from `core-model`, `feature-blocklist`, `blocking-accessibility`, `blocking-usagestats`, or `blocking-overlay` source sets.
3. Reserve vocabulary: routine code must not use "authority", "managed", or "policy" for its own types.
4. Review rule: a PR touching `Routine*` and `Managed*` is rejected by default.

---

## 9. Data model (proposed)

| Field | Type | Notes |
|---|---|---|
| `id` | UUID string | Immutable; prefixes owned rules |
| `schemaVersion` | Int = 1 | Unknown > supported ⇒ unavailable, not guess |
| `revision` | Int | Optimistic concurrency |
| `name` | String ≤64 | Also the compiled rule name |
| `enabled` | Bool | Disable ≠ delete |
| `tier` | BreakLevel | Pre-commits strictness |
| `timeZoneID` | IANA string | Copied into the compiled rule |
| `window` | Schedule? | nil = manual-only |
| `windowTargets` | `{ mode: blockList \| allowList, groupIDs: [String] }` | Window projection; mode explicit |
| `manualTargets` | `{ mode: blockList, groupIDs: [String] }` | Manual projection; iOS v1 is block-list only |
| `components` | Set | v1: `window`, `focus` |
| `manualDurationMinutes` | Int? | 5…1440; required when `focus` is present |

**A single `targets` + `allowListMode` pair is wrong [V].** `FlintShieldStore.applyAllowList` treats the selection as *permitted* apps, while `startBlockNow` treats it as *blocked* apps. Sharing one selection blob between the window and the manual run silently inverts protection on run-now. Two target records (or two selections) are mandatory, and the compiler must refuse to cross-apply.
| `createdAt` | epoch ms | Diagnostics |
| `pendingDeletion` | Bool = false | Intent only |
| `compiledRuleIDs` | map | Reconciliation aid |

**Persistence:** iOS App Group `flint.routines.v1` (new accessors on `FlintGroupStore`); Android DataStore `ROUTINES_V1` key + codec beside `PrefsCodec`. No changes to `flint.rules`, `flint.limits`, `flint.openLimit.rules`, editor sidecar, or history.

**Excluded:** routine-owned Time/Open limits (Android keys are per-package **[V]**; iOS could but parity fails).

---

## 10. Compiler

### iOS (proposed)

Input: routine + existing owned rules + resolved selection.
Output: `[FlintRuleArbiter.Mutation<FlintScheduleRule>]` (window) and/or a session start request.

- Validate: `FlintSchedule.issues`, `FlintSelectionValidation` (allow-list empty, token cap), `FlintProtectionPolicy.issue(forNew:)`.
- Apply: `FlintSchedulesController.applyBatch(rules:deleting:)` **[V]** then `reload()`.
- Preserve `protection` from the existing rule so `incarnation` survives.

### Android (proposed)

Input: routine + existing owned rules + groups.
Output: `EditorChange`.
- `upserts` from a `RuleDraft`-equivalent mapping (`RuleDraft.toRule` semantics **[V]**).
- `deleteIds` = owned − desired.
- Apply: `commitments.request(...)`; results surface via `EditorCommitmentDialog`.

### Failure semantics (both)

| Failure | Result |
|---|---|
| Invalid window/selection | invalid; draft retained; nothing armed |
| Capacity (iOS) | `capacity_unavailable`; existing protection intact |
| Tier gate | existing confirm/wait/defer/deny |
| Storage unavailable | unavailable; never optimistically "on" |
| Partial batch | existing atomicity rules apply |

---

## 11. Conflict resolution

Reuse, do not fork:

- iOS: safety floor → policy → pass → grants → causes; strongest tier headline (ADR-012 §3).
- Android: `BlockOverlapPolicy.strongest` (tier → open-ended → end → reason priority → id) + `afterExemptions` **[V]**.

Routine rules: overlapping routines compose additively; a routine never auto-replaces a running session; capacity refusal never retires another cause; allow-list exempts only from its own cause.

---

## 12. Migration and compatibility

| Concern | Assessment |
|---|---|
| Rule schema | Unchanged — routine rules are ordinary records **[V]** |
| History schema | Unchanged — no new event types or fields **[V]** |
| New keys | Additive only |
| Existing installs | No key ⇒ feature absent; zero migration |
| Presets | Kept; become Stage 0 seeds |
| Downgrade | Routine record ignored; compiled rules still enforce (fail-safe) |
| Corrupt routine record | Unavailable; owned rules remain enforced |

---

## 13. Assessment of the owner/compiler design against current source

| Claim | Verdict |
|---|---|
| "Reuse the arbiter/editor store" | **Correct and mandatory** — any direct write would violate ADR-012 §2/§8 |
| "Compile into existing causes" | **Correct** — Sleep already does this on both platforms **[V]** |
| "No new engine/scheduler" | **Correct** — nothing in the design requires one |
| "Routine changes are cheap" | **Overstated** — ownership, reconciliation, capacity and deferral are real work |
| "Routines add capability" | **Overstated** — they add packaging/legibility over existing capability; the red-team is right |
| "Six archetypes are needed" | **Not supported** — three intents plus custom; Sleep must be referenced, not duplicated |

**Recommendation:** keep the architecture, but gate Stage 1 on Stage 0 evidence. The design is safe; its *value* is the unproven part.

---

## 14. New files (proposed, not created)

| Platform | File | Purpose |
|---|---|---|
| iOS | `FlintRoutine.swift` | model + schema |
| iOS | `FlintRoutineCompiler.swift` | pure compile/diff |
| iOS | `FlintRoutineController.swift` | load/save/apply via arbiter |
| iOS | `FlintRoutineState.swift` | derived state |
| iOS | `FlintRoutineProtectionLayer` (in existing layers file or new) | reconcile + health |
| Android | `core-model/routine/Routine.kt` | model |
| Android | `core-model/routine/RoutineCompiler.kt` | pure compile |
| Android | `core-datastore/.../RoutineStore.kt` | codec + DataStore key |
| Android | `feature-blocklist/.../RoutineViewModel.kt` | apply/state |
| Android | `feature-blocklist/.../RoutineScreens.kt` | list/editor |

No new Gradle module.

---

## 15. Corrections from the independent platform reviews

Two free-model agents independently reviewed the first draft against source (iOS, Android). They found real errors; this table records them so the package does not carry known-wrong claims.

| # | First draft said | Correction (source) | Consequence |
|---|---|---|---|
| C1 | "A routine cannot start a session at a scheduled time — impossible without the app" | Correct **for Flint**; a user-authored Shortcuts personal automation can invoke `StartSessionIntent` (`openAppWhenRun = false`) with the app backgrounded **[V]** | Copy must say "Flint has no session scheduler", not "impossible" |
| C2 | "Capacity preflight refuses at cap − headroom" | `FlintArmingHealth` is a post-hoc ledger; `isNearCap` is advisory; `startBlockNow` passes a literal `capacityAvailable: true` **[V]** | Predictive counter + warn; hard refusal only after a real registration failure |
| C3 | "Hide routine rules from the user rule list (one filter)" | Rules are visible to `RulesView`, status projection, Emergency Pass scope and shield copy **[V]** | Prefer visible-but-labelled, or add an explicit `Kind`; a UI-only filter is insufficient |
| C4 | "One `DeviceActivitySchedule` per owned rule" | Each rule also owns `ManagedSettingsStore` `flint.<id>`; iOS 16 caps named stores at 50 **[V]** | Count windows against **two** budgets |
| C5 | "Single `targets` + `allowListMode`" | `applyAllowList` treats the selection as permitted; session start treats it as blocked **[V]** | Per-projection mode + selection is mandatory (§9) |
| C6 | "Delete the record after deleting rules" | Delete can return wait/defer/deny **[V]** | Two-phase deletion; tombstone until rules actually retire |
| C7 | "Automatic activation" (Android) | Publication is not activation; boundaries activate at read time but never mutate **[V]** | Never promise boundary actions |
| C8 | Routine pre-commits tier | Raising a tier is `ALLOW_AFTER_DISCLOSURE`, automation included **[V]** | Tier fixed at creation; later raises are user-confirmed edits |
| C9 | "Compile into BlockRules" (implicitly via the store) | `BlockRulesStore.upsert` bypasses `validation`/`CommitmentPolicy`/`apply` on the same key **[V]** | Prohibit the path; negative test |
| C10 | "Limits excluded for parity" | `EditorLimitsChange` is one package per change and `apply` rewrites the whole limits domain **[V]** | Stronger reason to exclude; never claim atomic multi-app budgets |
| C11 | (unstated) | `republish()` only refreshes the legacy source **[V]** | Use `reconcileAndPublish`, never `republish` |
| C12 | (unstated) | Deleted causes stay as tombstones until their boundary **[V]** | Reuse stable ids; bound cause churn |
| C13 | (unstated) | `Unavailable` retains the last-good rule set **[V]** | Derived state must be failure-first, never `armed == enabled` |

### 15.1 Still unknown after both reviews

1. Whether the iOS activity pool is per app or per extension bundle.
2. Whether a limit's schedule+event pair consumes one slot or two.
3. Real iOS refusal behaviour and cap on current OS versions.
4. Whether >50 named stores fail loudly.
5. Whether `intervalDidStart` is delivered after reboot with the app never launched.
6. Whether Android's `specialUse` FGS survives stock Doze and target OEMs long enough to poll a boundary.
7. Whether a no-op DataStore edit re-emits and re-wakes publication.
8. Whether queued DEFER boundaries apply with the process dead.

These are device questions and must not be answered by inference.

