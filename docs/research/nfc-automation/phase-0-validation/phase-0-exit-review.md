# Phase 0 exit review

**Status: AWAITING DEVELOPER APPROVAL — Phase 1 must not start automatically.**
**Date:** 2026-11-14 · **Architecture under review:** C1 (native Core NFC / native Android NFC, no third-party library)
**Git state:** unmodified — no source, config, schema, dependency, commit or push. Branch `feat/streaks-experience` and all pre-existing changes preserved.

---

## 1. Document review (Task 1)

### 1.1 Inventory

| Group | Files | Reviewed |
| --- | --- | --- |
| Research | `00`–`13`, plus `07a`, `07b` (16 files) | ✅ |
| Phase 0 core | `ios-entitlement-validation`, `android-reader-validation`, `ntag215-hardware-test-procedure`, `device-testing-matrix`, `phase-0-results`, `phase-0-blockers` (6 files) | ✅ |
| Phase 0 execution | `ios-entitlement-execution-checklist`, `android-isolated-reader-test-plan`, `ntag215-get-version-and-ndef-procedure`, `session-source-wire-format-compatibility` (4 files) | ✅ |
| This review | `phase-0-exit-review` | — |

### 1.2 Findings from the review, and what was fixed

| # | Finding | Resolution |
| --- | --- | --- |
| **R-01** | `phase-0-results.md` headline tally said "PASS 6"; the table actually contains **4** PASS rows (1, 2, 14, 15), 3 FAIL, 3 BLOCKED, 5 NOT RUN. Overstated by 2. | **Fixed** — tally corrected in place. |
| **R-02** | **Test-ID collision:** `android-reader-validation.md` §3 defines `AR-01…AR-14`; `android-isolated-reader-test-plan.md` defines `AR-01…AR-16` with different meanings (e.g. `AR-02` is "NFC disabled" in both, but `AR-14` is "custom MIME parse" vs "MIME parse" — close, yet `AR-15/AR-16` exist only in the new file). | **Resolved by authority rule below.** |
| **R-03** | **Test-ID collision:** `ntag215-hardware-test-procedure.md` uses `H-01…H-15`; `ntag215-get-version-and-ndef-procedure.md` uses `V-01…V-12`. `H-02/H-03/H-04` and `V-06/V-07/V-08` cover the same round trip with different numbers. | **Resolved by authority rule below.** |
| **R-04** | `session-source-wire-format-compatibility.md` downgrades INC-1/B-9 from "wire-format risk" to "small additive change". `phase-0-blockers.md` still lists B-9 at 🟡 Medium without the revision. | **Noted** — B-9 severity is now *Medium → Low*, and the recommendation is captured in §3. |
| **R-05** | Two independent free-model reviews could not complete (usage limits). Only the coordinator reviewed the package. | **Disclosed honestly** — see §7. |
| **R-06** | No contradictions found in API levels, payload sizes (19 B / ~491–493 B max), blocker IDs (B-1…B-10) or evidence tiers across the six core files. | No action. |

### 1.3 Authority rule for duplicate IDs

> **Canonical test IDs:** `android-isolated-reader-test-plan.md` (`AR-01…AR-16`) and
> `ntag215-get-version-and-ndef-procedure.md` (`V-01…V-12`) are authoritative.
> The shorter lists in `android-reader-validation.md` §3 and `ntag215-hardware-test-procedure.md`
> are **superseded summaries** and must not be recorded against.
> Mapping: `H-01→V-06`, `H-02→V-07`, `H-03→V-06`, `H-04→V-08`, `H-05→V-01`, `H-06→V-02`,
> `H-07→V-05`, `H-08/H-09` (protection, sacrificial unit) stay standalone, `H-10→V-11`.

### 1.4 What Phase 0 established vs. did not

