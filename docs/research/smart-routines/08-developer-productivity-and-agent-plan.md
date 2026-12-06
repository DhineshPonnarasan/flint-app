# 08 — Developer productivity and agent plan

**Status:** proposal. No implementation performed.
**Context:** this document is informed by an actual multi-agent run in this session, including two free-model failures (below). It does not assume agents are free of cost or risk.

---

## 1. What we learned from the free-model run (evidence, not theory)

The model catalogue exposed **28 zero-cost chat models** across `opencode`, `opencode-go`, `google`, `nvidia`, `minimax*` (verified via the model tool). Attempts:

| Role | Model used | Outcome |
|---|---|---|
| Red team | `opencode/flint-40b-free` | **Succeeded** — produced a detailed, source-grounded critique |
| Competitor research | `opencode/nemotron-3.5-super-vl-free` | **Succeeded** — vendor-cited comparison with honest unverified cells |
| iOS feasibility | `nvidia/z-ai/glm-5.3-flash` | **Failed** — `Invalid JWT serialization` (provider credentials) |
| Android feasibility | `nvidia/deepseek-ai/deepseek-v4.1-flash` | **Failed** — model reached end of life 2026-11-16 |
| iOS/Android retry | `opencode/deepseek-v4.1-flash-free` | Launched on the working provider |

**Conclusions:**

1. "Free" in a catalogue is not the same as "available". Provider auth and model EOL must be checked per run.
2. The `opencode` provider was reliable; `nvidia` was not.
3. Free models produced genuinely useful *analysis* (red team, competitor) but required explicit instructions to cite paths and mark unknowns; without that, they drift into confident prose.
4. Failures were fast and loud — acceptable, provided the workflow retries on a known-good provider and never silently upgrades to a paid model.

**Rule adopted:** every agent task specifies an allowed model list (free only), and the orchestrator records which model produced which finding.

---

## 2. Work breakdown (dependency-aware)

Legend: **∥** can run in parallel with peers in the same stage · **→** must follow.

### Stage 0 — Validate before building

| ID | Task | Platform | Depends | Files | Tests | Review | Risk |
|---|---|---|---|---|---|---|---|
| S0-1 | Instrument repeat-configuration reuse (local, aggregate) | both | — | none (analysis) | n/a | product | Low |
| S0-2 | Prefill-only experiment (presets already exist) | both | S0-1 | `FlintRoutinePreset.swift`, `RoutinePresets.kt`, Today chips | existing preset tests | product + design | Low |
| S0-3 | 5-user diary + 10 interviews | — | — | docs only | n/a | founders | Low |

**Gate:** if S0-2 does not show repeat use beyond the control, stop. Do not build Stage 1.

### Stage 1 — Contract and pure model

| ID | Task | Platform | Depends | Files | Tests | Review | Risk |
|---|---|---|---|---|---|---|---|
| A1 | ADR: routine ownership, ID grammar, capacity policy, no-pause, derived state | both | S0 | `docs/architecture/` (new ADR) | n/a | founders | Low |
| A2 | Routine model + schema + codec | iOS | A1 | `FlintRoutine.swift` | `FlintRoutineModelTests` | iOS owner | Low |
| A3 | Routine model + schema + codec | Android | A1 | `core-model/routine/Routine.kt`, `core-datastore/RoutineStore.kt` | `RoutineStoreTest` | Android owner | Low |
| A4 | Pure compiler (deterministic, no I/O) | iOS | A2 | `FlintRoutineCompiler.swift` | `FlintRoutineCompilerTests` | iOS owner | Medium |
| A5 | Pure compiler | Android | A3 | `core-model/routine/RoutineCompiler.kt` | `RoutineCompilerTest` | Android owner | Medium |

A2∥A3, A4∥A5. No shared files.

### Stage 2 — Apply paths (highest risk)

