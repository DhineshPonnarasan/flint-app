# 02 — Research and evidence map

**Status:** research only.
**Method:** the founder blueprint's source register was read in full, then its two central empirical claims were independently retrieved and checked against the primary papers on 2026-11-19. Sources not retrieved in this pass are labelled **[B]** (blueprint-reported) and must not be cited externally until re-checked.

**Important:** this document does **not** claim that blocking apps, routines, or Flint improve mental health, academic performance, or wellbeing. It maps what the literature supports and where the product would be overreaching.

---

## 1. Verification log (what was actually checked)

| Claim as stated in the blueprint | Result | Detail |
|---|---|---|
| one sec field experiment: 280 participants, 6 weeks, 36% of attempts dismissed, 37% fewer attempts, 57% lower actual openings | **Confirmed** | Grüning, Riedel & Lorenz-Spreen, *PNAS* 120(8):e2213114120, 2023-02-16. Abstract and results match: N=280 completers over 6 weeks; 36% dismissal (CI 0.35–0.36); attempts 166→105/week (−37%); combined −57%. Authors state dropouts were excluded from main analyses and self-selection is an acknowledged limitation. |
| Mobile-internet blocking RCT: month-long, 2-week block, 91% improved on ≥1 outcome | **Confirmed** | Castelo, Kushlev, Ward, Esterman & Reiner, *PNAS Nexus* 4(2):pgaf017, 2025-02-18. n=467 randomised, cross-over waitlist; block via the **Freedom** app (iOS only); 91% improved on ≥1 of SWB/mental health/sustained attention; compliance was low (266 set it up; 119 = 25.5% met the compliance definition). |
| all other citations | **Not independently re-fetched** | Retained as blueprint-reported; see §3. Treat as leads, not proof. |

**Two discrepancies worth recording (none are factual errors in the blueprint, but all matter for product claims):**

1. The internet-blocking RCT measured a **total mobile-internet block**, which is a far stronger intervention than app-level blocking. Its effect sizes cannot be transferred to Flint's mechanism. The blueprint already says this; we agree and will not repeat the numbers as product evidence.
2. The RCT's compliance rate (25.5%) is arguably its most product-relevant finding: **people struggled to keep a hard block in place even when paid and studied.** Any product claim that "hard blocking works" must be paired with the adherence problem.

---

## 2. Evidence table (graded)

**Grades:** A = randomised or meta-analytic with consistent findings · B = systematic review / strong observational · C = single observational or small trial · D = institutional guidance or vendor claim · E = anecdote/hypothesis.

### 2.1 Strong / moderate

| # | Claim | Source | Date | Type | Method, N, duration | Key finding | Limitations | Grade | Product implication |
|---|---|---|---|---|---|---|---|---|---|
| E1 | A brief interruption with an explicit option to dismiss reduces target-app openings | Grüning et al., *PNAS* 120(8):e2213114120 · https://doi.org/10.1073/pnas.2213114120 | 2023-02 | Field experiment + preregistered online experiment | N=280 completers, 6 weeks; online N=500 | 36% of attempts dismissed; −37% attempts; −57% actual openings; "option to dismiss" was the strongest component, deliberation message ineffective | Self-selected users; dropouts excluded; app's founder is a co-author; iOS-only | **A−** | Friction-with-choice is the best-evidenced mechanism; routines are *not* that mechanism |
| E2 | Removing mobile internet for 2 weeks improves sustained attention, mental health, SWB | Castelo et al., *PNAS Nexus* 4(2):pgaf017 · https://doi.org/10.1093/pnasnexus/pgaf017 | 2025-02 | Preregistered RCT, cross-over waitlist | n=467 randomised; 2-week block; 4 weeks total | dz≈0.45 SWB, 0.56 mental health, 0.23 attention; 91% improved ≥1 outcome; only 25.5% compliant | Total internet block via Freedom; motivated sample (83% ≥5/7); iOS only; expectancy effects acknowledged | **A−** (for the intervention, not for Flint) | The *problem* is real and causal evidence exists for strong interventions; it does not validate app-level routines |