| Established (with evidence) | Not established (no evidence exists) |
| --- | --- |
| Android NFC APIs are sufficient at `minSdk 23` (verified against `android.jar` + SDK `api-versions.xml`) | Any physical NFC read on any device |
| Core NFC exists at our iOS 16.0 deployment target | Whether the iOS entitlement is obtainable |
| No NFC configuration exists in the repo (greenfield) | Whether our stickers are genuine NTAG215 |
| All research integration points exist at the cited `file:line` | Foreground/background/locked behaviour |
| `source` is `String?` in history on both platforms → additive change is safe | That the additive change works in practice |

**Honest headline:** C1 is **statically viable and unproven on hardware**. "Viable" here means *no
architectural or API-level obstacle was found* — it does **not** mean validated.

---

## 2. Minimum evidence required to approve Phase 1 (Task 6)

Phase 1 may begin only when **MVE-1 … MVE-7** are satisfied. Everything else can wait for Phase 5.

| # | Evidence | Artifact | Owner | Gate |
| --- | --- | --- | --- | --- |
| **MVE-1** | Batch is genuinely **NTAG215** | Raw `GET_VERSION` hex `00 04 04 02 01 00 11 03` on **≥2 stickers** (V-01, V-02) | Either dev | 🔴 Blocks all hardware work |
| **MVE-2** | Android reader path works on hardware | `logcat` from AR-04/AR-05/AR-06/AR-14: UID hex, MIME `application/x-flint-nfc`, 19-byte payload | Dev B | 🔴 Blocks Android |
| **MVE-3** | iOS capability is obtainable | Screenshot: capability selectable **+** exact `readersession.formats` array recorded (A2.1, A2.2) | Dev A | 🔴 Blocks iOS |
| **MVE-4** | iOS read path works on hardware | Physical iPhone XS+ transcript: UID + NDEF (A3.3). If no device: explicit **written waiver** accepting the risk | Dev A | 🔴 Blocks iOS |
| **MVE-5** | Foreground-only guarantee holds | AR-12 (no callback when backgrounded) + A-06 or A-07 (locked) + I-03 | Both | 🟠 Blocks UX copy |
| **MVE-6** | Wire-format decision approved | Written approval of **Option A** + tolerant decoder, with tests T-1…T-10 scheduled into Phase 1's first commit | Both | 🟠 Blocks session-start work |
| **MVE-7** | Open decisions signed off | Decisions **B1–B11** in `12-open-questions-and-technical-risks.md` (esp. B3 token-authority, B4 identity-only payload, B5 no-URL, B9 foreground-only) | Both | 🟠 Blocks design freeze |

**Explicitly NOT required for Phase 1 approval** (defer to Phase 5): full device matrix, OEM
locked-screen survey, accessibility passes, battery measurement, clone controls, cross-device cases.

### Minimum acceptable evidence quality

- Raw hex / logcat / console output — **not** screenshots of a UI
- Device model + OS build recorded with every result
- Absence evidence must be timestamped (e.g. AR-12 "no callback" needs a log showing the window)
- Any unmet item recorded as `BLOCKED`/`NOT RUN` — **never** inferred as PASS

---

## 3. Wire-format decision (Task 5 outcome, for approval)

Full analysis: `session-source-wire-format-compatibility.md`.

**Finding:** adding `nfc` is **additive and safe** — `source` is `String?` on both platforms
(`FlintHistoryEvent.swift:59`, `HistoryEvent.kt:34`), there is **no** exhaustive `switch` over
`FlintSessionSource` (0 matches), and the format is explicitly forward-tolerant
(`focus-history.md:6,69-70`).

**The only strict decode is iOS durable authority state** — `FlintSessionAuthority.Generation.source`
and `PreviousApplication.source` (`FlintSessionAuthority.swift:35,53`), which use the synthesized
Codable conformance and therefore **throw on an unknown raw value**.

**Recommended solution (Option A):**
1. `case nfc = "nfc"` (no existing raw value changes).
2. Tolerant `init(from:)` → unknown raw maps to `.unknown` (already a documented value), so an older
   build reading newer state degrades instead of losing authority state.