| ID | Task | Platform | Depends | Files | Tests | Review | Risk |
|---|---|---|---|---|---|---|---|
| B1 | iOS apply via arbiter: create/edit/delete, deferral, idempotent re-apply | iOS | A4 | `FlintRoutineController.swift` | `FlintRoutineArbiterTests` | independent reviewer | **High** |
| B2 | iOS capacity preflight + `routines` health domain | iOS | B1 | `FlintRoutineCapacity.swift`, `FlintArmingHealth` extension | `FlintRoutineCapacityTests` | independent reviewer | **High** |
| B3 | Android apply via `EditorChange`; ownership filter | Android | A5 | `RoutineViewModel.kt`, `BlocklistScreen` filter | `RoutineViewModelTest`, `RoutineOwnershipTest` | independent reviewer | **High** |
| B4 | Derived state reader (both) | iOS/Android | B1/B3 | `FlintRoutineState.swift`, `RoutineState.kt` | `FlintRoutineStateTests`, `RoutineStateTest` | platform owners | Medium |

B1→B2 serial. B3 parallel to B1/B2. B4 splits per platform after its apply path.

### Stage 3 — UI

| ID | Task | Platform | Depends | Files | Tests | Review | Risk |
|---|---|---|---|---|---|---|---|
| C1 | Rules section + routine editor | iOS | B4 | `SchedulesView.swift` (extend), new `RoutineEditor.swift` | UI fixture | design + a11y | Medium |
| C2 | Today chips + start-sheet prefill | iOS | C1 | `TodayView.swift`, `StartFocusSheet.swift` | UI fixture | design | Medium |
| C3 | Routines section + editor | Android | B4 | `BlocklistScreen.kt`, new `RoutineScreens.kt` | Compose tests | design + a11y | Medium |
| C4 | Timer chip row integration | Android | C3 | `TimerScreen.kt` | Compose tests | design | Low |

C1→C2 serial (same surface). C3→C4 serial. iOS and Android tracks parallel.

### Stage 4 — Quality and release

| ID | Task | Platform | Depends | Files | Tests | Review | Risk |
|---|---|---|---|---|---|---|---|
| D1 | Static managed-isolation check | Android/CI | A5 | `scripts/check-routine-isolation.*`, `.github/workflows/repository.yml` | script self-test | devops | Low |
| D2 | E2E: author → arm → shield → pass → resume | Android | C3 | `app/src/androidTest/.../FlintSmokeTest.kt` | hosted E2E | QA | High |
| D3 | Device acceptance additions (capacity, boundary, reboot, DST, pass) | both | C1–C4 | `docs/acceptance/device-acceptance-plan.md` | manual | QA + founders | High |
| D4 | Docs: user help, contributor notes, changelog | both | C1–C4 | `CHANGELOG.md`, help screens | n/a | docs | Low |

```mermaid
flowchart LR
  S0[S0 validate] --> A1[ADR]
  A1 --> A2[iOS model] & A3[Android model]
  A2 --> A4[iOS compiler] --> B1[iOS apply] --> B2[iOS capacity] --> B4a[iOS state] --> C1[Rules UI] --> C2[Today chips]
  A3 --> A5[Android compiler] --> B3[Android apply] --> B4b[Android state] --> C3[Routines UI] --> C4[Timer chip]
  B3 --> D1[isolation check]
  C3 --> D2[E2E]
  C2 & C4 --> D3[device acceptance] --> D4[docs]
```

---

## 3. Parallelization rules

**Safe in parallel**
- iOS track vs Android track (disjoint files).
- Pure model/compiler (A2/A4 vs A3/A5) vs UI design drafts.
- Research, competitor analysis, red team, docs.
- Independent test authoring once interfaces are frozen.

**Single owner required**
- `FlintRuleArbiter` / `EditorCommitmentStore` integration (B1/B3).
- Capacity preflight math and messages (B2).
- Any change to `FlintProtectionPolicy` or ADR-012 interpretation.
- The routine ID grammar and compiler contract (A1/A4/A5) — must be one author to avoid drift.
- `ActiveRulesBridge` / `ActiveRulesHolder` (should not be touched at all).

**Forbidden**
- Two agents editing the same file in parallel.
- An agent editing a file it was not assigned, even to "fix a typo".
- Agents touching `D:\flint-pr-review\*` or `D:\flint-build\*` worktrees.
- Agents running `git` state-changing commands.

---

## 4. Agent allocation matrix

