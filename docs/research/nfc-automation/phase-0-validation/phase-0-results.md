# Phase 0 — Results

**Scope:** technical validation of architecture C1 before any implementation.
**Date:** 2026-11-14 · **Host:** Windows 10/11 · **Git state:** unmodified (no commit, no push,
no source, config, schema or dependency change).
**Status vocabulary:** `PASS` (verified with evidence) · `FAIL` (verified failure) ·
`BLOCKED` (prerequisite missing) · `NOT RUN` (requires physical testing).

> **Headline: C1 is technically viable, but it cannot be fully validated from this host.**
> Every *static* platform question passed. Every *physical* question is `NOT RUN`.
> The iOS entitlement question is `BLOCKED` and is the only true gate.

---

## 1. Executive results table

| # | Question | Status | Where |
| --- | --- | --- | --- |
| 1 | Are the Android NFC APIs sufficient for C1 with no third-party dependency? | **PASS** | `android-reader-validation.md` |
| 2 | Does Core NFC exist at our iOS 16.0 floor? | **PASS** | `ios-entitlement-validation.md` §3 |
| 3 | Is the iOS NFC entitlement configured in source? | **FAIL** | `ios-entitlement-validation.md` §2.1 |
| 4 | Is `NFCReaderUsageDescription` configured? | **FAIL** | `ios-entitlement-validation.md` §2.2 |
| 5 | Does the Apple App ID support `com.apple.developer.nfc.readersession.formats`? | **BLOCKED** | `ios-entitlement-validation.md` E6 |
| 6 | Are provisioning/signing configured for NFC? | **BLOCKED** | `ios-entitlement-validation.md` E8 |
| 7 | Is App Store distribution approval obtainable for this entitlement? | **BLOCKED** | `ios-entitlement-validation.md` E9 |
| 8 | Are our stickers genuine NTAG215 (`GET_VERSION` → `0x11`)? | **NOT RUN** | `ntag215-hardware-test-procedure.md` H-06 |
| 9 | Can NDEF be read/written/round-tripped on our stickers? | **NOT RUN** | H-02…H-04 |
| 10 | Is the tag UID readable on both platforms? | **NOT RUN** | H-07 |
| 11 | Does reader mode deliver tags end-to-end on a real device? | **NOT RUN** | `device-testing-matrix.md` A-01 / I-01 |
| 12 | Do background/locked/terminated states behave as designed? | **NOT RUN** | I-03…I-06, A-04…A-08 |
| 13 | Can any NFC behavior be validated on simulator/emulator? | **FAIL (impossible)** | `device-testing-matrix.md` §0 |
| 14 | Do the research's claimed integration points exist in source? | **PASS** | §3 below |
| 15 | Is the security design statically sound? | **PASS** (with 2 NOT RUN) | §5 below |

**Tally (rows 1–15 above, counted exactly):** PASS **4** (rows 1, 2, 14, 15) ·
FAIL **3** (rows 3, 4, 13) · BLOCKED **3** (rows 5, 6, 7) · NOT RUN **5** (rows 8–12).
Every hardware case across all procedures remains `NOT RUN`.

---

## 2. Task 1 — Repository & research audit

### 2.1 Verified as consistent

| Research claim | Verified against |
| --- | --- |
| `FlintSessionController.startBlockNow` exists | `FlintSessionController.swift:565` ✅ |
| `FlintSessionOrigin.automation` exists | `FlintSessionController.swift:102` ✅ |
| `FlintSessionSource` enum exists | `FlintSessionLifecycle.swift:5` ✅ |
| `BlockRulesStore.startSessionIfIdle` exists | `BlockRulesStore.kt:46` ✅ |
| `BlockRule.SESSION_ID_PREFIX == "session-"` | `Models.kt:91` ✅ |
| `BlockDecisionEngine.decide` exists | `BlockDecisionEngine.kt:27` ✅ |
| minSdk 23 / targetSdk 36 / iOS 16.0 | `app/build.gradle.kts:51-52`, `project.yml:18-19` ✅ |
| No NFC code anywhere (greenfield) | repo-wide grep: **zero** matches in `*.{xml,kts,kt,swift,yml,entitlements,plist}` ✅ |
| No `android.permission.NFC`, no NFC intent filters | `AndroidManifest.xml` inspection ✅ |
| Signing identity kept out of the repo | `Config/Signing.xcconfig` contains no team ✅ |
| Android release has no `INTERNET` permission | `app/src/main/AndroidManifest.xml` ✅ |
| `allowBackup="false"` | same ✅ |

