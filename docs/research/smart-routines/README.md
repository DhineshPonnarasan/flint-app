# Smart Routines — research package

**Created:** 2026-11-19
**Repository state:** `flint-app` @ `491afca3` (`feat/streaks-experience`)
**Status:** research and planning only. **Nothing in this package changes product behaviour, source code, Git state, PRs or worktrees.**

---

## Read in this order

| # | File | What it answers |
|---|---|---|
| 1 | [`EXECUTIVE-SUMMARY.md`](EXECUTIVE-SUMMARY.md) | Recommendation, the 17 founder questions, proposal comparison |
| 2 | [`01-problem-definition.md`](01-problem-definition.md) | What problem, for whom, with what evidence gap |
| 3 | [`02-research-and-evidence-map.md`](02-research-and-evidence-map.md) | What the literature supports and what it does not |
| 4 | [`03-competitor-analysis.md`](03-competitor-analysis.md) | What the market already does; where the real gap is |
| 5 | [`04-product-recommendation.md`](04-product-recommendation.md) | Alternatives, archetypes, P0/P1/P2 |
| 6 | [`05-ios-android-feasibility.md`](05-ios-android-feasibility.md) | What each platform can and cannot do |
| 7 | [`06-architecture-and-repository-map.md`](06-architecture-and-repository-map.md) | Architecture, exact files, five preconditions |
| 8 | [`07-ui-ux-proposal.md`](07-ui-ux-proposal.md) | Screens, states, flows, component reuse |
| 9 | [`08-developer-productivity-and-agent-plan.md`](08-developer-productivity-and-agent-plan.md) | Work breakdown, free-model findings, metrics |
| 10 | [`09-testing-and-risk-matrix.md`](09-testing-and-risk-matrix.md) | Coverage, scenarios, risks, release gates |
| 11 | [`10-final-implementation-roadmap.md`](10-final-implementation-roadmap.md) | Staged plan, effort, acceptance criteria |
| 12 | [`11-founder-decision-register.md`](11-founder-decision-register.md) | Package verification + the seven founder decisions |
| 13 | [`12-stage-0-prefill-experiment.md`](12-stage-0-prefill-experiment.md) | Measurable prefill experiment, thresholds, decision rules |
| 14 | [`13-stage-1-narrow-primitive.md`](13-stage-1-narrow-primitive.md) | Conditional proposal, dependencies, device requirements |
| 15 | [`14-stage-0-implementation-plan.md`](14-stage-0-implementation-plan.md) | Stage 0 audit, smallest surface, randomisation, checklist |
| 16 | [`15-stage-0-event-dictionary.md`](15-stage-0-event-dictionary.md) | Event schema, fingerprint, metric formulas, privacy rules |
| 17 | [`16-stage-0-test-matrix.md`](16-stage-0-test-matrix.md) | Tests incl. Hardcore, abandonment, crashes, assignment |
| 18 | [`17-stage-0-rollout-rollback.md`](17-stage-0-rollout-rollback.md) | Distribution, kill switch, rollback, exit criteria |
| 19 | [`18-stage-0-protocol-amendment-01.md`](18-stage-0-protocol-amendment-01.md) | Guardrail sources + export summary; baseline failure record |
| 20 | [`19-stage-0-macos-runbook.md`](19-stage-0-macos-runbook.md) | Exact macOS/T3 execution sequence |

**Approving?** Start with `11-founder-decision-register.md`; the protocol is `12`; the build it unlocks is `13`; Stage 0 execution is `14`–`17`.

---

## Evidence legend used throughout

| Label | Meaning |
|---|---|
| **[V]** | Verified directly in repository source, or in a primary source retrieved during this work |
| **[B]** | Asserted by the founder blueprint; not independently verified in this pass |
| **[P]** | Proposed by this research |
| **[U]** | Unknown until user research or physical-device testing |
| **V-doc** | Official vendor documentation (capability source of truth) |

---

## What was actually verified

