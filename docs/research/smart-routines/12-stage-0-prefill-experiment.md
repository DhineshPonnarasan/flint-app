# 12 — Stage 0: prefill experiment protocol

**Status:** protocol for founder approval. Nothing implemented.
**Amendment 01 (2026-11-19):** guardrail sources and export changed — see `18-stage-0-protocol-amendment-01.md`. Primary metric, arms, sample size and thresholds unchanged.
**Question it answers:** *Does carrying a saved configuration into the existing start flow produce repeat use — and if so, is a persistent routine owner the next step, or is prefill enough?*

---

## 1. Hypotheses

| ID | Hypothesis | If supported |
|---|---|---|
| **H1** | Surfacing a saved configuration (targets + duration + tier) as a one-tap chip increases repeat use of the *same* configuration versus duration-only chips. | Prefill has value; continue. |
| **H2** | Repeat users maintain **more than one** configuration, or repeatedly edit a prefilled one. | A persistent **owner** (Stage 1) is justified. |
| **H3** | Users independently ask to save, name, or reuse a setup. | Reinforces H2 qualitatively. |
| **H0** | Prefill produces no meaningful change. | Stop; improve Schedules instead. |

**H1 without H2/H3 means: build the chip, not the entity.**

---

## 2. Design at a glance

| Element | Choice |
|---|---|
| Design | Two-arm, parallel-group, between-subject, 14-day observation |
| Unit of randomisation | Installation (stable hash of a local install ID) |
| Arms | A = control (status quo), B = prefill chips |
| Sample | 45–50 analysable per arm (≈100 recruited for attrition) |
| Platforms | iOS and Android, analysed together with a platform term |
| Build | Research build distributed via TestFlight / Play internal track |
| Measurement | Local JSONL, opt-in consent, manual export; **no network, no analytics SDK** |
| Primary endpoint | Day-14 repeat-use rate of one configuration |
| Decision | `12` §9 rules; pre-registered before launch |

---

## 3. Why this design (and what was rejected)

| Alternative | Why rejected |
|---|---|
| Within-subject crossover (14 days each arm) | Order and novelty effects dominate a 2-week habit window; carry-over is unmeasurable |
| Instrument the release app silently | Violates the no-analytics, local-first product principle |
| Lab-only usability test | Measures comprehension, not repeat use |
| Ship the owner to everyone and measure retention | Cannot separate owner value from prefill value; irreversible exposure |
| Compare against "no chips at all" | Unfair: duration chips already exist and would be removed, confounding the result |

**The only clean comparison** is: existing duration-only chips (control) vs configuration-carrying chips (treatment). Everything else stays identical.

---

## 4. Arms — exact difference

| Element | Arm A (control) | Arm B (treatment) |
|---|---|---|
| Today chips | Existing duration-only chips (iOS: Deep study 90 / Reading 30 / Workout 60; Android: `todayPresets`) | Same row, plus up to 3 **configuration chips** = saved (app group, duration, tier) |
| Start sheet | Existing groups row (`Save as group` + group chips) | Same, plus "Use this setup again" promotion of the last configuration |
| Rules tab | Unchanged | Unchanged (templates remain as today) |
| Persistence | Existing app groups only | One additional local record per saved configuration (no owner, no compiled rule) |
| Enforcement | Identical | Identical |

**Critical:** Arm B must not create rules, sessions, or schedules on its own. It only **prefills** the existing editor/start sheet. There is no compiler, no ownership, no new state in Stage 0.

---

## 5. Participants

### 5.1 Inclusion

- Age 18+, owns the device used.
- iOS 16+ or Android 8+.
- Has (or will create during setup) at least one app group / target selection.
- Intends to start at least one focus block per week (self-reported).
- Uses the research build for the full 14 days.

### 5.2 Exclusion

- Previously participated in Flint research in the last 90 days.
- Uses another blocker as their primary tool and will not switch for 14 days.
- Cannot grant the required platform permissions (Screen Time / Accessibility + Usage Access).
- Employees/contractors of the project.

### 5.3 Recruitment and ethics

- Existing users via an in-app opt-in card (research build only) + external recruitment (student/worker communities).
- Pay for **participation time**, not for usage or streaks.
- Written consent covering: local event logging, voluntary export, 90-day retention, right to withdraw and delete.
- No app names, package names, bundle IDs, tokens, URLs, or content are logged.

