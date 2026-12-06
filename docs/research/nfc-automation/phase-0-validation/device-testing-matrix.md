# Device testing matrix — Phase 0

**Status: NOT RUN — no physical device is reachable from this environment.**
**Date:** 2026-11-14

---

## 0. Environment inventory (verified this session)

| Asset | Present? | Evidence | Usable for NFC? |
| --- | --- | --- | --- |
| macOS / Xcode | **No** | `win32`; `xcodebuild`/`xcrun`/`swift` not found | No |
| iPhone (USB) | **No** | `Get-PnpDevice` → no Apple/iPhone device | No |
| iOS simulator | n/a | not available on this host | **No — simulators have no NFC radio** |
| Android SDK | Yes | `%ANDROID_HOME%` = `…\AppData\Local\Android\Sdk`; `platforms/android-35`, `android-36` | — |
| `adb` | Yes | `platform-tools\adb.exe` (not on PATH) | — |
| Android emulator image | Yes | `system-images\android-36\google_apis_playstore\x86_64` | **No — AVD has no `hw.nfc`; no tag-injection API** |
| AVD `flint-windows-local` | Yes | pixel_6 / x86_64 / android-36 | **No NFC** |
| `adb devices` attached | **None** | empty listing | No |
| Windows NFC reader (PC) | **No** | `Get-PnpDevice` → no NFC-class device | No |
| `make` | **No** | not found | Blocks all `Makefile` gates |
| JDK | 17.0.17 only | repo tooling expects **JDK 21** | Blocks Gradle |

**Conclusion: every device case below is `NOT RUN`. No simulator or emulator substitute is
acceptable for NFC — neither exposes a radio.**

---

## 1. iOS matrix (physical devices required)

**Feature precondition:** iPhone XS or later (A12+) — this is also Apple's floor for *background*
tag reading (`02`). Foreground `NFCTagReaderSession` works from iPhone 7 onward, but the supported
fleet should be declared as **iPhone XS+** to keep one honest story.

| # | Device | OS | State under test | Expected (design `13-D10`) | Status |
| --- | --- | --- | --- | --- | --- |
| I-01 | iPhone XS / 11 (oldest supported) | latest iOS | Flint **foreground**, in-app scan | Session starts, tag read, rule fires | **NOT RUN** |
| I-02 | iPhone 15/16 (current) | latest iOS | Flint **foreground** | as I-01 | **NOT RUN** |
| I-03 | any | latest | Flint **backgrounded** | Session invalidated → honest "scan again in Flint" state; **no** silent failure | **NOT RUN** |
| I-04 | any | latest | Flint **terminated** (swiped away) | **No v1 path.** App does not launch from a tap; user opens Flint first | **NOT RUN** |
| I-05 | any | latest | Device **locked** | Requires unlock + open Flint; no background delivery | **NOT RUN** |
| I-06 | any | latest | **NFC disabled** (Control Center / Settings) | Feature shows unavailable state, no crash | **NOT RUN** |
| I-07 | any | latest | iPad (supported app target, no radio) | Feature hidden via hardware availability check, not OS version | **NOT RUN** |
| I-08 | iPhone XS+ | iOS 17/18/26 | **Background tag reading** (future path only) | System notification appears; payload delivered only after tapping it; **no UID**; requires universal link — *out of v1 scope, recorded for the A2/A3 open questions* | **NOT RUN** |
| I-09 | any | latest | Entitlement **not yet approved** | Session fails cleanly with an actionable message (not a crash) | **NOT RUN** |
| I-10 | any | latest | `NFCReaderUsageDescription` **missing** | **Crash** — this is the negative control that proves the string is mandatory | **NOT RUN** |
| I-11 | any | latest | VoiceOver on, large text, reduced motion | Scan flow fully announced; non-visual success/failure feedback | **NOT RUN** |
| I-12 | any | latest | Rapid 10 taps in 2 s | One execution; debounce holds; no duplicate session | **NOT RUN** |

---

## 2. Android matrix (physical devices required)

**Feature precondition:** `PackageManager.FEATURE_NFC` present. `minSdk 23`.

