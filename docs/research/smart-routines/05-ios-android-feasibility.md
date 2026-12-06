# 05 — iOS and Android feasibility

**Status:** research only. All repository claims were read from source at `491afca3`; none were executed on a device.
**Labels:** **[V]** verified in source · **[B]** blueprint claim · **[P]** proposal · **[U]** unknown until device-tested.

---

## 1. Bottom line

Both platforms can host the recommended routine primitive. They cannot host the same *promise*.

| Question | iOS | Android |
|---|---|---|
| Can a routine own a recurring window? | Yes - one `DeviceActivitySchedule` **and** one named `ManagedSettingsStore` per owned rule **[V]** | Yes - `BlockRule.schedule` evaluated by the engine **[V]** |
| Can a routine start a session on demand? | Yes — `startBlockNow` **[V]** | Yes — `session-timer-v2-*` rule **[V]** |
| Can a routine start a session **at a scheduled time**? | **No** — the monitor cannot mint a new session **[V]** | **No boundary event** — enforcement is evaluated on foreground/poll **[V]** |
| Can a run-now routine use an allow-list? | **No** — not implemented in the session path **[V]** | **Not exposed**, but the engine supports it **[V]** |
| Is enforcement host-independent once armed? | **Yes** (extensions) **[V]** | Yes while a detector is live; boot rearm helps **[V]** |
| Exact boundary activation | Yes (OS callback) **[V]** | No (reactive) **[V]** |

**Consequence:** the only behaviour that is consistent across platforms is **(a) a scheduled block-list or allow-list window** and **(b) a manual block-list session**. Everything else must be stated as a platform difference, not smoothed over.

---

## 2. iOS

### 2.1 What exists

| Mechanism | Files | Behaviour |
|---|---|---|
| Rule mutation authority | `FlintRuleArbiter.swift`, `FlintRuleProtection.swift` | revisioned, tier-gated, defers weakening; mints `incarnation`; `applyQueued` |
| Policy | `FlintProtectionPolicy.swift` | ADR-012 matrix as pure functions; `decideStart`, `issue(forNew:)`, batch decisions |
| Schedule rules | `FlintScheduleRule.swift`, `FlintSchedulesController.swift` | one `DeviceActivitySchedule` per enabled rule; `applyBatch(rules:deleting:)` exists |
| Limits | `FlintLimitRule.swift`, `FlintLimitsController.swift` | all-day schedule + threshold event; one slot each |
| Open limits | `FlintOpenLimitRule`, `FlintOpenLimitsController.swift` | registration + credit ledger |
| Sessions | `FlintSessionController.swift`, `FlintActiveSession.swift` | singleton; finite or open-ended (Easy only); `origin`/`ownerID`; auto-clear registration |
| Sleep | `FlintSleepRulesController.swift` | compiles to fixed-ID schedule rules `sleep.night` / `sleep.morning` — the precedent for routines |
| Compile-then-arm | `FlintSchedulesController.applyBatch` + `reload()` | arm-before-retire; arming health recorded |
| Lifecycle | `FlintProtectionReconciler.swift`, `FlintProtectionLiveLayers.swift` | one entry point on launch/foreground/time/config |
| Capacity | `FlintArmingHealth.swift` | `observedActivityThreshold = 20`, `capHeadroom = 3`, `isNearCap ≥ 17` |
| Monitor | `Extensions/DeviceActivityMonitorExtension/FlintMonitor.swift` | `.start/.end/.threshold` → freeze → shield |
| History | `FlintHistoryStore.swift`, `FlintHistoryEvent.swift` | `originRoute` string; source/end-route enums are wire-stable |

### 2.2 Constraints that shape the product

1. **The monitor cannot start a session.** It receives callbacks for activities that were already registered and applies/clears shields. Nothing in the monitor calls `startBlockNow` **[V]**. A "routine starts a 50-minute timer at 09:00" is therefore not implementable **inside Flint**.
   *Independent-review correction:* a user-authored **Shortcuts personal automation** can invoke `StartSessionIntent` (`openAppWhenRun = false`) → `FlintShortcutsRunner` → `startBlockNow` with the app not foregrounded **[V]**. That is user-configured, outside Flint's reconciliation, cannot complete Hardcore's interactive confirmation, and must never be presented as a Flint capability. The accurate statement is "Flint has no session scheduler" — not "impossible".