3. Persist `originRoute: "automation"` too — already legal (`focus-history.md:45`).
4. Update `focus-history.md:39` (documentation only).
5. Android: no codec change; add an `"nfc"` constant for spelling parity.
6. Tests T-1…T-10 into the **first** Phase 1 commit.

**Severity revised:** B-9/INC-1 is **Low**, not Medium. It is a prerequisite for NFC session
starts, not a risk to existing data.

---

## 4. Equipment requirements (Task 7)

| Test group | Mac + Xcode | Apple Dev account | iPhone XS+ | Android device | NTAG215 sticker | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| **iOS entitlement** (A1.1–A4.4) | ✅ **Required** | ✅ **Required** | — | — | — | Cannot run on Windows |
| **iOS read spike** (A3.3, A3.4) | ✅ Required | ✅ Required | ✅ **Required** | — | ✅ 1 | Simulator has no radio |
| **iOS device matrix** (I-01…I-12) | ✅ Required | ✅ Required | ✅ Required | — | ✅ 2+ | I-08 needs XS+ for background path |
| **Android reader plan** (AR-01…AR-16) | — | — | — | ✅ **Required** | ✅ 1 | Emulator impossible (`hw.nfc` absent, no tag injection) |
| **Android OEM matrix** (A-06…A-08) | — | — | — | ✅ Required (multiple OEMs) | ✅ 1 | Locked-screen variance |
| **Android API-23 guard** (AR-11) | — | — | — | ✅ API 23–25 device, NFC | ✅ 1 | Many old devices lack NFC — verify first |
| **GET_VERSION** (V-01, V-02) | — | — | ✅ iOS *or* ✅ Android | either | ✅ **2+** | Either phone works; external reader optional |
| **NDEF round trip** (V-06…V-08) | ✅ for iOS write | ✅ | ✅ | ✅ | ✅ 1 (+1 sacrificial) | V-09 cross-platform needs both |
| **Protection behaviour** (H-08, H-09) | — | — | ✅ or ✅ | either | ✅ **sacrificial** | **Irreversible** — never a user sticker |
| **Wire-format unit tests** (T-1…T-10) | ✅ for iOS tests | — | — | ✅ for JVM | — | Pure unit tests, **no hardware** |
| **Cross-cutting** (X-01…X-10) | ✅ | ✅ | ✅ | ✅ | ✅ | X-06/07 need reinstall cycles |

**Minimum equipment to clear MVE-1…MVE-5:**
**1 Mac + Xcode + Apple Dev access**, **1 iPhone XS+**, **1 Android device**, **3 NTAG215 stickers**
(2 for identity, 1 sacrificial). One device of each platform is enough to start; the matrix comes later.

**Nothing in this plan is executable on the current Windows host** except the static checks already
done and the wire-format unit tests (which require a build toolchain that is also unavailable).

---

## 5. Phase 0 execution checklist

Ordered by risk. **Stop at the first FAIL.**

### Stage A — Hardware identity (cheapest, kills the biggest assumption) · ~30 min
- [ ] **A-1** Connect either phone; run **V-01** `GET_VERSION` on sticker #1 → expect byte 6 = `0x11`
- [ ] **A-2** Repeat on sticker #2 (**V-02**) → same
- [ ] **A-3** If byte 6 ≠ `11` → **STOP**, reopen `05-ntag215-hardware-analysis.md`
- [ ] **A-4** Record raw hex + batch label in `phase-0-results.md`

### Stage B — iOS entitlement (the only true gate) · ~45 min · **Mac required**
- [ ] **B-1** `make ios-gen` on macOS; confirm `Flint.xcodeproj` regenerates
- [ ] **B-2** Signing & Capabilities → *Near Field Communication Tag Reading* selectable?
- [ ] **B-3** Record exact `com.apple.developer.nfc.readersession.formats` array (**resolves U3**)
- [ ] **B-4** If not selectable → submit entitlement request, record status, **mark iOS BLOCKED**
- [ ] **B-5** Add `NFCReaderUsageDescription` via `project.yml` `info.properties` (not the generated plist)
- [ ] **B-6** Physical read spike in a **scratch target** (A3.3) → capture UID + NDEF
- [ ] **B-7** Negative control (A3.4): without the usage string, session must terminate the app

