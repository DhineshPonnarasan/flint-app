# 01 — Problem definition

**Status:** research only. No source changes.
**Date:** 2026-11-19
**Inputs:** founder blueprint (`Flint_Research_Backed_Product_Strategy_and_Implementation_Blueprint_v2.docx`), repository source at `491afca3`, independently verified literature (see `02-research-and-evidence-map.md`).
**Evidence labels:** **[V]** verified in source or primary literature · **[B]** asserted by the founder blueprint, not independently verified in this pass · **[P]** our proposal · **[U]** unknown / requires user or device evidence.

---

## 1. The narrow problem (what this feature can actually solve)

> **People who have already decided to protect a recurring block of time must re-specify and re-arm the same set of restrictions at every transition, and cannot tell whether the protection they configured is actually in force. Flint can enforce restrictions reliably; the cost of re-specifying them — and the invisibility of their state — is what lets the intention decay into default phone use.**

Three claims are packed into that sentence, and they must be separated because only the third is well evidenced:

1. **People have the intention.** Supported indirectly by survey evidence that a large share of users worry they use their phone too much **[V, Castelo et al. 2025 background]** and by university guidance that assumes students want to reduce distraction **[B]**.
2. **Re-specification cost is the bottleneck.** This is a *product hypothesis*, not a research finding **[U]**. No study we reviewed measures "number of taps to start a focus block" as a mediator of adherence.
3. **State opacity is a real failure mode.** Strongly supported *inside Flint*: the repository already treats "unarmed rule presented as protecting" as the worst failure mode and built an entire arming-health ledger to avoid it (`FlintArmingHealth.swift`; `docs/architecture/protection-contract.md` §1, §8) **[V]**.

The honest framing: **Smart Routines is primarily an adherence and legibility feature, not a new enforcement capability.** If it is sold as "automation that fixes distraction," it will be judged against evidence it cannot meet.

---

## 2. Target user (narrow, testable)

**Primary:** a person who (a) has a recurring context they care about — study block, deep-work block, bedtime, family meal — (b) has already tried *some* boundary mechanism (Screen Time, a blocker, airplane mode, app deletion, willpower), and (c) currently re-creates that boundary manually or abandons it.

**Secondary:** a person who has never used a blocker but has a concrete near-term goal (exam week, a deadline, a sleep problem they attribute to phone use).

**Explicitly not the target for v1:**
- People seeking clinical treatment for problematic use, ADHD, anxiety, depression, or insomnia. Flint must not claim to treat these **[B, and we agree]**.
- Enterprise/parental administration.
- Users who want cross-device or desktop coverage (Freedom owns that).
- Users whose main desire is a *mindful pause* rather than a boundary — that is the one-sec mechanism, a different product surface (see `04-product-recommendation.md` §6).

---

## 3. Three realistic scenarios

**S1 — The commuting postgraduate.**
Mira studies 09:00–12:00 on weekdays. Every morning she opens Flint, picks the same four apps, sets 90 minutes, picks Harder, and starts. Twice a week she forgets, opens Instagram "for a second," and loses the block. She does not want a new app; she wants the block she already designed to be there at 09:00, and to know it is on.

**S2 — The remote engineer.**
Tom's work machine and phone share an office. He has a "Deep Work" schedule 13:00–15:00 but also wants a *manual* 50-minute session when a task needs it, with the same app set and the same tier. Today these are two unrelated configurations that drift apart. He wants one definition, two ways to enter it.

**S3 — The parent at dinner.**
Priya wants 18:30–19:30 to be phone-free for the family, with calls and maps still available. That is an allow-list requirement, not a block list. Today she would have to build a Sleep-like allow-list rule and remember it exists. She wants a named "Family Time" boundary she can also start on demand — and she will be annoyed if "on demand" silently behaves differently from the scheduled version.

S3 is the scenario most likely to expose an over-promise: on iOS, *run-now allow-list does not exist* (see `05-ios-android-feasibility.md` §4).

---

## 4. Jobs to be done

> **When a context I already care about arrives, help me enter the boundary I already decided on with one action, and show me truthfully that it is in force — without making me re-decide, and without taking away my escape route.**

Functional job: enter a pre-decided restriction set at the right moment.
Emotional job: avoid the small indignity of failing at something I already decided.
Social job: be present with the people I am with, without performing phone abstinence.
Trust job: never be told I am protected when I am not.

---

## 5. Problem tree

```
Outcome people want: follow through on study / deep work / sleep / family time
│
├── They do not start the boundary
│   ├── Setup cost each time (re-pick apps, duration, tier)        ← routines can reduce
│   ├── Forgetting the transition (no cue at 09:00)                ← schedule can reduce
│   ├── Decision fatigue ("do I really need it today?")            ← partially addressable
│   └── No salient alternative activity                            ← out of scope for v1
│
├── They start it but it does not hold
│   ├── Enforcement not actually armed (permission, capacity, OS)  ← Flint already models this
│   ├── Weak tier chosen in the moment                             ← routine pre-commits the tier
│   ├── Bypass via OS settings / uninstall                         ← platform limit, documented
│   └── Ordinary break used immediately                            ← existing contract governs
│
├── They cannot tell what is happening
│   ├── Which rule is active, why, until when                      ← Flint has status projection
│   └── Whether it is verified or merely configured                ← arming health exists
│
└── They stop using it
    ├── Setup drift between related configurations                 ← routines can unify
    ├── Guilt / streak pressure                                    ← product choice: avoid
    └── First-week failure with no recovery path                   ← existing recovery exists
```

