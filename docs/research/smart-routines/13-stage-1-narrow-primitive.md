# 13 — Stage 1 proposal: the narrow routine primitive

**Status:** proposal only. **Not approved, not implemented, no code written.**
**Gate:** this proposal is executable only if `12` §9 returns **PROCEED**.

---

## 1. What is proposed

A **saved boundary definition** that owns exactly one existing cause type and can start exactly one existing session type:

```
Routine
├── identity:  id, name (≤64), enabled, revision, schemaVersion
├── policy:    tier (fixed at creation), timeZoneID
├── window:    Schedule?  +  windowTargets { mode: blockList | allowList, groupIDs[] }
└── manual:    durationMinutes?  +  manualTargets { mode: blockList, groupIDs[] }
```

Compiled outcomes:
- `window` → **one** existing schedule rule (`FlintScheduleRule` on iOS, `BlockRule` on Android).
- `manual` → **starts** the existing session/timer path; owns no rule.

No new engine, scheduler, rule store, history schema, or `ActiveRulesHolder` source.

---

## 2. Scope

### In scope (P0)

| ID | Capability |
|---|---|
| S1-1 | Create / edit / disable / delete a routine |
| S1-2 | Window projection: one owned schedule rule, tier, allow-list or block-list |
| S1-3 | Manual projection: block-list session only, deterministic request ID |
| S1-4 | Derived state (idle / scheduled / active / degraded / suspended / failed) |
| S1-5 | Ownership: reserved ID namespace, two-phase delete, idempotent re-apply |
| S1-6 | Capacity guard (iOS): predictive counter + honest refusal after a real failure |
| S1-7 | Three templates (Focus, Wind-down→Sleep link, Connection) |
| S1-8 | Feature flag, default off in beta, kill switch |

### Out of scope (explicit)

- Run-now allow-list on iOS (contract change).
- Routine-owned Time/Open limits (Android keys are per package; one change per package).
- Multi-window routines, one-shot future windows, pause/resume.
- NFC, widgets-as-entry, Shortcuts "run routine" intent, Focus Filter mapping.
- Goals, streaks, challenges, insights attribution.
- Routine sharing/import/export.
- Any change to `FlintProtectionPolicy`, `BlockDecisionEngine`, `BlockOverlapPolicy`, or the arbiter's semantics.

---

## 3. Evidence gate (why this, and nothing bigger)

| Stage 0 result | Design decision |
|---|---|
| `repeat14` ≥ +15 pp **and** fragmentation ≥30% | Owner with **multi-component** support (window + manual) |
| `repeat14` ≥ +15 pp **and** drift (edit_rate ≥50%, >15 s) | Owner with strong **prefill/defaults** in the editor |
| `repeat14` ≥ +15 pp **and** articulated demand ≥25% | Owner with **naming + list surface** |
| `repeat14` ≥ +15 pp **and none** of the above | **Chips only** — do not build the owner |
| +5–15 pp | Extend Stage 0; do not proceed |
| < +5 pp | Stop |

This table is the contract between the experiment and the build. It is the answer to "what evidence justifies a persistent owner": **repeat use alone does not**. The owner is justified by *fragmentation, drift, or articulated naming demand* — i.e. by evidence that a single prefill cannot hold the user's configuration.

---

## 4. Model and persistence

Full field table: `06` §9. Non-negotiable details:

1. **Per-projection targets.** `windowTargets` and `manualTargets` are separate, each with its own `mode` and `groupIDs`. A shared selection blob inverts allow-list protection (`06` C5).
2. **Tier is fixed at creation.** Later raises are user-confirmed edits through the existing gate (`04` §3).
3. **Stable rule IDs**: `routine.<routineID>.window`. Reuse on edit; never reuse a deleted routine's ID.
4. **Persistence**: iOS `flint.routines.v1` in the App Group; Android `ROUTINES_V1` in `flint_preferences`. Additive; no changes to rule stores.
5. **`pendingDeletion`** is an intent, not enforcement state; the record survives until owned rules are gone.

---

## 5. Compiler behaviour

| Step | iOS | Android |
|---|---|---|
| Validate | `FlintSchedule.issues`, `FlintSelectionValidation`, `FlintProtectionPolicy.issue(forNew:)` | `RuleDraft` validation + `validateEditorRule` (Harder/Hardcore require a schedule or finite timer) |
| Compile | desired `FlintScheduleRule` preserving `protection` | desired `BlockRule` via `RuleDraft.toRule` semantics |
| Diff | by ID + fields + enabled | same |
| Apply | `FlintSchedulesController.applyBatch` or arbiter batch | `EditorChange(upserts, deleteIds)` via `request`/`confirm` |
| Result | `FlintRuleMutationResult` | `EditorCommitResult` |

**Prohibited:** `BlockRulesStore.upsert` (bypasses validation/commitment) and any direct `ManagedSettingsStore` write outside the arbiter.

**Failure semantics:** invalid → nothing armed; capacity → predictive warning, refuse only after a real registration failure; tier gate → existing confirm/wait/defer/deny; storage → unavailable, never optimistic.

**Write ordering (iOS):** rules first, then the routine record; on record-write failure, reconcile the record *from* the owned rules rather than leaving rules unowned (`FlintSleepRulesController` precedent, with an explicit recovery branch this time).

---

## 6. Derived state

Host-app only in v1. Joins routine → owned rule IDs with `FlintArmingHealth`, `FlintProtectionObservation`, and native activity observation.

| State | Source |
|---|---|
| idle | no occurrence, no owned session |
| scheduled | next occurrence known |
| active | occurrence contains now, or owned session running |
| degraded | enabled but unarmed/unobserved, or status unavailable |
| suspended | pass recovery active |
| failed | last apply failed |

