# 10 — Final implementation roadmap

**Status:** proposal. No code written.
**Recommendation:** run Stage 0 first. Proceed to Stage 1 only if Stage 0 shows a repeat-use signal.

---

## 1. Roadmap shape

```
Stage 0  Validate (1–2 weeks)        ← cheap, decides whether to build
Stage 1  Contract + pure model       ← no enforcement risk
Stage 2  Apply paths                 ← highest risk; human-owned
Stage 3  UI                          ← design-preserving
Stage 4  Device proof + release      ← the only real evidence
```

Nothing in Stage 1–3 may ship to users before Stage 4.

---

## 2. Stage 0 — Validation (1–2 weeks)

| Task | Output | Exit criterion |
|---|---|---|
| S0-1 Local repeat-use analysis | Count of repeated (group, duration, tier) within 7 days, aggregate only | We know whether re-specification is common |
| S0-2 Prefill experiment | Existing presets surfaced on Today + start sheet; instrumentation of tap → start | ≥X% of starters use a prefill (threshold set by founders) |
| S0-3 User research | 10 interviews + 5-user diary | We know whether users say "routine" or "schedule" and whether they want allow-list |

**Decision gate G0:**
- If prefill shows no repeat-use lift **and** interviews do not describe a maintenance burden → **stop**. Improve Schedules instead.
- If either shows signal → proceed to Stage 1 with the narrow scope.

**Cost:** ~1 engineer-week + research time. This is the cheapest possible way to avoid building a feature nobody needs.

---

## 3. Stage 1 — Contract and pure model (2–3 weeks)

| Milestone | Deliverable | Exit gate |
|---|---|---|
| M1.1 ADR | Routine ownership, ID grammar, capacity policy, no-pause, derived state, allow-list scope | Founders approve |
| M1.2 iOS model + codec | `FlintRoutine`, `flint.routines.v1` | unit green; corrupt-record behaviour tested |
| M1.3 Android model + codec | `Routine`, `ROUTINES_V1` | unit green; codec round-trip + unknown fields |
| M1.4 iOS compiler | pure compile + diff | truth-table tests; zero-I/O |
| M1.5 Android compiler | pure compile + diff | maps to `BlockRule` exactly like `RuleDraft.toRule` |

**Gate G1:** both compilers produce byte-identical *intent* (same window, tier, allow-list, targets) from the same fixture routine. Cross-platform fixture file is the contract.

---

## 4. Stage 2 — Apply paths (2–3 weeks)

| Milestone | Deliverable | Exit gate |
|---|---|---|
| M2.1 iOS apply | arbiter batch, create/edit/delete, deferral | idempotent re-apply; ownership tests |
| M2.2 iOS capacity | preflight + `routines` health | refusal leaves all other rules intact |
| M2.3 Android apply | `EditorChange`, ownership filter | gated results render in existing dialog |
| M2.4 Derived state | both platforms | no stored boolean; degraded honesty tested |

**Gate G2:** an independent reviewer confirms no direct writes outside the arbiter/editor store, and no routine path can delete or weaken a non-owned rule.

---

## 5. Stage 3 — UI (2–3 weeks)

| Milestone | Deliverable | Exit gate |
|---|---|---|
| M3.1 iOS Rules section + editor | push screen, prefilled fields | design review; AX5 |
| M3.2 iOS Today chips + sheet | chip row, prefill | one-tap start; fixture UI test |
| M3.3 Android Routines section + editor | destination, rail reuse | Compose tests; AX5 |
| M3.4 Android Timer chip | reuse existing chip row | no layout regression |

**Gate G3:** no new design tokens; screenshots compared against existing surfaces; accessibility pass on device.

---

## 6. Stage 4 — Device proof and release (2–3 weeks, hardware-bound)

| Milestone | Deliverable | Exit gate |
|---|---|---|
| M4.1 Android E2E | author → arm → shield → pass → resume | hosted E2E green |
| M4.2 iOS device matrix | window while closed, capacity refusal, reboot, DST, permission loss | recorded evidence |
| M4.3 Android device matrix | reboot, OEM, force-stop, overlay, A11y loss | recorded evidence |
| M4.4 Docs + changelog | user help, contributor notes | matches observed behaviour |
| M4.5 Release decision | flag on/off | founders sign off |

**Gate G4:** every claim in the release notes is backed by a recorded device observation. No simulator screenshots as proof.

---

## 7. Effort (order of magnitude, not a commitment)

| Work | Engineer-weeks |
|---|---|
| Stage 0 | 1–2 |
| Contract + pure model | 2–3 |
| Apply paths | 3–4 |
| UI | 2–3 |
| Tests (unit + integration) | 2–3 |
| Device verification | 2–3 |
| **Total** | **13–19 engineer-weeks** |

With two developers working platform-parallel and one reviewer, calendar time is dominated by the device gate and review, not by coding: **~7–10 calendar weeks** if hardware is available. Without hardware, the feature cannot be honestly released regardless of code completion.

---

## 8. Acceptance criteria (feature-level)

1. A routine persists across restart, and edits do not alter non-owned rules.
2. Re-applying an unchanged routine performs no writes and no re-registration.
3. A window routine arms and enforces with the host app closed (iOS) / detector live (Android).
4. A manual run starts exactly one session; duplicate taps are no-ops.
5. Capacity refusal (iOS) leaves every existing rule and registration untouched.
6. Deleting a routine removes only its own rules; deferred deletion protects an active Hardcore occurrence.
7. Derived state never shows "protected" when the cause is unarmed or unobserved.
8. Emergency Pass suspends and resumes routine causes with one spend.
9. `originRoute = "automation"` is recorded for routine-initiated sessions.
10. No routine code path references managed policy/cache (static check).
11. Allow-list is window-only on iOS; the UI says so.
12. No regression in existing schedule, session, limit, sleep, break or pass tests.

---

## 9. Rollout strategy

| Phase | Exposure | Guard |
|---|---|---|
| Internal | developers only, debug build | fixture tests |
| Flagged beta | opt-in, one platform first (Android, because E2E exists) | kill switch; no marketing |
| Public | both platforms | only after device matrix |

Feature flag is required. A routine that silently weakens protection in the wild is worse than no routine.

---

## 10. What would make us stop mid-roadmap

- G0 shows no repeat-use and no user-described burden.
- iOS capacity proves lower than assumed in the field.
- Device testing reveals the monitor cannot reliably arm routine windows.
- Ownership machinery produces any orphan or cross-rule mutation.
- Review finds the design requires touching `FlintProtectionPolicy` in a way that changes existing semantics.

**Stopping is a valid outcome.** The repository's existing capabilities already deliver the core value.

---

## 11. Parallel work that should NOT wait

- Close the residual P1s that routines would inherit (R2p2-N01, R2p2-N03, R-16, R-30) if limits or sessions are involved.
- Finish the in-flight streak branch separately; do not merge routine work into it.
- Confirm Family Controls entitlement status before promising any iOS release date.

---

## 12. Founder checklist before Stage 1

- [ ] Approve the narrow problem statement (adherence + legibility, not automation).
- [ ] Approve Stage 0 and its numeric threshold for success.
- [ ] Choose archetypes: three (+ custom) vs six.
- [ ] Decide Wind-down → link to existing Sleep.
- [ ] Decide Connection manual path: Android-only divergence vs wait.
- [ ] Decide whether friction/dismiss is a separate funded experiment.
- [ ] Confirm hardware availability for the device matrix.
