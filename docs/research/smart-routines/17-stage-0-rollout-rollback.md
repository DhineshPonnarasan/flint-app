# 17 — Stage 0 rollout and rollback

**Status:** plan. Nothing implemented.
**Constraint:** the app has no remote config and no telemetry. "Rollout" and "kill switch" mean build distribution and participant instruction, not a server toggle.

---

## 1. Build and distribution

| Item | Plan |
|---|---|
| Build identity | Same bundle/application IDs; separate version train (`0.1.0-stage0.<n>`) |
| Gating | `STAGE0` compile flag + `BuildConfig.STAGE0`; release configuration contains no study code |
| iOS distribution | TestFlight internal (needs Apple Developer account; distribution entitlement only if the build is shared outside the team) or direct device install |
| Android distribution | Play internal testing track, or direct APK sideload for research devices |
| Store listings | Unchanged; no public release of the study build |
| Network | No new permission, no endpoint, no SDK |

**Decision:** prefer direct device installs for the first 10 participants (no entitlement dependency), then TestFlight/Play internal for the wider cohort.

---

## 2. Rollout stages

| Stage | Cohort | Duration | Gate to next |
|---|---|---|---|
| R0 — internal smoke | 2–3 team devices (1 iOS, 2 Android) | 2 days | no crash; events validate; no protection regression |
| R1 — pilot | 10 participants (5 per arm) | 7 days | export parses; abandonment and Hardcore paths behave; no privacy complaint |
| R2 — full cohort | 90–100 participants | 14 days | recruitment complete; weekly export compliance |
| R3 — close | all | — | analysis freeze |

Recruitment pauses automatically if R1 fails any gate.

---

## 3. Participant lifecycle

1. Install study build → consent screen (once).
2. Accept → arm assigned (persisted) → events begin.
3. Decline → control UI, no events; app fully usable.
4. Withdraw (any time) → data deleted immediately; no further logging.
5. Day 14 → export prompt; interview invitation (subset).
6. Day 21 → data collection closes; deletion after analysis (see §6).

---

## 4. "Kill switch" (no remote control)

Because there is no server, the switch is a sequence, not a toggle:

| Severity | Action | Time to effect |
|---|---|---|
| P0 privacy or crash defect | Post in the study channel: stop using the build; instruct withdrawal (deletes data) | minutes |
| P1 data-quality defect | Halt recruitment; ask participants to pause exports | hours |
| Any defect requiring code change | Ship a build with `STAGE0` off and a launch-time cleanup of `stage0/` | hours–days (store review may add time) |
| Study completion | Ship a cleanup build after analysis | next release |

**Every build ships a local "Stop study and delete my data" control**, so a participant never depends on the team to exit.

---

## 5. Rollback procedure

| Step | Action | Verification |
|---|---|---|
| 1 | Revert the Stage 0 commits (study files + chip hooks + build flag) | `git diff` contains no protected file |
| 2 | Build and ship a cleanup build that deletes `stage0/` on launch | launch twice; directory absent |
| 3 | Notify participants; confirm deletion on request | acknowledgement log kept outside the app |
| 4 | Re-run `make verify-ios` / `make verify-android` | both green |
| 5 | Confirm no residual behaviour | manual start/stop/Hardcore flows identical to baseline |

**No migrations exist**, so rollback cannot corrupt user data. The only study artefact is the `stage0/` directory.

---

## 6. Data handling at study end

| Step | Timing |
|---|---|
| Exports collected and stored in the research drive | day 14–21 |
| Analysis frozen; pre-registration checked | day 21–28 |
| Raw exports deleted from the research drive | day 90 after collection (or earlier on request) |
| Participant devices purge local logs | automatically at 90 days, or on withdrawal |
| Readout published internally (aggregates only) | after freeze |

No raw export is committed to the repository. No participant identifier is stored in the repo.

---

## 7. Monitoring without telemetry

- **Weekly export compliance:** count of participants who exported, chased by the research owner.
- **Support channel:** one address; every report triaged within 48 h.
- **Crash observation:** participants report; TestFlight/Play console (if used) shows crash-free rate — this is platform-provided, not app telemetry.
- **Data-quality spot check:** parse 3 random exports weekly; assert schema and no forbidden keys.
- **No in-app dashboards**, no event counts shown to participants.

---

## 8. Exit criteria

1. ≥40 analysable participants per arm, or an explicit "inconclusive" declaration.
2. Primary and secondary metrics computable from exports.
3. Guardrails reported (completion, breaks, Hardcore disclosure, abandonment).
4. Interviews and diaries complete.
5. Decision memo signed against `12` §9.
6. If PROCEED: Stage 1 proposal (`13`) re-confirmed against the evidence; D4/D5 constraints unchanged.

---

## 9. Rollout/rollback checklist

| # | Item | Owner | Done |
|---|---|---|---|
| 1 | `STAGE0` flag added; release config excludes study code | Eng | ☐ |
| 2 | Consent screen reviewed by a non-engineer | Research | ☐ |
| 3 | Local delete control present and tested | Eng | ☐ |
| 4 | Export works via share sheet on both platforms | Eng | ☐ |
| 5 | Changed-file allowlist check in CI | Eng | ☐ |
| 6 | R0 smoke on 1 iOS + 2 Android devices | Eng | ☐ |
| 7 | Recruitment materials + consent script approved | Founders | ☐ |
| 8 | Study channel + support address live | Research | ☐ |
| 9 | Pre-registration frozen before first participant | Research | ☐ |
| 10 | Weekly export compliance process agreed | Research | ☐ |
| 11 | Rollback build prepared (STAGE0 off + cleanup) | Eng | ☐ |
| 12 | Data-retention schedule documented | Research | ☐ |

---

## 10. Rollout risks

| Risk | Mitigation |
|---|---|
| Participants do not export | Weekly chase; export prompt at day 14; small cohort |
| Study build leaks to public | Internal tracks only; no listing changes |
| A defect requires a fast revert | Rollback build prepared before R1 |
| Consent misunderstood | Plain-language screen; decline path prominent |
| Arm imbalance from reinstall | Report install churn; analyse by first-observed arm |
| Clock changes corrupt retention | `max(ts, lastTs)` rule (`16` C5) |
| Study code reaches release | Compile flag + changed-file allowlist + `verify_local_first_apk` |