### 2.2 Reported by the blueprint, not re-verified in this pass

| # | Claim | Source (as cited) | Date | Type | Reported method | Grade (provisional) | Note |
|---|---|---|---|---|---|---|---|
| E3 | Smartphone-use frequency has a small negative association with university academic performance (r = −0.12); in-class multitasking strongest | *Acta Psychologica* 2025 · https://doi.org/10.1016/j.actpsy.2025.105374 | 2025 | Meta-analysis, 45 studies | correlational synthesis | **B** | Association only; do not market as causation |
| E4 | Problematic smartphone use is associated with poorer academic achievement | PMC11220804 | 2024 | Systematic review/meta-analysis | heterogeneous definitions | **B−** | "Problematic use" definitions vary widely |
| E5 | Digital distraction in education is a multi-factor problem | *ETR&D* 2025 · https://link.springer.com/article/10.1007/s11423-025-10550-6 | 2025 | Systematic review, 26 articles | qualitative synthesis | **B** | Supports environmental restructuring, not a specific feature |
| E6 | Personalised quit/continue reminders reduced time on the most problematic app by ~29 min/day | *JMIR mHealth* 2026 · https://mhealth.jmir.org/2026/1/e56824/ | 2026 | RCT, 70 iPhone users, 3 weeks | personalised reminders | **C+** | Primary outcomes (problematic social-media use, self-efficacy) not significant |
| E7 | Digital self-regulation interventions show possible benefit but very low certainty | *Frontiers in Public Health* 2026 · https://doi.org/10.3389/fpubh.2026.1933595 | 2026 | Systematic review/meta-analysis | low-certainty evidence | **C** | The correct conclusion is "more rigorous evaluation needed" |
| E8 | Goal setting, self-monitoring, feedback, prompts, rewards, social support are associated with engagement | PMC10545861 | 2023 | Systematic review, 28 studies | engagement mechanisms | **B−** | Cannot establish which technique drives which outcome |
| E9 | one sec longitudinal in-the-wild data (1,039 users, ~13.4 weeks) supports friction | CHI 2024 · https://doi.org/10.1145/3613904.3642370 | 2024 | Observational commercial data | usage + 249 qualitative | **C+** | Not causal |
| E10 | University digital-wellness guidance recommends notification reduction, phone-free periods, scheduled focus, phone out of sight, planned breaks, offline alternatives | 9 university pages listed in the blueprint §11 | 2025–2026 | Institutional guidance | — | **D** | Evidence of institutional concern and practice, not efficacy |
| E11 | Campus deployment of physical tap-to-block devices (Brick) at WVU | WVU news, Oct 2026 | 2026 | Institutional news | — | **D** | Proves NFC/tap is not a differentiator by itself |
| E12 | Screen Time frameworks, Family Controls entitlement, ManagedSettings, DeviceActivity behaviour | Apple developer documentation | current | Vendor documentation | — | **V-doc** | Capability source of truth for iOS |
| E13 | UsageStatsManager / AccessibilityService / FGS capabilities and Play policy | Android developer documentation | current | Vendor documentation | — | **V-doc** | Capability source of truth for Android |

---

## 3. What the evidence does NOT support

These are the claims Flint must avoid, and they constrain the product:

1. **"Blocking apps improves mental health."** No trial of app-level blocking shows this. The causal evidence (E2) is for removing mobile internet entirely, with low adherence.
2. **"Routines will increase focus."** No study tests multi-component routine automation. E8 supports goal setting/monitoring as engagement mechanisms, not automation as an outcome mechanism.
3. **"NFC makes habits stick."** No evidence. E11 shows physical tap devices exist and are being deployed; that is market validation, not efficacy.
4. **"Streaks drive retention without harm."** No evidence in this literature; the blueprint itself forbids shame-based streaks. Treat streaks as unvalidated.
5. **"Flint can measure reduced screen time."** Flint's own history covers focus sessions, not device usage, on iOS; Android usage data is permission-gated and partial. Any screen-time claim would be unsupported.
6. **Clinical framing of any kind.** Explicitly excluded.