| Work | Who | Why |
|---|---|---|
| Literature/evidence verification | free research agent + human check of 1–2 primary sources | cheap, parallel, verifiable |
| Competitor research | free research agent | succeeded in this session; requires "unverified" discipline |
| Red team | free agent with adversarial prompt | succeeded; valuable independent critique |
| Repo feasibility scans | explore/mobile agents (free) | fast, but must cite paths; cross-check with human |
| ADR drafting | strongest available model + human owner | contract-critical |
| Model/compiler implementation | strongest available model, single owner | pure code, high test coverage |
| Apply-path implementation | **human-led**, agent-assisted | touches the protection contract |
| Unit tests | agent drafts, human reviews assertions | agents write plausible but weak assertions otherwise |
| UI implementation | platform owner + design review | identity preservation |
| Independent review | different agent from implementer, plus human | prevents self-approval |
| Regression analysis | agent + CI | CI is the authority |
| Docs/changelog | free agent | low risk, human edit |

**Quality rule:** a free model may *propose* code in contract-adjacent files, but a human must own the merge. Free models are not the bottleneck; review is.

---

## 5. Verification of agent output (non-negotiable)

1. **Every claim must carry a path/symbol or a URL.** Unsourced claims are treated as opinion.
2. **Every "verified" statement is re-checked** by a different agent or a human before it enters a deliverable.
3. **No agent output is merged without tests that fail before the change.**
4. **Diff review:** the reviewer reads the diff, not the summary.
5. **Build/test evidence:** `make verify-ios` / `make verify-android` output is pasted; "should pass" is not evidence.
6. **No device claim from CI.** Enforcement claims require hardware (`09-testing-and-risk-matrix.md`).

---

## 6. Productivity metrics (and anti-metrics)

| Metric | Definition | Why it matters |
|---|---|---|
| Lead time | first commit → merged | detects coordination cost |
| Review time | ready-for-review → first substantive review | agents increase diff volume; review is the constraint |
| Rework rate | lines/PRs changed within 14 days of merge | proxy for shallow correctness |
| Test quality | mutation-style spot checks: do tests fail when behaviour is broken? | prevents assertion-free tests |
| Escaped regressions | defects found after merge | the only reliability signal that matters |
| Build reliability | % of CI runs green on first attempt | flaky gates destroy trust |
| Conflict resolution time | hours lost to merge conflicts per week | measures parallelization safety |
| Onboarding time | time for a new contributor to ship a small PR | maintainability |
| Contract violations caught | count of ADR-012 violations caught in review | leading indicator |

**Anti-metrics (do not use):** lines of code, number of agents, number of commits, tokens consumed, "features shipped per week".

---

## 7. Practical workflow for this feature

1. **Freeze the contract** (A1) before any parallel work. This is the only hard serialization point.
2. **Run iOS and Android tracks in separate worktrees** to avoid shared-file conflicts; merge only through reviewed PRs.
3. **One agent per file.** Assign files explicitly in the task prompt; reject out-of-scope edits.
4. **Test-first for compilers** (A4/A5): the compiler is pure, so write the truth table before the implementation.
5. **Human gate at B1/B2/B3.** These are the only places a mistake can weaken a user's protection.
6. **Stop at every gate** if evidence is missing. The repo's own culture ("green CI ≠ enforcement") should govern this feature too.

---

## 8. Cost/quality trade-off

| Approach | Quality | Speed | Recommendation |
|---|---|---|---|
| All free models, no human gate | low for contract code; acceptable for research | fast | **Only for research/docs** |
| Free models + human review on every PR | medium–high | medium | **Recommended for v1** |
| Strongest models + human review | high | medium | Use for apply paths and ADR |
| Single human, no agents | high | slow | Baseline |

The honest conclusion: **agents reduce research and drafting time substantially; they do not reduce the need for review on enforcement-adjacent code.** Budget review capacity accordingly.

---

## 9. Risks specific to the agent workflow

| Risk | Mitigation |
|---|---|
| Model EOL / provider auth failure mid-run | allowed-model list + fast retry on `opencode` provider; never auto-upgrade to paid |
| Confident but wrong claims | path/URL requirement + independent re-check |
| Duplicate work | explicit file ownership; one task per agent |
| Merge conflicts | platform-separated worktrees; no shared-file parallel edits |
| Silent scope creep | task prompts list allowed files; diff review rejects extras |
| Test theatre | mutation spot checks; reviewers read assertions |
| Context loss across sessions | repository maps (`06-…`) and ADR are the shared memory, not chat history |