2. **One session at a time.** An additive start beside a running session is refused with `capacityUnavailable`; replacement is governed by dominance **[V]**.
3. **No allow-list sessions.** `startBlockNow` has no allow-list parameter and the controller contains no `allowList` reference **[V]**. Allow-list is available only on schedule/limit rules.
4. **Finite registration pool.** Each enabled schedule, limit, open limit, active session, ordinary break grant, open-credit grant and pass recovery consumes a slot **[V]**. `FlintArmingHealth` already counts and warns. A routine with three components can consume three slots before any session starts. Each schedule rule **also** claims a named `ManagedSettingsStore` (`flint.<id>`), and iOS 16 caps named stores at 50 **[V]** — so N routine windows cost N activities **and** N stores.
5. **Window floor.** `DeviceActivity` rejects windows shorter than 15 minutes; there is no true "always on" (00:00–23:59 is the widest) **[V]**.
6. **One-shot authoring absent.** The `oneShot: FlintRuleWindow` model exists and is registered, but the editor renders it read-only; ledger R-28 records the gap **[V]**. "Today 18:00–20:00" is not authorable.
7. **Entitlement.** Per `CONTRIBUTING.md:48–50`, the Family Controls *distribution* entitlement is requested per bundle ID (app + four extensions); development and local builds work without it, but App Store distribution requires it. Bundle IDs are placeholders that forks must re-key **[V]**. **Consequence:** routine development can start now; routine *shipping* cannot be scheduled until the entitlement is granted.

### 2.3 What a routine can reliably do on iOS

- Own one recurring window with tier, targets, allow-list, saved time zone.
- Arm it through the arbiter, with revision/incarnation preserved across edits.
- Show honest armed/unarmed/degraded state from `FlintArmingHealth` and `FlintProtectionStatus`.
- Start a manual block-list session with the same targets/tier, with idempotent request IDs.
- Surface existing Emergency Pass suspension without new logic.

### 2.4 What it cannot do (must be stated in UI)

- Start a timer at a scheduled time.
- Run-now allow-list.
- Guarantee enforcement after Screen Time authorization is revoked.
- Guarantee a boundary callback at the exact second (OS scheduling).
- Exceed the registration budget without refusing honestly.

---

## 3. Android

### 3.1 What exists

| Mechanism | Files | Behaviour |
|---|---|---|
| Decision core | `blocking-engine/BlockDecisionEngine.kt` | safety floor → activation → target match → strictest wins; pure Kotlin |
| Rule model | `core-model/Models.kt` | `BlockRule` with schedule/tier/`expiresAtEpochMs`/`runtime` |
| Mutation authority | `core-datastore/EditorCommitments.kt`, `DataStoreEditorCommitments.kt` | `EditorChange(upserts, deleteIds, limits, timerExit)`; `request/confirm/requestEnabled/reconcileRules` |
| Publication | `app/ActiveRulesBridge.kt`, `core-model/ActiveRulesHolder.kt` | source-keyed; `SOURCE_LEGACY` + `SOURCE_DATASTORE` |
| Enforcement | `FlintAccessibilityService`, UsageStats FGS, `BlockScreenCoordinator` | overlay/Activity; safety floor; exemptions |
| Overlap | `BlockOverlapPolicy.kt` | `strongest(...)`, `afterExemptions(...)` |
| Recovery | `BootReceiver`, `DetectorRearm`, `TimeChangeReceiver`, `ClockChangeGuard`, `EditorReconciler` | boot warm + rearm hooks; clock guards; boundary publication |
| Sleep | `SleepRules.kt` | compiles to `sleep-window` / `sleep-morning` rules |
| Timer | `TimerModels.kt`, `TimerViewModel.kt` | `session-timer-v2-*` with expiry; arming preflight |
| Limits | `LimitsStore`, `EditorLimitsChange` | **per package** (`time:<pkg>`, `open:<pkg>`) |
| UI | `MainActivity.kt`, `BlocklistScreen.kt`, `TimerScreen.kt` | tabs + `Detail`; `BlocklistDestination`; Templates rail |
| Widget | `glance/FlintGlanceWidget.kt` | display-only |

### 3.2 Constraints that shape the product

1. **No exact schedule boundary event.** The only alarms are an inexact display refresh (`GlanceSurfaceBridge`, `alarm.set(ELAPSED_REALTIME)`) and completion notifications (`setAndAllowWhileIdle`). Schedule enforcement happens when the engine is consulted: window events (Path A) or a 1 s / 60 s poll (Path B) **[V]**. There is no "fires at 09:00" event to hang routine actions on. **Publication is not activation:** a published rule becomes active at read time; no boundary mutation executes. There are two in-process boundary drivers (the accessibility `EvaluationTimer` and the publication coroutine) and **zero** durable ones.
2. **Limits are per package.** `EditorLimitsChange(packageName, time, open)` enforces one owner per package. Two routines cannot hold distinct limits for the same app. Routine-owned limits would collide with the user's limit **[V]**.
3. **Sessions need a live detector.** `TimerArming` refuses to arm without Path A live or Path B with overlay **[V]**. A routine that starts a session inherits this refusal — correct, but it means "run now" can fail for infrastructure reasons.
4. **`ActiveRulesHolder` is source-keyed with a fixed order.** Adding a third source would change `knownOrder` and re-open the clobber class of bug **[V]**. Routines must publish through the existing DataStore source.
5. **Managed policy is dormant.** `ManagedRulePolicy` / `ManagedCacheStore` are not referenced by any enforcement path **[V]**; routines must not become the first consumer.
6. **OEM risk.** Boot receivers can be stripped, background restrictions can stop the FGS, and force-stop unbinds Accessibility. R-30 documents that overlay mount failure is not fully reflected in Armed health **[V]**.

