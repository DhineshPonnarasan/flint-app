# 11 — Founder decision register and package verification

**Status:** D1–D7 **approved 2026-11-19 for Stage 0 only**. Stage 1 remains locked pending the Stage 0 readout. No implementation.
**Supersedes nothing.** This document consolidates decisions already stated across the package; it does not introduce new findings.

---

## Part A — Verification of the 12-file package

### A.1 Method

1. Re-read each file's claims against the correction table in `06-architecture-and-repository-map.md` §15 (C1–C13), which records the independent iOS and Android review findings.
2. Ran a targeted scan for phrases that those corrections superseded.
3. Cross-checked the headline claims in `EXECUTIVE-SUMMARY.md` against `04`, `05`, `06` and `09`.
4. Confirmed the package is additive: no existing document, source file, PR or worktree was touched.

**Limitation:** this is a consistency audit, not a new source audit. The source-level facts were verified when the package was written and re-verified by the two platform agents; nothing here re-runs those checks.

### A.2 Result

| File | Corrected content present | Status |
|---|---|---|
| `01-problem-definition.md` | narrow problem, assumptions A1–A8 | Clean |
| `02-research-and-evidence-map.md` | two verified studies; other citations labelled `[B]` | Clean |
| `03-competitor-analysis.md` | verified/unverified markers; "parity not differentiation" | Clean |
| `04-product-recommendation.md` | per-projection targets; tier fixed at creation; P0-5 labelling | **2 edits applied (see A.3)** |
| `05-ios-android-feasibility.md` | Shortcuts nuance; store budget; publication ≠ activation | **1 edit applied (see A.3)** |
| `06-architecture-and-repository-map.md` | C1–C13 table; per-projection model; prohibited write path; predictive capacity | Clean |
| `07-ui-ux-proposal.md` | journey, state machine, platform-truth copy | Clean |
| `08-developer-productivity-and-agent-plan.md` | free-model evidence incl. 2 failures; task matrix | Clean |
| `09-testing-and-risk-matrix.md` | mode inversion, store budget, write-path negative test | Clean |
| `10-final-implementation-roadmap.md` | staged plan; G0–G4 gates | Clean |
| `EXECUTIVE-SUMMARY.md` | five review corrections recorded | Clean |
| `README.md` | index, evidence legend, PR context | Clean |

### A.3 Consistency edits applied (reason recorded)

| # | File | Before | After | Reason |
|---|---|---|---|---|
| E1 | `04` §7 P0-5 | "Routine rules hidden from the user rule list" | "labelled, not silently hidden; remain visible to rule list, status, pass scope, shield copy" | iOS review correction C3: hiding is a four-surface change and creates a second source of truth |
| E2 | `05` §1 capability matrix | "one `DeviceActivitySchedule` per owned rule" | "one `DeviceActivitySchedule` **and** one named `ManagedSettingsStore`" | iOS review correction C4: iOS 16 caps named stores at 50 |

Both edits align text with corrections already recorded in `06` §15; **no finding was changed**. No other file required alteration.

---

## Part B — Founder decision register (7 decisions)

Each entry: question → options → recommendation → evidence → cost of being wrong → reversibility → blocks.

---

### D1 — Problem framing

**Question.** Do we adopt the narrow problem statement (re-specification cost + state opacity) or the broader "automation for your day" framing?

| Option | Description |
|---|---|
| **A (recommended)** | Narrow: "people re-specify and re-arm the same boundary, and cannot tell whether it is in force" |
| B | Broad: "Flint automates healthy digital boundaries" |
| C | Defer framing until Stage 0 |

**Evidence.** `01` §1–§7; `02` §3 (evidence does not support routine efficacy); `03` §1 (routines are parity).
**If wrong.** Broad framing leads to marketing claims the evidence cannot support and to building automation machinery nobody asked for.
**Reversible.** Yes — cheap.
**Blocks.** Everything.

---

### D2 — Stage 0 and its thresholds

**Question.** Do we run the prefill experiment, and what result counts as "build the owner"?

| Option | Description |
|---|---|
| **A (recommended)** | Run Stage 0 with the thresholds in `12`: proceed only on ≥+15pp repeat-use **and** an owner signal |
| B | Run Stage 0, but treat any positive lift as a go |
| C | Skip Stage 0 and go straight to Stage 1 |

**Evidence.** `01` A1/A6; red-team memo ("prefill may be sufficient"); `10` §2.
**If wrong.** B risks building an unused owner; C risks 13–19 engineer-weeks on packaging.
**Reversible.** No — skipping is a commitment.
**Blocks.** Stage 1.

---

### D3 — Archetypes: three or six

**Question.** Do routines ship as three intents (+ custom) or six named archetypes?