### 5.4 Randomisation and blinding

- 1:1 by `hash(installID) mod 2`, stratified by platform and by new/existing user.
- Participants are not told which arm they are in.
- Analysts receive arm labels as A/B only; the mapping is opened after the analysis plan is locked.

### 5.5 Sample-size rationale

Primary endpoint is a proportion. Two-proportion comparison, α = 0.05 (two-sided), power = 0.80:

```
n per arm ≈ 7.85 × [p₁(1−p₁) + p₂(1−p₂)] / (p₂−p₁)²
```

Assuming a control repeat-rate near 15%:

| Detectable absolute difference | n per arm | Total |
|---|---|---|
| 30 pp (15% → 45%) | 33 | 66 |
| 25 pp (15% → 40%) | 47 | 94 |
| 20 pp (15% → 35%) | 70 | 140 |

**Recommendation: 45–50 per arm (≈100 recruited).** This detects ~25 pp, which is a *large* effect.

**Honest limitation:** this is a signal-detection pilot, not a confirmatory trial. It cannot detect a 10 pp effect, and a null result does **not** prove prefill is worthless. Both facts must be stated in the readout.

---

## 6. Instrumentation and privacy

- Local append-only JSONL in the app's private storage.
- Consent screen explains every field before any write.
- "Export study log" uses the system share sheet; the participant chooses the destination.
- "Delete study data" removes the file immediately.
- No network permission is added for the study; the release build's local-first boundary is unchanged.
- Fingerprint = salted hash of `(groupID?, durationMinutes, tier, targetCount)`. The salt is per-install and never exported; only the hash is logged.

---

## 7. Event definitions

| Event | When | Fields (privacy-safe) |
|---|---|---|
| `study_consent` | consent accepted | `arm`, `platform`, `build` |
| `sheet_opened` | Start sheet / editor opened | `surface` (`today_chip`, `start_button`, `rules`), `prefill` (bool), `fingerprint?` |
| `config_changed` | any field edited after prefill | `field` (`targets`, `duration`, `tier`), `count` |
| `start_submitted` | user confirms start | `fingerprint`, `tier`, `durationMin`, `targetCount` |
| `start_result` | immediate result | `ok` / `failed(reasonClass)` |
| `session_end` | session ends | `route` (`completed`, `early`, `pass`, `replaced`), `elapsedMin` |
| `break_used` | ordinary break granted | `tier`, `grantSec` |
| `schedule_created` | a window was saved (any surface) | `source` (`editor`, `template`) |
| `export` | log exported | `reason` (free text optional) |

`reasonClass` is a fixed enum (capacity, permission, storage, tierGate, other) — never free text.

---

## 8. Metrics

### 8.1 Primary

**`repeat14`** — proportion of participants with **≥3 starts sharing one fingerprint** within 14 days of their first start.

### 8.2 Secondary

| Metric | Definition | Purpose |
|---|---|---|
| `repeat7` | same, within 7 days | early signal |
| `adopt_prefill` | share of starts initiated from a chip (B only) | is the affordance used at all |
| `time_to_first_start` | consent → first successful start | activation cost |
| `sheet_to_start_ms` | sheet open → submit (median) | friction |
| `edit_rate` | share of prefilled starts where ≥1 field changed | drift / mismatch |
| `abandon_rate` | sheet opened, no start within 10 min | confusion |
| `distinct_configs` | distinct fingerprints per participant | fragmentation (H2) |
| `completion_rate` | natural completions / starts | guardrail |
| `break_rate` | breaks per started session | guardrail |
| `hardcore_share` | Hardcore starts / all starts | guardrail |

### 8.3 Measurement points

| Point | Collected |
|---|---|
| Day 0 | consent, platform, baseline self-report (current workaround, intended use) |
| Day 7 | `repeat7`, `adopt_prefill`, `time_to_first_start`, `abandon_rate`, guardrails |
| Day 14 | `repeat14` (primary), all secondary, `distinct_configs`, guardrails |
| Day 15–21 | interviews, diaries, export collection |

### 8.4 Owner signal (H2/H3) — composite

Any **one** of:

- **Fragmentation:** ≥30% of repeat users have ≥3 distinct fingerprints over 14 days.
- **Drift:** among repeat starts, `edit_rate ≥ 50%` **and** median `sheet_to_start_ms > 15 s`.
- **Articulated demand:** ≥25% of interviewees independently ask to save, name, or reuse a setup.