**Repository (source reads at `491afca3`):**
- iOS: `FlintRuleArbiter`, `FlintProtectionPolicy`, `FlintSessionController.startBlockNow`, `FlintSchedulesController.applyBatch`, `FlintSleepRulesController`, `FlintArmingHealth` (threshold 20, headroom 3), `FlintProtectionReconciler`, `DeviceActivityMonitorExtension`.
- Android: `BlockDecisionEngine`, `EditorCommitmentStore`/`EditorChange`, `ActiveRulesBridge`/`ActiveRulesHolder`, `BlockOverlapPolicy`, `BootReceiver`/`TimeChangeReceiver`/`EditorReconciler`, `BlocklistScreen`/`TimerScreen` insertion points.
- Test inventory: 84 iOS test files (~1,331 test methods), 241 Android `*Test*.kt` files, 4 hosted Android smoke cases.

**Literature (primary sources fetched 2026-11-19):**
- Grüning, Riedel & Lorenz-Spreen, *PNAS* 2023 — one-sec field experiment.
- Castelo et al., *PNAS Nexus* 2025 — mobile-internet blocking RCT.

**Competitor sources:** vendor pages/help centres/store listings accessed 2026-11-19 (Opal, one sec, Brick, Freedom, Forest, Apple Screen Time, Android Digital Wellbeing). ScreenZen, Jomo and Apple Focus could not be verified and are marked as such.

---

## What was NOT verified

- Any routine behaviour on a physical device (the feature does not exist).
- The remaining literature cited by the blueprint (E3–E9) — retained as leads.
- Competitor features marked `?` in `03-competitor-analysis.md`.
- The real Apple `DeviceActivity` capacity on current iOS versions.

---

## Open PR context (read-only observation, no interaction)

`gh pr list` at the time of writing showed these open PRs. **None were touched.**

| PR | Title | Relevance |
|---|---|---|
| #268 | Android quick-settings tile and launcher shortcuts (3.2) | Adjacent trigger surface; separate work |
| #275 | Focus streak experience (Android + iOS) | In-flight gamification; routines must not depend on it |
| #278 | R-30 block-surface mount failure in per-target app detail | Reliability residual routines would inherit |
| #280 | iOS 27 defaults flush / Emergency Pass drain guard | Session/pass correctness |

Worktrees on this machine (`git worktree list`): the main checkout, `flint-nfc-phase1`, `D:/flint-build/prA-worktree`, `D:/flint-build/prB-worktree`, `D:/flint-pr-review/pr-269-docfix`. The PR-review clones at `D:\flint-pr-review\pr-268-work` and `pr-278-work` are separate clones, not worktrees of this repository, and were not modified.

---

## How to use this package

- **Founders:** read the executive summary, then `01` and `04`; decide the open register.
- **Engineering:** read `05`, `06`, `09`, `10`; the architecture section answers "what do we touch".
- **Design:** read `07` with the existing screens open side by side.
- **Contributors:** `08` explains the workflow expectations; `06` is the repository map.

### Converting to Word

The package is plain Markdown with Mermaid fences. A single document can be produced with:

```sh
pandoc EXECUTIVE-SUMMARY.md 01-problem-definition.md 02-research-and-evidence-map.md \
  03-competitor-analysis.md 04-product-recommendation.md 05-ios-android-feasibility.md \
  06-architecture-and-repository-map.md 07-ui-ux-proposal.md \
  08-developer-productivity-and-agent-plan.md 09-testing-and-risk-matrix.md \
  10-final-implementation-roadmap.md -o smart-routines.docx
```

Mermaid blocks should be rendered separately (GitHub, or `mermaid-cli`) before conversion; pandoc will otherwise emit them as code blocks.

---

## Maintenance

- This directory is additive. It does not modify `docs/research/nfc-automation/`, `docs/architecture/`, the capability ledger, or any existing report.
- If implementation proceeds, update `09-testing-and-risk-matrix.md` statuses rather than rewriting the conclusions, and record device evidence in `docs/verification/` following existing conventions.
