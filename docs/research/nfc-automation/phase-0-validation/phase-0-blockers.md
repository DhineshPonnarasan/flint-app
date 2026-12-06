# Phase 0 — Blockers and required developer actions

**Date:** 2026-11-14 · **Git state:** unmodified.
**Nothing in Phase 1 may start until the developers explicitly approve these results.**

---

## 1. Blocker summary

| ID | Blocker | Severity | Blocks | Owner |
| --- | --- | --- | --- | --- |
| **B-1** | iOS NFC entitlement availability unknown | 🔴 **Critical — the only true gate** | All iOS work | Apple Account Holder (human) |
| **B-2** | No macOS / Xcode / Apple portal reachable from this host | 🔴 Critical | B-1 resolution | Developer A (macOS host) |
| **B-3** | No physical NFC device of any kind in this environment | 🟠 High | All `NOT RUN` hardware cases | Both developers |
| **B-4** | No NFC-capable sticker verification (`GET_VERSION`) | 🟠 High | Confidence in the whole hardware assumption | Either developer |
| **B-5** | `NFCReaderUsageDescription` not configured (expected — feature not started) | 🟡 Medium | iOS runtime | Developer A |
| **B-6** | Android NFC permission + `uses-feature` not declared (expected) | 🟡 Medium | Android runtime | Developer B |
| **B-7** | `NfcAdapter.ignore()` is API 24 vs `minSdk 23` | 🟡 Medium | Debounce on API 23 devices | Developer B |
| **B-8** | Build toolchain unavailable on this host (`make` missing, JDK 17 vs required 21) | 🟡 Medium | Local verification gates | Environment owner |
| **B-9** | `FlintSessionSource.nfc` is a focus-history **wire-format** change | 🟡 Medium | Phase 1 schema work (both platforms) | Both developers |
| **B-10** | Host ambiguity: `AGENTS.md` guardrails target "this Mac"/T3; this session ran on Windows | 🟡 Medium | Which host runs device validation | Both developers |

---

## 2. Exact actions required

### Developer A — iOS (macOS host with Apple Account Holder access)

| # | Action | Definition of done |
| --- | --- | --- |
| **A1** | On macOS, open `ios-app/project.yml` → run `make ios-gen` → open the generated `Flint.xcodeproj` → target *Flint* → **Signing & Capabilities** → verify **Near Field Communication Tag Reading** is *selectable* for App ID `com.flint.peakfocus` | Capability appears without an error; record the App ID's current capability set |
| **A2** | If selectable: enable it, and record the exact generated `com.apple.developer.nfc.readersession.formats` array (**`TAG`, `NDEF`, or both**) | Value recorded in this directory; provisioning profile regenerates |
| **A3** | If **not** selectable: submit an entitlement request via Certificates, Identifiers & Profiles, following the same pattern already documented for Family Controls in `docs/store/ios/review-notes.md` | Request submitted; status recorded (no turnaround predicted) |
| **A4** | Confirm in Xcode whether `NDEF` remains a valid value (open question **U3** in `02`) | Documented answer — decides whether `NFCNDEFReaderSession` or only `NFCTagReaderSession` is usable |
| **A5** | Add `NFCReaderUsageDescription` via `project.yml` `info.properties` (never hand-edit the `.xcodeproj`) with an accurate, **localized** string | Present in generated Info.plist; e.g. *"Flint reads nearby NFC tags to start a focus session when you tap your Flint sticker."* |
| **A6** | Run a **foreground read spike** on a physical iPhone XS+ using a scratch target (not the app) — `NFCTagReaderSession`, read UID + NDEF from one of our stickers | Transcript showing UID hex + NDEF bytes |

> **A1–A3 cannot be done from this Windows host.** This is blocker **B-2**.

### Developer B — Android (any host with the SDK)

| # | Action | Definition of done |
| --- | --- | --- |
| **B1** | Add `<uses-permission android:name="android.permission.NFC"/>` to `android-app/app/src/main/AndroidManifest.xml` | Merged manifest shows the permission (normal, install-time — no runtime prompt) |
| **B2** | Add `<uses-feature android:name="android.hardware.nfc" android:required="false"/>` | NFC-less devices still install from Play |
| **B3** | In reader-mode code, guard `NfcAdapter.ignore(...)` behind `Build.VERSION.SDK_INT >= 24`; use an app-side time gate as the API-23 fallback | Compiles at `minSdk 23`; no `NoSuchMethodError` on API 23 |
| **B4** | Run the isolated reader-mode plan in `android-reader-validation.md` §3 in a **scratch project** (not `android-app`) on a physical NFC device | Cases AR-01…AR-14 recorded with real results |
| **B5** | Confirm JDK 21 is installed, then `gradlew.bat test` (or `make verify-android` where `make` exists) | Green — recorded honestly, not assumed |

### Both developers

| # | Action | Definition of done |
| --- | --- | --- |
| **C1** | Decide **which host** executes Phase 0 device work (macOS+T3 per `AGENTS.md`, or this Windows host) | Written decision — otherwise INC-4 blocks procedures |
| **C2** | Obtain **at least two physical NFC devices** (one iPhone XS+, one Android with NFC) | Devices identified by model + OS |
| **C3** | Execute `ntag215-hardware-test-procedure.md` starting with **H-05/H-06 (GET_VERSION)** | `11h` confirmed on ≥3 stickers, or halt and reopen `05` |
| **C4** | Treat `FlintSessionSource.nfc` as a **wire-format** change: update `docs/architecture/focus-history.md:39` and keep Android history readers in parity | Both platforms accept the new source name; old records still parse |
| **C5** | Run `device-testing-matrix.md` minimum set (I-01, A-01, I-09/I-10, A-06/A-07) | Four PASS results recorded |

---

## 3. What is *not* a blocker

These are frequently mistaken for blockers; they are already settled:

- **Android API sufficiency** — PASS, verified against `android.jar` + `api-versions.xml`.
- **Core NFC availability at iOS 16.0** — PASS.
- **Third-party dependency need** — none on either platform.
- **Offline behaviour** — no network path exists by design (no `INTERNET` permission).
- **Emulator/simulator NFC** — impossible in principle; not a gap to close.
- **"Backend unavailable" / account / logout edge cases** — moot (local-first, no accounts).
- **NTAG215 capacity** — 19 B payload vs ~491 B max; >25× headroom.

---

## 4. Go / no-go recommendation

| Gate | Condition | State today |
| --- | --- | --- |
| **GO to Phase 1 (Android)** | A1 is independent of Android; B1–B3 are trivial config; B4 needs one physical Android device | 🟡 **Conditional GO** — proceed with B1–B3 and the scratch harness; do **not** merge until B4 passes |
| **GO to Phase 1 (iOS)** | A1–A4 resolved **and** A6 passes on hardware | 🔴 **NO-GO** until B-1/B-2 clear |
| **GO to Phase 1 (shared core: codec/registry/resolver)** | Payload format and wire-name change agreed (C4) | 🟡 **Conditional GO** — unit-testable with no hardware, but freeze the payload only after H-04 round-trip passes |
| **GO to Phase 1 (overall)** | All of the above | 🔴 **HOLD — awaiting explicit developer approval of Phase 0** |

**Recommendation:** start with **Developer A action A1** (it is the only irreversible unknown) and
**Developer B actions B1–B3 + C3** (cheap, parallel, and it de-risks the hardware assumption).
Phase 1 implementation must not begin until these results are explicitly approved.
