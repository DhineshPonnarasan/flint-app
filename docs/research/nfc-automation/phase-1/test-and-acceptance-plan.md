# Phase 1 — Test and acceptance plan

**Status: PLAN ONLY.**
**Rule of evidence (non-negotiable):** a test may only be reported at the class of evidence that was
actually produced. **Simulated, static, emulator, and unit results are never reported as physical
hardware validation.**

---

## 1. Evidence classes

| Class | Meaning | Can prove | Cannot prove |
| --- | --- | --- | --- |
| **STATIC** | Code inspection, SDK/JAR inspection, manifest parsing | presence/absence of APIs and config | runtime behaviour |
| **UNIT** | JVM (JUnit) / XCTest, no device | logic: codec, registry, resolver, debounce, authority decode | anything about Android/iOS frameworks |
| **SIM** | Reference model / synthetic events | the *specification's* semantics | Flint's real behaviour |
| **EMULATOR** | Real Android emulator, real app | no-NFC branch, lifecycle, composition, crash safety | any NFC radio behaviour |
| **DEVICE** | Physical phone + physical NTAG215 | radio behaviour, UID, `GET_VERSION`, NDEF round trip, locked/background | other devices not tested |

**Flint's existing vocabulary** (`docs/acceptance/v1-capability-ledger.md`) is `UNIT-TESTED`,
`CI-EMULATOR-VERIFIED`, `SIM-VERIFIED`, `DEVICE-PENDING`, `DEVICE-VERIFIED`. Phase 1 must use those
labels in the ledger and must not promote a row without the matching evidence class.

---

## 2. Software tests (no NFC hardware)

### 2.1 Emulator / software — carry forward from Phase 0 (currently PASS)

| ID | Test | Class | Phase 1 status |
| --- | --- | --- | --- |
| E-01 | `android.hardware.nfc` absent on emulator | EMULATOR | PASS (Phase 0) |
| E-02 | `getDefaultAdapter == null` | EMULATOR | PASS (Phase 0) |
| E-03 | no `nfc` system service | EMULATOR | PASS (Phase 0) |
| E-04 | reader mode unavailable at runtime | EMULATOR | PASS (Phase 0) |
| E-05 | `hasSystemFeature(FEATURE_NFC) == false` in-app | EMULATOR | PASS (Phase 0) |
| E-06 | app does not crash on the no-NFC path | EMULATOR | PASS (Phase 0) |
| E-07 | unguarded `enableReaderMode` throws `NullPointerException` | EMULATOR | PASS (Phase 0, negative control) |

**Phase 1 must re-run E-01…E-07 against the real Flint app** (not the throwaway probe) in S1.

### 2.2 Simulated policy tests — carry forward (currently SIMULATED PASS)

S-01…S-14 in `../phase-0-validation/android-emulator-results.md` §5.3 remain **SIM**. They become the
*expected behaviour table* that `C-*` must prove against production types. **They never satisfy a
`C-*` row by themselves.**

### 2.3 Core acceptance tests — C-01 … C-10 (currently BLOCKED: not implemented)

| ID | Test | Class | Stage | Notes |
| --- | --- | --- | --- | --- |
| C-01 | Identifier validation: token must be exactly 16 bytes | UNIT | S2 | shared fixtures both platforms |
| C-02 | Payload parse: version accepted / unknown version rejected, fail closed | UNIT | S2 | |
| C-03 | Registry CRUD + persistence round trip | UNIT | S2 | Android DataStore reopen; iOS App Group defaults |
| C-04 | Tag → rule mapping resolves to the intended rule | UNIT | S2 | |
| C-05 | Unregistered tag → silent no-op | UNIT | S2 | allowlist-before-action |
| C-06 | Duplicate registration → defined refusal/reassign, never silent overwrite | UNIT | S2 | |
| C-07 | Invalid/oversized/fuzzed payload → fail closed, no crash | UNIT | S2 | fuzz corpus shared |
| C-08 | Debounce suppresses repeats within window; different tag not suppressed | UNIT | S2 | mirrors S-05/S-06/S-14 |
| C-09 | Idempotency: active session not restarted | UNIT | S2/S3 | Android `startSessionIfIdle`; iOS start guard |
| C-10 | Integration: tag start produces a real blocking session | ROBOLECTRIC → DEVICE | S3 | Android-first; iOS twin in S5 |

### 2.4 Wire-format tests — T-1 … T-10 (iOS)

Carried from `../phase-0-validation/session-source-wire-format-compatibility.md` §5. Includes the
**downgrade protection** test: authority state containing `"nfc"` must decode (not throw) on a build
whose enum tolerates unknown values.

---

## 3. Physical Android tests (require a real phone with NFC)

All currently **BLOCKED** (no device). Executed in S3/S6.

| Group | IDs | What must be proven |
| --- | --- | --- |
| Chip identity | V-01, V-02, V-05 | `GET_VERSION` byte 6 = `0x11`; 7-byte UID starting `04` |
| NDEF | V-06…V-12 | write/read byte-identical, 10× round trip, capacity, foreign-tag control |
| Reader mode | AR-01…AR-16 | callback, MIME, payload length, debounce evidence, `TagLostException`, API-23 guard, background/locked = no callback |
| Engine | C-10, X-10 | tap starts a real session; targeted apps block; **tag cannot weaken anything** |
| OEM | A-06…A-08 | locked-screen variance recorded, not assumed |

