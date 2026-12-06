# Executive summary — Smart Routines research and implementation proposal

**Date:** 2026-11-19
**Repository state:** `flint-app` @ `491afca3` (`feat/streaks-experience`), 49 modified/untracked files preserved, 5 worktrees untouched (including `D:\flint-pr-review\pr-268-work` and `pr-278-work`).
**Open PR context (observed, not touched):** #268 (Quick Settings tile), #275 (streaks), #278 (R-30 target health), #280 (iOS 27 defaults/pass drain).
**Founder blueprint:** read in full (`Flint_Research_Backed_Product_Strategy_and_Implementation_Blueprint_v2.docx`, v1.0 MVP blueprint + v2.0 research supplement).
**Nature of this work:** research and design only. No source, branch, PR or migration was modified.

---

## Final recommendation

> **GO WITH CONDITIONS** — for a narrow "saved boundary definition" primitive, **after** a one-week validation stage.
> **DO NOT BUILD IN CURRENT FORM** — for the blueprint's broader six-archetype automation platform.

The architecture already proposed (a persisted owner that compiles into existing causes and starts existing sessions) is **correct and safe**, but the red-team finding is decisive: **the P0 capability chain already exists**, and no evidence shows users need a new owner rather than a prefill. Build the cheap experiment first.

---

## The 17 questions, answered directly

**1. What exact problem are we solving?**
People who have already decided to protect a recurring block of time must re-specify and re-arm the same restrictions at every transition, and cannot tell whether the protection is actually in force. Flint can enforce reliably; re-specification cost and state opacity let the intention decay.

**2. Who has this problem?**
Primarily people with a recurring context (study, deep work, bedtime, family meal) who have already tried *some* boundary mechanism and currently rebuild it manually or abandon it. Secondarily, people with a concrete near-term goal (exam week, deadline). Not clinical users, not enterprise/parental admin.

**3. What evidence proves it matters?**
Two primary studies were independently verified:
- one sec field experiment (*PNAS* 2023): N=280 over 6 weeks; 36% of app-opening attempts dismissed; −37% attempts; −57% actual openings.
- Mobile-internet blocking RCT (*PNAS Nexus* 2025): n=467; 2-week block; 91% improved on ≥1 outcome — **but only 25.5% complied**.

The literature establishes that digital distraction is real and that strong interventions can help. **It does not establish that routines help.** That is a product hypothesis.

**4. What do existing solutions fail to address?**
Opal paywalls allow-lists and caps free rules; Freedom paywalls recurring schedules; Forest paywalls allow-lists; both OS built-ins are free but account-bound and not third-party blockers. No major product combines *free recurring schedules + allow-lists + no account + local-first* — that is Flint's real gap, and it is **not** the routine feature.

**5. Why is Smart Routines a good solution?**
It is a *plausible* adherence improvement: it removes re-specification, unifies manual and scheduled entry, pre-commits strictness, and makes state legible. It is defensible because it is a small increment on capabilities the app already has — not because it adds new enforcement.

**6. What is the minimum valuable release?**
A saved definition (name, targets/group, tier, optional window, optional manual duration) that (a) compiles into exactly one existing schedule rule, (b) can start the existing session path, (c) shows derived `idle/scheduled/active/degraded/suspended` state, (d) is ownership-safe and idempotent, (e) refuses honestly when iOS capacity is short.

**7. What should we explicitly NOT build?**
A second engine, a second scheduler, a new `ActiveRulesHolder` source, a managed-policy path, routine-owned per-package limits (Android keys are per-package), run-now allow-list on iOS, pause semantics, six separate archetype mechanics, NFC as a v1 dependency, goals/streaks/challenges inside routines, AI/auto-adjusting tiers.

**8. How should the user experience work?**
Today chips → one-tap start or prefilled sheet; Rules → Routines section → editor; existing confirmation/wait/defer sheets for every gated change; state shown truthfully; failure copy that names the cause. Full detail in `07-ui-ux-proposal.md`.