### 3.3 What a routine can reliably do on Android

- Own a recurring window as a normal rule; enforcement is correct whenever the engine runs.
- Start a manual block-list session with the existing arming preflight.
- Use allow-list mode for windows (engine-supported).
- Recover after reboot/time change via existing paths.
- Publish through the single transactional gate, preserving revisions and harder-wait state.

### 3.4 What it cannot do

- Fire at the boundary while the device is idle.
- Own per-package limits without colliding with the user's.
- Expose run-now allow-list without a UI/model change (engine already supports it).
- Guarantee enforcement after force-stop or A11y revocation (OS-owned).

---

## 4. Capability matrix for routine features

| Routine feature | iOS | Android | Parity? |
|---|---|---|---|
| Saved definition | Yes (proposed) | Yes (proposed) | Yes |
| Scheduled block-list window | Yes **[V]** | Yes **[V]** | Yes (timing differs) |
| Scheduled allow-list window | Yes **[V]** | Yes **[V]** | Yes |
| Manual block-list session | Yes **[V]** | Yes **[V]** | Yes |
| Manual allow-list session | **No [V]** | Engine yes; UI no **[V]** | **No — document divergence** |
| Start at exact boundary | Yes (OS) | **No [V]** | **No** |
| Capacity preflight | Required **[V]** | Not required (`MAX_EDITOR_CAUSES=2000`) **[V]** | Differs |
| Reboot recovery | Extensions + reconciler **[V]** | Boot rearm **[V]** | Yes, different mechanisms |
| Pass suspension | Global **[V]** | Global **[V]** | Yes |
| One-shot future window | Model only, no authoring **[V]** | Absent **[V]** | No |
| NFC trigger | No code; entitlement unapproved **[V]** | No code; no test hardware **[V]** | No |
| Shortcuts/Siri trigger | Exists; extendable **[V]** | Absent **[V]** | No |
| Focus Filter trigger | Exists **[V]** | N/A | iOS-only |
| Widget entry | Read-only widget **[V]** | Display-only Glance **[V]** | Needs deep link |

---

## 5. Documentation vs source conflicts (reported, not silently resolved)

| # | Conflict | Evidence | Resolution |
|---|---|---|---|
| C1 | `PROJECT_CONTEXT.md` lists "Date-specific one-shot" as **ABSENT** on both platforms | iOS `FlintScheduleRule.oneShot: FlintRuleWindow?` exists and is registered; only the editor is read-only (`SchedulesView.swift`); ledger R-28 records the authoring gap | State: **model present, authoring absent** on iOS; absent on Android |
| C2 | An internal NFC research audit describes the `#if canImport(FamilyControls)…` guards as an "iOS 18-era API requirement" | `ios-app/project.yml` sets `deploymentTarget.iOS: "16.0"`; the guards exist so FlintCore compiles where the frameworks are unavailable (e.g. package tests). No iOS-18 API is required by the guards themselves | Treat the audit's iOS-18 claim as **unsupported**; floor remains iOS 16 |
| C3 | Docs and comments call the manual entry "Block Now" | iOS UI says "Start focus" / "Begin N minutes"; Android says the equivalent in `TimerScreen` | Use UI language in product copy; "Block Now" is internal vocabulary |
| C4 | `PROJECT_CONTEXT.md` reports `DEVICE-VERIFIED = 0` | Consistent with this review; no device evidence exists in the repo | Keep; do not upgrade any claim |

---

## 6. Device verification still required (cannot be replaced by CI)

| # | Claim | Why it needs hardware |
|---|---|---|
| D1 | A routine's window arms and shields while the host app is not running | Family Controls behaviour is opaque to simulators |
| D2 | The real `DeviceActivity` capacity and refusal behaviour at/over the cap | Apple does not document the number |
| D3 | Session auto-clear at the logical deadline across lock/sleep | OS callback timing |
| D4 | A11y/UsageStats enforcement after reboot, force-stop, OEM optimisation | Emulator cannot reproduce OEM behaviour |
| D5 | Time-zone/DST behaviour on a real device with a real zone change | Simulator clock control is unreliable |
| D6 | Pass recovery suspends and resumes routine causes | Cross-process ledger |
| D7 | Allow-list window keeps calls/maps reachable (R-26 safety row) | Safety-critical, needs a phone |

**No simulator or CI result may be presented as enforcement proof** (repo principle; we adopt it).

---

## 7. Feasibility verdict

| Platform | Verdict |
|---|---|
| iOS | **Feasible** for windows + block-list sessions. Capacity and the absence of scheduled session start are hard boundaries, not bugs. |
| Android | **Feasible** for windows + sessions. The absence of a boundary event and per-package limits are hard boundaries. |
| Cross-platform | **Consistent user expectations, not identical behaviour.** The product must expose the difference (e.g. "Starts automatically on iPhone; enforces when you open an app on Android"). |