**Never** `armed == enabled`. Activation failures and `Unavailable` store states are failure-first.

Widgets/shield/lock-screen show the rule's name; routine identity there is deferred. If naming is required later, add an explicit `Kind`, not an inferred prefix.

---

## 7. UI surfaces

Per `07`: Today chips, Start-sheet section, Rules section, routine editor, `RuleMutationFlow` / `EditorCommitmentDialog` for gated results, existing `SessionView` for a manual run. No new tokens, tab, or navigation.

Copy obligations:
- Window = time range ("09:00–12:00"), never a duration.
- iOS: "Scheduled routines are enforced by iOS even when Flint is closed."
- Android: "Scheduled routines are enforced when you open a protected app; Android cannot fire at the exact start time."
- iOS manual + allow-list: unavailable, stated plainly.

---

## 8. Dependencies (hardware, entitlement, review)

### 8.1 iOS

| Dependency | Why | Lead time |
|---|---|---|
| Physical iPhone (one supported model) | Simulator cannot prove Screen Time enforcement, capacity, or callbacks | weeks |
| Apple Developer Program membership | Signing, TestFlight | already likely held |
| **Family Controls distribution entitlement per bundle ID** (app + 4 extensions) | Required to ship; development works without it (`CONTRIBUTING.md:48–50`) | **weeks–months, external** |
| TestFlight internal testing | Stage 0 and beta | days |

### 8.2 Android

| Dependency | Why | Lead time |
|---|---|---|
| Physical device, stock Android 15 | A11y/UsageStats/overlay enforcement, Doze | days |
| One additional OEM device (Samsung/Xiaomi) | OEM battery/force-stop behaviour | days–weeks |
| Play internal testing track | Distribution | days |
| `specialUse` FGS declaration + Accessibility disclosure | Play policy | already implemented; re-verify |

### 8.3 Cross-cutting

| Dependency | Why |
|---|---|
| Protection-contract reviewer | Apply paths must not weaken commitments |
| Device acceptance plan additions (`docs/acceptance/`) | Release evidence |
| Capacity/latency measurement on device | Empirical iOS cap is undocumented |
| No NFC hardware required | NFC is out of scope |

### 8.4 What device testing must prove (cannot be faked)

1. Window arms and shields with the host app force-quit; clears at the boundary.
2. Capacity behaviour near the empirical cap (throw vs silent no-op vs eviction).
3. Reboot, time-zone change, and permission revocation lead to honest `degraded`, not `protected`.
4. Pass suspends and resumes routine causes with one spend.
5. Allow-list window keeps dialer/maps reachable (safety row R-26).
6. Android: schedule enforcement latency with only Path B running; force-stop behaviour.

---

## 9. Acceptance criteria

1. Routine persists across restart; edits never touch non-owned rules.
2. Re-applying an unchanged routine performs zero writes and zero re-registration.
3. Window enforces with the host closed (iOS) / detector live (Android) and surfaces degraded honestly.
4. Manual run starts exactly one session; duplicate taps are no-ops.
5. Capacity refusal leaves every existing rule and registration untouched.
6. Delete removes only owned rules; deferred deletion protects an active Hardcore occurrence.
7. Derived state never shows "protected" when unarmed/unobserved.
8. Pass suspends and resumes with one spend; routine UI never computes eligibility.
9. Routine-initiated sessions record `originRoute = "automation"`.
10. No routine source references managed policy/cache, or `BlockRulesStore`.
11. Allow-list is window-only on iOS and the UI says so.
12. No regression in existing schedule/session/limit/sleep/break/pass tests.

---

## 10. Risks specific to Stage 1

| Risk | Mitigation |
|---|---|
| Registration/store exhaustion (iOS) | predictive guard; two-budget accounting; refusal keeps others |
| Orphaned owned rules | two-phase delete + lifecycle reconcile + prefix ownership |
| Protection inversion via shared targets | per-projection mode; compiler refuses cross-apply |
| Capacity guard over/under-refuses | framed as predictive; hard refusal only after a real failure |
| Derived state drifts | host-only, failure-first, tests for degraded |
| Tier escalation at a boundary | fixed at creation; edits through the gate |
| Inherited residuals (R-07, R-20, R2p2-N01/N03, R-16, R-30) | no limits in v1; session path unchanged; regression suite |
| Streak branch collision | separate worktree/branch; do not touch streak files |

---

## 11. Effort

| Work | Engineer-weeks |
|---|---|
| Contract + model + codec (both) | 2–3 |
| Compilers (both) | 1–2 |
| Apply paths (both) | 3–4 |
| Derived state | 1 |
| UI (both) | 2–3 |
| Tests | 2–3 |
| Device verification | 2–3 |
| **Total** | **13–19** |

Calendar time ~8–11 weeks with two developers and one reviewer, if hardware and entitlement are available.

---

## 12. Rollout

| Phase | Exposure | Gate |
|---|---|---|
| Internal | debug builds | unit + fixture |
| Flagged beta | opt-in, Android first (E2E exists) | hosted E2E + device smoke |
| Public | both | full device matrix + independent review |

Feature flag required. A routine that silently weakens protection is worse than no routine.

---

## 13. What would stop Stage 1

- Stage 0 returns < +5 pp, or no owner signal at ≥ +15 pp.
- Device testing shows windows cannot arm reliably with the host closed.
- Capacity proves materially lower than assumed.
- Ownership machinery produces any cross-rule mutation or orphan.
- Reviewer finds the design requires changing existing protection semantics.

Stopping is a valid outcome; the existing product already delivers the core value.

---

## 14. Approval required

- D1–D5 and D7 in `11-founder-decision-register.md`.
- Stage 0 PROCEED result per `12` §9.
- Confirmation of hardware and entitlement availability (D7).