**9. What should iOS do?**
Own windows (schedules), start block-list sessions on demand, enforce via DeviceActivity/ManagedSettings with the app closed, preflight the ~20-slot pool keeping 3 free. It cannot start a timer at a scheduled time and cannot run allow-list sessions.

**10. What should Android do?**
Own windows as normal rules, start sessions with the existing timer path and arming preflight. Enforcement is reactive (no exact boundary event). Allow-list works for windows; run-now allow-list is a contained UI/model change the engine already supports.

**11. What existing Flint architecture must be reused?**
iOS: `FlintRuleArbiter`, `FlintProtectionPolicy`, `FlintSchedulesController.applyBatch`, `FlintSessionController.startBlockNow`, `FlintArmingHealth`, `FlintProtectionReconciler`, `FlintSleepRulesController` as the compile precedent.
Android: `EditorCommitmentStore`/`EditorChange`, `ActiveRulesBridge`/`ActiveRulesHolder`, `BlockDecisionEngine`, `BlockOverlapPolicy`, `BootReceiver`/`EditorReconciler`.

**12. What architecture changes are necessary?**
One new thin layer per platform (model + pure compiler + controller/VM + derived-state reader), one new persisted key per platform, one new arming-health domain on iOS, one static CI check. **No changes to the engine, the arbiter's semantics, history schema, or rule stores.**

**13. What are the largest risks?**
(1) iOS registration exhaustion breaking existing rules — critical, mitigated by preflight; (2) the feature adds no value over presets — the Stage 0 gate; (3) Android "automatic" promise being false; (4) allow-list asymmetry; (5) orphaned compiled rules; (6) inherited residuals (R-07, R-20, R2p2-N01/N03, R-16, R-30).

**14. How should the implementation be divided?**
Two platform tracks in separate worktrees, one owner per file, contract frozen first. Apply paths are human-owned. Details and the dependency graph are in `08-developer-productivity-and-agent-plan.md`.

**15. Which free models and agents should do which work?**
28 zero-cost models were available. `opencode/flint-40b-free` (red team) and `opencode/nemotron-3.5-super-vl-free` (competitors) succeeded. `nvidia/*` failed (invalid JWT; one model EOL). Free models are appropriate for research, drafting, docs and independent review; contract-adjacent implementation needs human ownership.

**16. What are the acceptance criteria?**
Twelve feature-level criteria in `10-final-implementation-roadmap.md` §8, plus device gates: window arms while closed, capacity refusal is safe, reboot/DST/permission/pass behaviour verified on hardware.

**17. What decisions require founder approval?**
The seven-item checklist in `10-final-implementation-roadmap.md` §12, plus the open-decisions register below.

---

## Comparison with the existing proposal

| Topic | Existing proposal (blueprint + prior design) | Independent conclusion | Difference | Recommendation |
|---|---|---|---|---|
| Core problem | Intention–behaviour gap; routines make boundaries effortless | Same problem, but the *narrow* lever is re-specification + legibility, not automation | Sharper | Adopt narrow statement |
| Feature role | Routines are "the signature feature" | Routines are **parity**, not differentiation; differentiators are free schedules + allow-lists + no account | Major | Re-position |
| Architecture | Owner that compiles into existing rules/sessions | **Correct**, but sequence behind a prefill experiment | Sequencing | Keep design, gate it |
| Archetypes | Six named routines (Study, Deep Work, Sleep, Morning, Reading, Gym, Family Time) | Three intents (+ custom); Sleep must be referenced, not duplicated; the rest are name variants | Major | Cut to three |
| iOS capacity | Not addressed in detail | Hard constraint (~20 slots, shared with sessions/breaks/credits); preflight mandatory | New | Add preflight |
| Android activation | "Automatic activation" implied | No boundary event exists; enforcement is reactive | Major | Fix copy, no promise |
| Allow-list | Treated as generally available | Window-only on iOS; Android run-now is contained but unbuilt | Major | Scope window-only v1 |
| Managed policy | Not discussed | Verified dormant and unreachable; must stay so | New | Add static check |
| Sequencing | M0 stabilize → M1 audit → M2 routines | Stage 0 validation **before** any routine code | Major | Insert Stage 0 |
| Goals/streaks/insights | M3–M5 roadmap | No evidence; conflicts with in-flight streak branch; separate feature | Disagree | Defer/decouple |
| NFC | "Signature trigger" framing | Blocked (entitlement + hardware) and not a differentiator; Brick owns it | Disagree | P2, not positioning |
| Evidence | Strong citations, mostly unverified in-session | Two central studies verified; the routine bridge remains unproven | Refined | Keep evidence boundary |