### Stage C — Android reader (independent of Apple) · ~45 min · **Android device required**
- [ ] **C-1** Create scratch project **outside** `flint-app`
- [ ] **C-2** Run **AR-01, AR-04, AR-05, AR-06, AR-14** → UID, MIME, 19-byte payload in `logcat`
- [ ] **C-3** Run **AR-12** (backgrounded → no callback) and **AR-13** (locked → no callback)
- [ ] **C-4** Run **AR-11** on an API 23–25 device (or record as an accepted-risk waiver)
- [ ] **C-5** Record results; **delete the scratch project** (it must never be merged)

### Stage D — NDEF round trip · ~20 min · **both phones required for V-09**
- [ ] **D-1** Write our 19-byte payload (**V-06**), read back (**V-07**) — byte-identical
- [ ] **D-2** Ten iterations (**V-08**) → 10/10 identical
- [ ] **D-3** Cross-platform write/read (**V-09**) — Android → iOS → Android
- [ ] **D-4** Freeze the payload only after D-1…D-3 pass

### Stage E — Decisions and sign-off · ~30 min · **both developers**
- [ ] **E-1** Approve **MVE-6** wire-format Option A (`nfc` case + tolerant decoder + originRoute)
- [ ] **E-2** Approve **MVE-7** open decisions B1–B11 (especially B3, B4, B5, B9)
- [ ] **E-3** Confirm **which host** runs device validation (`AGENTS.md` targets macOS/T3; this session was Windows — INC-4)
- [ ] **E-4** Confirm device availability and that no shared/graded device is disturbed
- [ ] **E-5** Sign the approval block in §6

### Evidence to attach
Raw `GET_VERSION` hex · `logcat` for AR-04/05/06/14 and absence logs for AR-12/13 · Xcode capability
screenshot + formats array · iPhone read transcript · NDEF round-trip hex · device models/OS builds.
Redact team IDs; never attach credentials.

---

## 6. Approval record

| Item | Decision | Owner | Date |
| --- | --- | --- | --- |
| MVE-1 hardware identity | ☐ approved ☐ rejected ☐ blocked | | |
| MVE-2 Android reader | ☐ approved ☐ rejected ☐ blocked | | |
| MVE-3 iOS entitlement available | ☐ approved ☐ rejected ☐ blocked | | |
| MVE-4 iOS read path (or waiver) | ☐ approved ☐ rejected ☐ blocked | | |
| MVE-5 foreground-only guarantee | ☐ approved ☐ rejected ☐ blocked | | |
| MVE-6 wire-format Option A | ☐ approved ☐ rejected ☐ blocked | | |
| MVE-7 decisions B1–B11 | ☐ approved ☐ rejected ☐ blocked | | |
| **Phase 1 authorised** | ☐ **YES** ☐ NO ☐ partial (name the platform) | | |

**Until this block is signed, Phase 1 does not begin.**

---

## 7. Disclosure — review independence

- The user asked for independent free-model subagent reviews. **Four attempts were made.**
  All failed on provider quota: `longcat-2.5-free`, `glm-5.3-flash-free`, `flint-40b-free` and
  `deepseek-v4.1-flash-free` each returned *"Free usage limit reached."* A final attempt is recorded
  in the session log.
- Consequently the wire-format investigation and this review were performed **directly against
  source by the coordinator**. They are `file:line`-traceable, but they are **single-reviewer**.
- An independent second opinion on §3 (wire format) is **recommended but not required** — the
  evidence is a five-line type check any developer can repeat in two minutes.
- No claim here depends on a source that is now unavailable.

## 8. Not done, by rule

No source modified · no dependency installed · no config changed · no schema or migration touched ·
no commit, push, branch change or history rewrite · `.env` never read · all `feat/streaks-experience`
work preserved untouched.