**All load-bearing integration points named in `07a`/`07b`/`13` exist exactly as cited.**

### 2.2 Inconsistencies and gaps found

| # | Severity | Finding | Action |
| --- | --- | --- | --- |
| **INC-1** | **High** | Research says "add `FlintSessionSource.nfc`", but that enum's raw values are the **focus-history wire names** with an explicit stability contract: *"Raw values are the focus-history wire names; keep them stable"* (`FlintSessionLifecycle.swift:3-4`) and `docs/architecture/focus-history.md:39` enumerates the allowed `source` values. Adding a case is a **wire-format change** requiring a doc update **and** Android reader parity — neither was in the roadmap. | Add to Phase 1 as a formal schema task (both platforms + `focus-history.md`) |
| **INC-2** | Medium | Research `03` places `ignore()` on `Tag`. It is on **`NfcAdapter`** (`javap` evidence). API level 24 claim is **correct**. | Correct `03` before implementation |
| **INC-3** | Medium | The Phase 0 roadmap (`11`, task 0.1) assumes **Xcode on macOS**. This host is Windows with no Xcode. The de-risking plan is not executable as written here. | See `phase-0-blockers.md` A1 |
| **INC-4** | Medium | `AGENTS.md` local guardrails are written for **"this Mac"** (T3 device tools, iPhone 17 `1BD4732B…`, AVD `flint-test`, Orca) — none of which apply on this Windows host (AVD is `flint-windows-local`, no T3, no Orca, no `make`). Device procedures written against those guardrails will not run here. | Confirm which host executes Phase 0 device work |
| **INC-5** | Low | Research `07a` keyed the registry on `tagUID`; superseded by token-authority (`13-D4`, reconciled by Agent 9). Already documented — ensure `07a` is not read as current. | Pointer already in `07` |
| **INC-6** | Low | `flint://open` deep-link scheme is declared (`project.yml:71-73`) but in-app handling was **not located** in source (open question A10) — pre-existing gap, unrelated to NFC but relevant if NFC ever deep-links. | Re-open if background reading is pursued |
| **INC-7** | Low | The brief's "45 pages" for NTAG215 is wrong (that is NTAG213); NTAG215 has 135 pages. Corrected in `05`; restated in the hardware procedure. | None |

### 2.3 Testing infrastructure (as-found)

| Layer | Available here? |
| --- | --- |
| `make verify-ios` / `ios-test` / `ios-ui` | **No** — `make` and Xcode absent |
| `make verify-android` / `android-test` | **No** — `make` absent; Gradle blocked (JDK 21 required, only 17; dependency download forbidden in Phase 0) |
| `make selftest` (device-free script selftests) | **No** — `make` absent (and `.sh` scripts) |
| GitHub Actions workflows | Present (`ios.yml`, `android.yml`, `android-e2e.yml`, …) — runnable only in CI, not here |
| Robolectric / JVM unit tests | Exist in repo — **NOT RUN** here |

---

## 3. Task 2 — iOS entitlement validation

**Overall: BLOCKED.** Full detail in `ios-entitlement-validation.md`.

- Core NFC vs iOS 16.0 deployment target → **PASS** (`NFCNDEFReaderSession` iOS 11+, `NFCTagReaderSession` iOS 13+).
- `com.apple.developer.nfc.readersession.formats` in `Flint.entitlements` → **FAIL (absent)** — only `family-controls` + app-groups exist.
- `NFCReaderUsageDescription` → **FAIL (absent)** — a missing key terminates the app on first scan.
- App ID capability, offered values (`TAG` vs `NDEF`), provisioning profile, distribution approval → **BLOCKED** (no macOS/Xcode/portal access; no team in repo; precedent `docs/store/ios/review-notes.md` records that **no entitlement request has ever been submitted**).
- Rejection risk → **FAIL (risk documented)**: `react-native-nfc-manager` issue #805.

**No entitlement approval is claimed.**

---

## 4. Task 3 — Android reader validation

**Overall: PASS (static API sufficiency), with 2 required manifest additions and 1 API guard.**
Full detail in `android-reader-validation.md`.

Evidence: 36 `android.nfc.*` classes in the installed `android-36/android.jar`;
`enableReaderMode`/`disableReaderMode` **since API 19**; `Tag.getId()` **since API 10**;
`NdefRecord.createMime` **since API 16** — all ≤ `minSdk 23`, read from the SDK's own
`api-versions.xml`.