---

## What we verified vs what remains unproven

**Verified in source (`491afca3`):**- One arbiter/one engine; Sleep compiles into fixed-ID rules on both platforms.
- iOS `startBlockNow` has no allow-list support; no scheduled session start is possible from the monitor.
- iOS capacity instrumentation: threshold 20, headroom 3.
- Android has no exact schedule-boundary trigger; limits are keyed per package; managed policy is unreachable from enforcement.
- Test inventory: 84 iOS test files (~1,331 methods), 241 Android test files; zero device-verified claims.

**Independent platform reviews corrected the first draft on five points:** capacity preflight is *predictive*, not authoritative (`isNearCap` is advisory; `startBlockNow` passes a literal `true`); a single target/blob shared by window and manual run would **invert** allow-list protection; iOS schedule rules also consume named `ManagedSettingsStore`s (≤50); routine rules remain visible to status/pass/shield projections unless an explicit `kind` is added; and Android `publication ≠ activation` — boundaries activate rules at read time but never execute mutations.

**Verified in primary literature:** the two studies named above, with numbers matching the blueprint.

**Unproven (do not present as fact):**
- That routines improve adherence or retention.
- That six archetypes correspond to user needs.
- That prefill is worse than a full routine entity (the Stage 0 experiment).
- Any enforcement behaviour on physical devices.

---

## Open decisions register

| ID | Decision | Owner | Blocks |
|---|---|---|---|
| D1 | Adopt the narrow problem statement? | Founders | everything |
| D2 | Run Stage 0, and what threshold counts as success? | Founders | Stage 1 |
| D3 | Three archetypes or six? | Product | UI, compiler |
| D4 | Wind-down links to Sleep or duplicates? | Product | architecture |
| D5 | Connection manual path: Android-only or deferred? | Product | parity |
| D6 | Friction/dismiss mechanism: separate experiment? | Founders | scope |
| D7 | Hardware available for the device matrix? | Founders | release |
| D8 | Feature flag required for beta? | Eng | rollout |

---

## Deliverables in this package

| File | Contents |
|---|---|
| `01-problem-definition.md` | problem statement, users, scenarios, JTBD, problem tree, root cause, assumptions |
| `02-research-and-evidence-map.md` | graded evidence, verification log, what the evidence does not support |
| `03-competitor-analysis.md` | verified competitor comparison, differentiation, commodity warnings |
| `04-product-recommendation.md` | alternatives, archetypes, trigger priorities, P0/P1/P2 |
| `05-ios-android-feasibility.md` | platform capabilities, constraints, parity matrix, doc/source conflicts |
| `06-architecture-and-repository-map.md` | architecture diagram, repo maps, five preconditions, compiler, migration |
| `07-ui-ux-proposal.md` | navigation, screens, states, error flows, accessibility, Mermaid diagrams |
| `08-developer-productivity-and-agent-plan.md` | free-model findings, task matrix, parallelization, metrics |
| `09-testing-and-risk-matrix.md` | coverage matrix, scenarios, risk register, release gates |
| `10-final-implementation-roadmap.md` | staged plan, effort, acceptance criteria, rollout |
| `EXECUTIVE-SUMMARY.md` | this document |

---

## The one-sentence version

**Flint already has the capability; Smart Routines can make it easier to use — but only if we prove that users need a saved owner rather than a prefill, and only if we refuse to overpromise what iOS and Android can each actually enforce.**