**What routines can move:** setup cost, transition cueing, configuration drift, pre-commitment of tier, legibility.
**What routines cannot move:** OS enforcement gaps, bypass, clinical outcomes, motivation itself.

---

## 6. Root-cause analysis

| Root cause | Mechanism | Evidence status | Routines address it? |
|---|---|---|---|
| Re-specification cost | Each entry repeats selection + duration + tier | **[U]** product hypothesis | **Yes** — one saved definition, two entry paths |
| Transition invisibility | No cue at 09:00 / 22:30 | **[V]** (OS schedule capability exists) | **Yes, on iOS**; partially on Android (no boundary event) |
| Configuration drift | Manual session and scheduled block are separate objects | **[V]** (Flint has separate session vs schedule models) | **Yes** — one owner, two projections |
| Momentary preference reversal | Easy tier chosen when tired | **[V]** (tier model exists) | **Partially** — routine pre-commits tier, but user can still weaken within contract |
| Enforcement opacity | Rule armed but unobserved | **[V]** (`FlintArmingHealth`, degraded states) | **Yes** — routine state derives from health, not a boolean |
| No replacement behaviour | Blocking leaves a vacuum | **[B]**; plausible | **No** — out of v1 scope |
| Underlying habit | Automatic checking | **[V]** literature (one-sec) | **No** — different mechanism (friction) |

---

## 7. Why existing Flint capabilities are insufficient (the honest case)

This is the strongest challenge to the feature, and it must be answered before building.

| Existing capability | What it already does | Why it may be enough | Why it may not be |
|---|---|---|---|
| Recurring schedules (`FlintScheduleRule` / `BlockRule.schedule`) | Automatic windows, tiers, allow-list, DST handling | It *is* "automation" already | No manual entry with the same definition; no named multi-part routine |
| Sleep / Morning Assist | Named, scheduled allow-list windows | Proves the compile-into-rules pattern | Single-purpose; not general |
| Timer / Block Now | Manual timed session | Covers "start now" | Separate definition; drifts from schedules |
| Routine presets (4 iOS / 5 Android) | Prefill a schedule editor | Zero new architecture | Not persisted, not re-runnable, not visible on Today |
| Saved app groups | Reusable target sets | Removes one setup step | Not a routine; no window/tier/state |
| Shortcuts / Siri (iOS) | Start a session by voice/automation | Covers hands-free entry | No routine identity; one round; no schedule |
| Widgets / Glance | Read-only status | Shows state | No routine entry (iOS widget has no start action; Android widget is display-only) |

**Conclusion:** the capability gap is narrow and real but small: *there is no persisted, named, re-runnable definition that spans manual and scheduled entry and reports its own state.* That is the minimum viable routine. Anything larger is packaging.

---

## 8. Assumptions requiring validation (do not build on these silently)

| # | Assumption | Risk if false | How to test |
|---|---|---|---|
| A1 | Users re-specify the same configuration repeatedly | Feature solves a non-problem | Instrument existing session starts: how often is the same (group, duration, tier) reused within 7 days? |
| A2 | Users want **one** definition usable both manually and on a schedule | Routine entity is over-abstraction; two screens suffice | 8–10 interviews; ask for the last three times they started a block |
| A3 | Named routines ("Study", "Family Time") aid recall and trust | Taxonomy is marketing, not user language | Card-sort with users' own words; do not impose six names |
| A4 | Scheduled windows are actually used and trusted | If schedules are rarely enabled, routines inherit low usage | Query existing schedule enablement and arming health (local only) |
| A5 | A 2-minute first-routine setup is achievable with native app pickers | Onboarding promise fails | Timed usability test on device |
| A6 | Users prefer a routine over a preset chip that prefills the existing editor | Entire entity is unnecessary | A/B a "prefill" build vs a "saved routine" build |
| A7 | Allow-list routines matter as much as block-list | S3 becomes unsupportable on iOS | Interview parents/families specifically |
| A8 | Users will accept "window ≠ timer" semantics | Expectation mismatch → churn | Prototype copy test; measure support questions |

**A6 is the decisive experiment.** If prefilling the existing editor achieves the same adherence, the routine entity should not be built.

---

## 9. Measurable outcomes

Primary (product):
- **Activation:** share of new users who complete one routine (or prefill) within 48 h.
- **Repeat use:** share who activate the *same* definition ≥3 times in 14 days.
- **Follow-through:** self-reported "I did the thing I intended" at session completion (1-tap, optional).

Reliability guardrails (must not regress):
- Scheduled-window arming success rate (from existing arming health).
- Share of routine states shown as `degraded`/`unverified` that later prove armed (false-negative rate).
- Zero cases of a routine causing deletion or weakening of a non-owned rule.

Explicitly **not** success metrics:
- Screen-time reduction (cannot be attributed to Flint).
- Time in app.
- Number of routines created.

---

## 10. What we are not claiming

- Routines do not treat or prevent addiction, anxiety, depression, ADHD, or insomnia.
- Routines do not increase motivation; they reduce the cost of acting on motivation that already exists.
- Routines do not make enforcement more reliable; they must not degrade it.
- A completed routine is not evidence of improved wellbeing.

---

## 11. Founder decisions required

1. Accept the narrow problem statement (adherence + legibility) rather than "automation."
2. Approve A6 as a pre-build experiment, or explicitly waive it.
3. Confirm whether allow-list routines (S3) are in v1 scope — this has direct platform consequences.
4. Confirm the target segment for the first release (students vs knowledge workers vs families).