**The one mechanism with strong support is the one Flint does not currently ship:** a brief, optional interruption with an explicit "don't open" choice (E1). Smart Routines is a *different* mechanism (pre-commitment + reduced setup cost). It may help adherence, but that is a hypothesis.

---

## 4. Evidence → product implications

| Evidence | Implication for Smart Routines | Implication against |
|---|---|---|
| E1 (friction + dismiss option) | If Flint adds "intentional opening," it should copy the *dismiss option*, not the message | Routines alone leave the strongest mechanism unimplemented |
| E2 (strong intervention, low compliance) | Adherence is the real problem; reducing setup cost is directionally right | Do not promise outcomes from a weaker intervention |
| E3/E4 (small associations) | Target specific transitions (study start, bedtime) rather than "reduce phone use" | Do not use academic-performance claims in marketing |
| E6 (reminders help modestly) | Scheduled cues are plausible | Not a reason to build a notification engine |
| E8 (goal setting/monitoring) | Optional goals and a weekly reflection are defensible P2 | Do not build challenges/leaderboards in v1 |
| E10 (university guidance) | Study/Sleep/Family routines match institutional advice | Guidance is not evidence of app efficacy |
| E11 (Brick on campus) | Physical triggers are not unique; Flint's differentiator must be software coherence + openness | Do not lead with NFC |

---

## 5. Source-quality assessment

| Dimension | Assessment |
|---|---|
| Strongest evidence available | E1 and E2 — both peer-reviewed, both with real behavioural or objective outcomes |
| Weakest link in the blueprint | The jump from "digital distraction is real" to "routines will help" — no study tests that bridge |
| Publication bias risk | Commercial-app studies (E1, E9) involve app authors; effect sizes should be treated as upper bounds |
| Generalisability | Both key studies are iOS-only, self-selected, and (E1) exclude dropouts. Android users may differ |
| Recency | Several 2025–2026 sources are recent and not yet widely replicated; treat as provisional |
| What would change our mind | A trial showing that pre-specified multi-component routines improve adherence versus a prefill-only control. None exists |

---

## 6. Evidence gaps we should fill ourselves (cheaply, privately)

1. **Internal usage analysis (local, aggregate, no upload):** how often do existing users repeat the same (group, duration, tier) within 7 days? This directly tests assumption A1.
2. **Schedule adoption:** what share of users have ≥1 enabled schedule, and what share of those arm successfully? Tests A4.
3. **Support-topic analysis:** do users ask "how do I make this start automatically?" If not, the problem may be smaller than assumed.
4. **Five-user diary study:** for one week, ask participants to note every time they wanted a boundary and what they did instead. Tests A2/A3.

None of these require a server; all can be done from local data with explicit consent.

---

## 7. Claims register (approved / forbidden)

**Approved for product copy:**
- "Protect the time you already decided matters."
- "One definition for your study block; start it or schedule it."
- "Flint tells you when protection is not verified."
- "Local-first; no account; no analytics."

**Forbidden without new evidence:**
- Any mental-health, clinical, ADHD, sleep-disorder, or addiction claim.
- Any academic-performance claim.
- "Reduces screen time by X%."
- "Proven to improve focus."
- "NFC makes habits stick."
- "Free alternative to Opal" as a *capability* claim (competitor features change).

---

## 8. Open evidence questions for the founders

1. Do we have any existing user reports asking for saved routines specifically (not schedules)?
2. Is there appetite to run the A6 experiment (prefill vs saved routine) before committing to the entity?
3. Are we willing to state publicly that the strongest-evidenced mechanism (friction with a dismiss option) is out of scope for v1?