---

## 9. Decision rules (pre-registered)

Evaluate only if the study reached ≥40 analysable per arm. Otherwise: extend or report as inconclusive.

| Outcome | Condition | Action |
|---|---|---|
| **PROCEED to Stage 1** | `repeat14` lift ≥ **+15 pp** vs control **AND** owner signal **AND** guardrails clean | Approve the narrow owner (`13`) |
| **ITERATE prefIll only** | lift ≥ +15 pp **AND** no owner signal | Ship configuration chips; do not build the owner |
| **EXTEND / RESEARCH MORE** | lift between +5 and +15 pp | Extend to 70/arm, or run a qualitative-led decision |
| **STOP** | lift < +5 pp **and** no articulated demand | Improve Schedules/templates; close the routine proposal |
| **STOP (safety)** | guardrail breach not fixable | Stop regardless of lift |

**Guardrails (must all hold in B):**
1. `completion_rate` drops by no more than 5 pp vs A.
2. No Hardcore starts without the existing disclosure (must be 0 undisclosed).
3. Crash-free sessions ≥ 99%.
4. No unresolved data-export or consent complaint.
5. No increase in `abandon_rate` above 25% absolute.

---

## 10. Qualitative protocol

- **10 interviews** (5 per arm), 30 minutes, after day 14.
- **5 diaries** (3 treatment, 2 control), one entry per day for 7 days.

Script (abridged):

1. "Tell me about the last time you meant to focus but didn't."
2. "Walk me through what you did in Flint that day."
3. "Did you change anything before starting? What and why?"
4. "If you had to set this up again tomorrow, what would you want to be one tap?"
5. "Did you ever want to save this setup? What would you call it?"
6. "Was there a moment you weren't sure protection was on?"
7. "What would make you stop using this?"

Code responses into: re-specification cost, drift, naming demand, trust/state, abandonment triggers. Two coders, disagreements resolved by discussion.

---

## 11. Analysis plan

- Intention-to-treat; per-protocol reported separately.
- Primary: two-proportion comparison with 95% CI; Fisher's exact for small cells.
- Secondary: medians with IQR; no p-values for exploratory metrics.
- Pre-specified segments: platform, new vs existing user. No other subgroup analysis without labelling it exploratory.
- Report absolute and relative differences; never relative-only.
- Publish the analysis script alongside the readout (no raw data).

---

## 12. Threats to validity

| Threat | Mitigation |
|---|---|
| Novelty effect inflates B | 14-day window; compare week 1 vs week 2 slope |
| Exam/holiday seasonality | Record dates; run both arms concurrently |
| Small n | Pre-declare detectable effect; avoid over-claiming |
| Platform mix | Stratify randomisation; report per platform |
| Self-selection | Compare baseline self-reports; report dropouts |
| Hawthorne effect from logging | Log only counts; tell participants logging is minimal |
| Contamination between arms | Install-level assignment; no shared devices |

---

## 13. Timeline and effort

| Week | Work |
|---|---|
| 1 | Instrumentation (both platforms), consent screen, export; recruit 120 |
| 2–3 | 14-day observation |
| 4 | Exports, interviews, diaries |
| 5 | Analysis, readout, decision meeting |

**Effort:** ~2 engineer-weeks (instrumentation + research build), plus ~1 research-week. No enforcement code changes.

---

## 14. Deliverables

1. Pre-registration document (hypotheses, metrics, thresholds) frozen before launch.
2. Instrumentation diff (both platforms) and privacy review.
3. Recruitment and consent materials.
4. Readout: primary/secondary results, guardrails, qualitative themes.
5. Decision memo against §9, signed by founders.

---

## 15. What Stage 0 cannot tell us

- Whether routines improve **long-term** retention (14 days is short).
- Whether users want six archetypes (it tests one mechanism, not a taxonomy).
- Whether iOS capacity or Android OEM behaviour affects routines (no owner exists yet).
- Whether friction/dismiss would outperform prefill (different mechanism, not tested here).
- Causality beyond the app: no screen-time or wellbeing outcome is measured.

---

## 16. Approval required

- D2 in `11-founder-decision-register.md` (run Stage 0 with these thresholds).
- Consent/privacy review of the instrumentation plan.
- Agreement that a null result closes the routine proposal rather than triggering a redesign.