| Option | Description |
|---|---|
| **A (recommended)** | Focus, Wind-down, Connection + custom |
| B | Study, Deep Work, Sleep, Morning, Reading, Gym, Family Time |
| C | One generic routine, no taxonomy |

**Evidence.** `04` §4 (Study/Deep Work/Reading/Gym are content variants); `03` §5 (taxonomy is not differentiation).
**If wrong.** Cost is content and copy, not architecture — low.
**Reversible.** Yes.
**Blocks.** UI copy, template list.

---

### D4 — Wind-down: link to Sleep or duplicate it

**Question.** Does a "Sleep" routine create its own window, or reference the existing Sleep feature?

| Option | Description |
|---|---|
| **A (recommended)** | Link: the routine deep-links to Sleep and never owns `sleep.*` rules |
| B | Duplicate: routine owns its own bedtime window |
| C | Exclude Sleep from routines entirely |

**Evidence.** `06` §6.2, `FlintSleepRulesController` fixed IDs; ADR-012 cause ownership.
**If wrong.** Two owners of one window → contract violation and double-shielding. **High cost, hard to undo.**
**Reversible.** No after shipping.
**Blocks.** Model, compiler, UI.

---

### D5 — Connection manual path

**Question.** Connection needs allow-list. iOS cannot run allow-list sessions. What ships?

| Option | Description |
|---|---|
| **A (recommended)** | Window-only on both platforms; manual allow-list deferred, and the UI says so |
| B | Android-only manual allow-list (honest divergence) |
| C | Defer Connection entirely to v1.1 |

**Evidence.** `05` §7; `06` §7; iOS review (no allow-list parameter; inverted semantics).
**If wrong.** A user taps "Family Time now" and gets a block-list — the exact inversion failure. Support load and trust damage.
**Reversible.** Yes (before ship).
**Blocks.** UI, parity copy.

---

### D6 — Friction/dismiss mechanism

**Question.** Do we fund the only evidence-backed mechanism (brief friction + explicit dismiss option) as a separate track?

| Option | Description |
|---|---|
| **A (recommended)** | Separate experiment after Stage 0; not part of routines |
| B | Bundle into routines v1 |
| C | Do not pursue |

**Evidence.** `02` E1 (PNAS, strongest evidence); `04` §6.
**If wrong.** Opportunity cost, not correctness risk. Bundling would balloon scope and platform risk.
**Reversible.** Yes.
**Blocks.** Nothing in Stage 1.

---

### D7 — Hardware and entitlement

**Question.** When do we start the long-lead dependencies?

| Option | Description |
|---|---|
| **A (recommended)** | File Family Controls distribution requests now; secure 1 physical iPhone + 2 Android devices (stock + one OEM) before Stage 1 ends |
| B | Start after Stage 1 code is written |
| C | Android-first, iOS later |

**Evidence.** `CONTRIBUTING.md:48–50` (per-bundle-ID distribution entitlement); `05` §6 (device matrix); `13` §8.
**If wrong.** iOS shipping slips by weeks/months; device matrix blocks release regardless of code.
**Reversible.** No — lead time is external.
**Blocks.** Stage 4 / release, not Stage 1 coding.

---

## Part C — Approval block

| # | Decision | Recommendation | Founder decision | Date |
|---|---|---|---|---|
| D1 | Problem framing | Narrow | **Approved** | 2026-11-19 |
| D2 | Stage 0 + thresholds | Run with `12` thresholds | **Approved** (Stage 0 only) | 2026-11-19 |
| D3 | Archetypes | Three + custom | **Approved** (content decision, no code in Stage 0) | 2026-11-19 |
| D4 | Wind-down | Link to Sleep | **Approved** (Stage 1 constraint) | 2026-11-19 |
| D5 | Connection manual | Window-only v1 | **Approved** (Stage 1 constraint) | 2026-11-19 |
| D6 | Friction track | Separate, post-Stage 0 | **Approved** (no work started) | 2026-11-19 |
| D7 | Hardware/entitlement | Start now | **Approved** (external lead time) | 2026-11-19 |

**Approval record.** Founders approved D1–D7 on 2026-11-19. Scope of the approval is **Stage 0 instrumentation only**: the prefill experiment described in `12`, prepared in `14`–`17`. Stage 1 (the persistent owner in `13`) remains **locked** and requires a Stage 0 result meeting `12` §9.

**Approval of D1–D5 unlocks:** Stage 0 build (instrumentation only, feature-flagged, no owner).
**Approval does not unlock:** Stage 1 implementation. That requires Stage 0 results reviewed against `12` §9.

---

## Part D — What is explicitly not being approved today

- A persistent routine owner (Stage 1) — conditional on Stage 0.
- Any change to the enforcement engine, arbiter semantics, history schema, or rule stores.
- NFC, routines sharing, goals/streaks inside routines, run-now allow-list on iOS.
- Any public marketing claim about outcomes.