Required before implementation:
1. `<uses-permission android:name="android.permission.NFC"/>` (normal, install-time) — **FAIL today**
2. `<uses-feature android.hardware.nfc android:required="false"/>` — **FAIL today**
3. Guard: `NfcAdapter.ignore()` is **API 24** > `minSdk 23` — **FAIL today** (no code exists yet)

Isolated reader-mode test plan prepared (§3 of that file) — **NOT RUN**.

---

## 5. Task 4 — NTAG215 hardware validation

**Overall: NOT RUN.** Static/protocol facts **PASS** (memory map, CC 496 B, 19 B payload with >25×
headroom, 7-byte UID, irreversible lock bits, `0x11` storage byte); physical cases **H-01…H-15 all
`NOT RUN`**.

No NFC reader exists on this host (`Get-PnpDevice` → none), no phone is attached (`adb devices` →
empty), no iPhone is connected. Procedure in `ntag215-hardware-test-procedure.md`.

---

## 6. Task 5 — Device test preparation

**Overall: NOT RUN.** Separate iOS (I-01…I-12) and Android (A-01…A-16) procedures plus 10
cross-cutting cases in `device-testing-matrix.md`. Simulators/emulators are explicitly excluded —
neither exposes an NFC radio, and the AVD has no `hw.nfc` with no tag-injection API available.

---

## 7. Task 6 — Security validation

| # | Check | Status | Evidence |
| --- | --- | --- | --- |
| SEC-1 | Are custom MIME NDEF payloads supported? | **PASS** (Android static) | `NdefRecord.createMime(String,byte[])` since **API 16**; `toMimeType()` since 16 — both ≤ minSdk 23. iOS: foreground NDEF read is record-format agnostic `[DOCUMENTED in 02]`; physical confirmation `NOT RUN` |
| SEC-2 | Does reader mode avoid exported intent handling? | **PASS** | `enableReaderMode` binds a live `Activity` callback — no manifest entry, no `PendingIntent`, no `intent-filter`. Verified: **zero** NFC intent filters and **no** NFC exported component in any manifest |
| SEC-3 | Can arbitrary NDEF content trigger unsafe actions? | **PASS (static) / NOT RUN (runtime)** | Static: **no NFC code exists** in the repository, so no path exists today. Runtime: allowlist-before-action + fail-closed parsing must be proven in H-12, A-12, A-14 (`NOT RUN`) |
| SEC-4 | Is UID being treated as authentication? | **PASS** | No NFC code exists; design `13-D4` explicitly demotes UID to a non-secret re-registration hint. Runtime enforcement `NOT RUN` |
| SEC-5 | Can tag payloads be cloned? | **PASS (finding: yes)** | Documented in `05`/`06` — any writable tag is byte-copyable; magic-UID cards reproduce UIDs. **Accepted by design**: impact is tiered (Hardcore/Emergency Pass always confirm) rather than cryptographically prevented. Control clone test H-15 `NOT RUN` |
| SEC-6 | Does local registration remain secure? | **PASS (static) / NOT RUN (runtime)** | Static: `allowBackup="false"`, no `INTERNET` permission, no exported NFC surface → token cannot leave the device via these routes. Runtime (registry integrity, log hygiene) `NOT RUN` |
| SEC-7 | Does the NFC path bypass the iOS PIN/confirmation funnel? | **NOT RUN** | Design mandates a shared funnel (`13-D8`); requires implementation + case X-10 |
| SEC-8 | Foreground-only guarantee holds (no background dispatch)? | **PASS (by construction)** | Reader mode disables on background; no manifest dispatch surface; iOS sessions invalidate on backgrounding. Physical confirmation `NOT RUN` (I-03, A-04) |

---

## 8. Consistency with the research

No research conclusion is **overturned** by Phase 0. Two corrections and one environment
qualification are recorded:

- **INC-2** — `ignore()` lives on `NfcAdapter`, not `Tag` (API level 24 confirmed).
- **INC-1** — adding `FlintSessionSource.nfc` is a documented **wire-format** change, not a trivial
  enum case.
- **INC-3/INC-4** — the roadmap and `AGENTS.md` device guardrails assume a **macOS/T3 host**; this
  validation ran on Windows, which is why all execution items are `BLOCKED` or `NOT RUN`.

The architecture recommendation (C1) is **unchanged** and remains supported.