**Minimum to clear Android (MVE-1, MVE-2, Android half of MVE-5):** V-01/V-02 + AR-04/05/06/14 +
AR-12/13.

---

## 4. Physical iPhone tests (require entitlement + hardware)

All currently **BLOCKED**. Executed in S4/S5/S6.

| Group | IDs | What must be proven |
| --- | --- | --- |
| Entitlement | A2.1–A2.5 | capability selectable; exact formats array recorded (U3) |
| Read | A3.3 | foreground scan returns payload and (if `TAG`) UID |
| Mandatory string | A3.4 | removing `NFCReaderUsageDescription` terminates the app |
| Session | I-01, I-03, I-09 | tap starts session; backgrounded → invalidated, honest recovery; no entitlement → clean failure |
| Unavailable | I-06, I-07 | NFC off / iPad → honest unavailable state |
| Confirmation | X-10 | Hardcore via tag still prompts; tag cannot confirm |
| Accessibility | I-11 | VoiceOver announces scan flow and result |

**Not tested/promised:** background launch, terminated launch, locked-screen triggering (I-04, I-05,
I-08 are documented limitations, not goals).

---

## 5. Cross-platform NDEF round trip

| ID | Test | Class | Stage |
| --- | --- | --- | --- |
| V-09 | Android writes → iOS reads (and reverse) | DEVICE (both) | S6 |
| X-01 | Same sticker on two devices → each has its own registry | DEVICE | S6 |
| X-02 | Reassign tag to another rule | DEVICE | S6 |
| X-06 | App update with existing registry (schema respected) | DEVICE/UNIT | S6 |
| X-07 | Data cleared / reinstall → stickers inert, re-registration works | DEVICE | S6 |

**Gate for freezing the payload:** V-09 must pass before the 19-byte format is declared final.

---

## 6. Rules-engine integration and regression

| ID | Test | Class | Why it matters |
| --- | --- | --- | --- |
| R-01 | Existing `verify-android` / `verify-ios` suites unchanged | UNIT | no regression from new modules |
| R-02 | `TimerViewModel` start path unchanged | UNIT | S3 must not alter manual start |
| R-03 | `BlockDecisionEngine` verdicts identical for non-NFC rules | UNIT | no policy drift |
| R-04 | History aggregation identical for existing sources | UNIT | adding `nfc` must not change buckets |
| R-05 | Old history files (all seven legacy `source` values) still aggregate | UNIT | wire-format compatibility |
| R-06 | Arbiter refuses non-interactive confirmation | UNIT | K-11 invariant |
| R-07 | Android: tag path cannot reach `endTimerSession` / tier change | STATIC + UNIT | start-only |
| R-08 | Merged Android manifest contains no NFC intent filter / exported NFC component | STATIC | K-1 |

---

## 7. Stage acceptance criteria

| Stage | Must be green to proceed |
| --- | --- |
| **S1** | E-01…E-07 rerun on real app; capability gate unit tests; no crash; entry hidden |
| **S2** | C-01…C-09; shared fixture parity Android↔iOS; T-1…T-6 |
| **S3** | C-10; R-01…R-05, R-07, R-08; at least one **physical** tap proven (V-01/V-02 + AR-04/05/06/14) |
| **S4** | Entitlement recorded; A3.3 + A3.4 on hardware; payload tests |
| **S5** | T-7…T-10; resolver tests; confirmation-funnel test; one **physical** tap proven |
| **S6** | V-09 cross-platform; X-01/02/06/07; device matrix rows recorded honestly |
| **S7** | Store/privacy docs updated; ledger rows match evidence; no unverified claim remains |

---

## 8. Test-count sanity (so nothing is silently dropped)

| Category | IDs | Phase 0 state | Phase 1 target |
| --- | --- | --- | --- |
| Emulator/software | E-01…E-07 (7) | PASS (probe app) | PASS (Flint app) |
| Simulated policy | S-01…S-14 (14) | SIM PASS | re-used as spec; not evidence |
| Core | C-01…C-10 (10) | BLOCKED | UNIT/DEVICE |
| Wire format | T-1…T-10 (10) | not started | UNIT |
| Android physical | V-*, AR-* (30) | BLOCKED | DEVICE |
| iPhone physical | I-*, A3.* (16) | BLOCKED | DEVICE |
| Cross-platform | X-01…X-10 (10) | BLOCKED | DEVICE/UNIT |
| Regression | R-01…R-08 (8) | not started | UNIT/STATIC |

---

## 9. Reporting rules

1. Every ledger row states its class (`UNIT-TESTED`, `CI-EMULATOR-VERIFIED`, `DEVICE-VERIFIED`, …).
2. A `DEVICE-VERIFIED` row must cite: device model, OS build, sticker UID, and raw transcript.
3. "Absence" evidence (no callback when locked/backgrounded) requires a timestamped log showing the
   window — not a verbal "nothing happened".
4. Any test that could not run is recorded `BLOCKED`/`NOT RUN` **with a reason**, never omitted and
   never inferred from a sibling doc.
5. No marketing or PR text may cite an emulator or simulated result as NFC validation.