| # | Device class | OS | State under test | Expected | Status |
| --- | --- | --- | --- | --- | --- |
| A-01 | Pixel (stock) | Android 15/16 (API 35/36) | NFC **enabled**, app **foreground**, reader mode active | `onTagDiscovered` → NDEF + UID → rule fires | **NOT RUN** |
| A-02 | Pixel (stock) | API 35/36 | NFC **disabled** | `isEnabled()==false` → honest unavailable state | **NOT RUN** |
| A-03 | Pixel (stock) | API 35/36 | Device **without** NFC (or feature hidden) | `hasSystemFeature(FEATURE_NFC)` false → feature hidden, app installs fine | **NOT RUN** |
| A-04 | Pixel (stock) | API 35/36 | App **backgrounded** | Reader mode auto-disabled → **no** callback; no crash | **NOT RUN** |
| A-05 | Pixel (stock) | API 35/36 | App **terminated** | No launch from tap (no intent filter by design) | **NOT RUN** |
| A-06 | Pixel (stock) | API 35/36 | **Locked** screen | No dispatch (AOSP `NfcDispatcher` returns `DISPATCH_FAIL` when `SCREEN_STATE_ON_LOCKED`) | **NOT RUN** |
| A-07 | Samsung (One UI) | Android 14–16 | Locked / screen-off | **OEM variance** — may behave differently from AOSP; record actual behavior (open question A4) | **NOT RUN** |
| A-08 | Xiaomi / Oppo / Vivo | Android 14–16 | Locked / screen-off / vendor NFC toggle | **OEM variance** — record | **NOT RUN** |
| A-09 | Low-end API 23–25 device **with NFC** | Android 6–7 | Reader mode + `ignore()` guard | `ignore()` must **not** be called (API 24 guard); debounce falls back to app-side gate | **NOT RUN** |
| A-10 | Pixel (stock) | API 36 | Rapid 10 taps in 2 s | Debounce holds; one execution | **NOT RUN** |
| A-11 | Pixel (stock) | API 36 | Two different stickers back-to-back | Distinct tokens, no cross-association | **NOT RUN** |
| A-12 | Pixel (stock) | API 36 | Unregistered sticker | Silent no-op | **NOT RUN** |
| A-13 | Pixel (stock) | API 36 | Custom MIME parse | `toMimeType()=="application/x-flint-nfc"`, 19-byte payload decodes | **NOT RUN** |
| A-14 | Pixel (stock) | API 36 | Malformed / oversized / non-Flint NDEF | Fail closed, no crash, no action | **NOT RUN** |
| A-15 | Pixel (stock) | API 36 | TalkBack on, large text | Full announcement, non-visual feedback | **NOT RUN** |
| A-16 | any | API 36 | Battery: 1 h reader-mode session vs baseline | Measure drain; reader mode only active while foreground | **NOT RUN** |

### Emulator (explicitly excluded)

`flint-windows-local` (pixel_6 / x86_64 / android-36) **cannot** run any case above: no `hw.nfc`
in `config.ini`, and the Android emulator provides **no API to present a tag**. Simulator/emulator
results must never be recorded as NFC evidence.

---

## 3. Cross-cutting cases (both platforms)

| ID | Case | Expected | Status |
| --- | --- | --- | --- |
| X-01 | Same sticker on **two devices** | Each device has its own local registry → only the registering device fires (documented limitation, `13` Limitations) | **NOT RUN** |
| X-02 | Sticker **reassigned** to another rule | Local mapping repointed; no tag rewrite needed | **NOT RUN** |
| X-03 | **Deleted rule** still mapped | Tap → honest refusal, never a silent partial execution | **NOT RUN** |
| X-04 | **Disabled rule** still mapped | Tap → no execution | **NOT RUN** |
| X-05 | **No network** (airplane mode) | Fully local — works identically | **NOT RUN** |
| X-06 | **App update** (v1 → v1.1) with existing registry | Registry migrates; schema version respected; unknown version → fail closed | **NOT RUN** |
| X-07 | **App data cleared / reinstall** | Registry gone → stickers become inert; re-registration flow works | **NOT RUN** |
| X-08 | **Cloned sticker** (same token) | Fires the mapped rule — *expected and accepted*; proves possession = capability | **NOT RUN** |
| X-09 | Tag tapped while a **confirmation sheet** is open | No double execution; idempotent | **NOT RUN** |
| X-10 | **Hardcore / Emergency Pass** target via tag | Confirmation required — NFC never bypasses the authorization funnel (threat T7) | **NOT RUN** |

---

## 4. Minimum viable first run

If only two devices can be obtained, run this order to kill the most risk earliest:

1. **I-01** + **A-01** with a single sticker → proves the whole read path on both platforms.
2. **H-05/H-06** (GET_VERSION) → proves the batch is genuine NTAG215.
3. **I-09/I-10** → proves the entitlement/usage-description failure modes behave honestly.
4. **A-06/A-07** → quantifies the locked-screen OEM variance that constrains all UX copy.

Only after these four are `PASS` is Phase 1 implementation safe to start.
