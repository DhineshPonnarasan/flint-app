# Android physical validation results — Phase 0

**Track:** Android hardware validation for architecture C1
**Date:** 2026-11-14 · **Host:** Windows 10/11 · **Branch:** `feat/streaks-experience` @ `491afca` (untouched)
**Canonical plans followed:** `android-isolated-reader-test-plan.md` (AR-*), `ntag215-get-version-and-ndef-procedure.md` (V-*)

---

## ⛔ HEADLINE

**No physical Android device was available. No NTAG215 sticker could be read. All hardware tests are
`BLOCKED`. Nothing in this document is a fabricated result.**

The only target attached to this machine is an **Android emulator** that has **no NFC hardware and
no NFC service**. The canonical plan explicitly forbids using it as NFC evidence
(`android-isolated-reader-test-plan.md` §1). Results below therefore record *why* each test could
not run, plus one environment test the emulator legitimately proves.

---

## 1. Environment report (Task 2)

| Item | Value | Evidence |
| --- | --- | --- |
| Android SDK root | `C:\Users\diino\AppData\Local\Android\Sdk` | `$env:ANDROID_HOME` |
| Installed platforms | **android-35, android-36** | `Get-ChildItem $ANDROID_HOME\platforms` |
| Build-tools | **34.0.0, 35.0.0, 36.0.0, 36.1.0** | directory listing |
| `adb` | **available** | `$ANDROID_HOME\platform-tools\adb.exe` (not on PATH) |
| Connected devices | **`emulator-5554`** — *emulator only* | `adb devices -l` |
| Device model | **`sdk_gphone64_x86_64`** | `getprop ro.product.model` |
| Android version | **16 (SDK 36)** | `getprop ro.build.version.release` / `.sdk` |
| Is it emulated? | **YES — `ro.kernel.qemu = 1`** | `getprop ro.kernel.qemu` |
| **NFC hardware** | **ABSENT** | see §2 |
| JDK | **17.0.17** (Microsoft OpenJDK) | `java -version` |
| `gradle` on PATH | not installed | `Get-Command gradle` |
| Gradle cache | present (9.8.2) | `~/.gradle/caches` |
| `make` | not installed | `Get-Command make` |
| Windows NFC reader (PC) | **none** | `Get-PnpDevice` → no NFC-class device |
| Physical phone over USB | **none** | `Get-PnpDevice` → no Android/ADB device |

### 1.1 Environment readiness verdict

**NOT READY for physical validation.** Required and missing: **one physical Android phone with NFC
and USB debugging enabled**, plus **the stickers in hand**.

---

## 2. NFC capability of the only attached target (definitive negative)

| Check | Command | Observed output |
| --- | --- | --- |
| Emulator identity | `adb shell getprop ro.kernel.qemu` | **`1`** (emulator) |
| Model | `adb shell getprop ro.product.model` | `sdk_gphone64_x86_64` |
| NFC system feature | `adb shell pm list features \| grep android.hardware.nfc` | **no match → feature absent** |
| NFC system service | `adb shell dumpsys nfc` | **`Can't find service: nfc`** |
| NFC setting | `adb shell settings get secure nfc_enabled` | `null` |
| AVD config | `~/.android/avd/flint-windows-local.avd/config.ini` | **`hw.nfc` not set** |
| NFC packages (installed but inactive) | `adb shell pm list packages \| grep nfc` | `com.google.android.nfc`, `com.android.nfc` |

**Interpretation (evidence, not inference):** with **no `android.hardware.nfc` feature** and **no
`nfc` system service**, `NfcAdapter.getDefaultAdapter()` returns **`null`** on this target, and no
tag can ever be presented. The NFC packages are installed but the service is not running because
the hardware capability is absent.

**This means the emulator is a valid test of one thing only: a device that has no NFC at all.**
It is invalid for every radio test.

---

## 3. Task 4 — GET_VERSION (V-01 … V-05)

**Status: BLOCKED — no NFC reader, no sticker contact possible.**

| ID | Test | Status | Reason |
| --- | --- | --- | --- |
| V-01 | `GET_VERSION` on sticker #1 → expect `00 04 04 02 01 00 11 03` | **BLOCKED** | No physical NFC device on this host |
| V-02 | `GET_VERSION` on stickers #2, #3 (batch sample) | **BLOCKED** | same |
| V-03 | Record batch label + device + tool version | **BLOCKED** | no device session to record |
| V-04 | Stop if byte 6 ≠ `0x11` | **BLOCKED** | precondition not reachable |
| V-05 | UID readable (7 bytes, first `04h`) | **BLOCKED** | same |

**Raw responses captured: none. No sticker was read.** The batch remains **unverified**; the
`0x11` storage-byte claim is still datasheet-derived only.

> **Do not treat the stickers as confirmed NTAG215 until V-01/V-02 run on a real phone.**

---

## 4. Task 5 — NDEF validation (V-06 … V-12)

**Status: BLOCKED.**

| ID | Test | Status | Reason |
| --- | --- | --- | --- |
| V-06 | Write 19-byte `application/x-flint-nfc` payload | **BLOCKED** | no tag/device |
| V-07 | Read back, byte-identical | **BLOCKED** | same |
| V-08 | 10 × round trip | **BLOCKED** | same |
| V-09 | Cross-platform (Android ↔ iOS) | **BLOCKED** | no Android device *and* no iOS device |
| V-10 | CC/NDEF capacity check (496 B area) | **BLOCKED** | same |
| V-11 | 100 write-cycle spot check | **BLOCKED** | same |
| V-12 | Foreign-tag control | **BLOCKED** | same |

**No tag was written. No tag was locked.** (Locking is irreversible; it was never attempted.)

> **The production payload is NOT finalized** — per `13-D5` and this task's instruction, it may only
> be frozen after the cross-platform round trip (V-09) passes.

---

## 5. Task 6 — Reader mode (AR-01 … AR-16)

**Status: BLOCKED, except AR-03 which the platform half of is genuinely proven.**

| ID | Test | Status | Observation / reason |
| --- | --- | --- | --- |
| AR-01 | `getDefaultAdapter` non-null on NFC device | **BLOCKED** | No NFC device. *(On the emulator the adapter would be null — see §2.)* |
| AR-02 | NFC disabled → adapter non-null, `isEnabled()==false` | **BLOCKED** | Emulator has no NFC at all, so "disabled" cannot be distinguished from "absent". Not a valid AR-02 run. |
| **AR-03** | **Device without NFC → feature absent** | **PASS** *(platform half only)* | `pm list features` has **no** `android.hardware.nfc`; `dumpsys nfc` → `Can't find service: nfc`. The *app-level* half ("feature hidden in UI") is **NOT RUN** — it needs a Flint build, which Phase 0 forbids. |
| AR-04 | Foreground tag discovery | **BLOCKED** | no tag |
| AR-05 | UID shape (7 bytes, `04…`) | **BLOCKED** | no tag |
| AR-06 | NDEF read with `SKIP_NDEF_CHECK` | **BLOCKED** | no tag |
| AR-07 | NDEF read without flag | **BLOCKED** | no tag |
| AR-08 | Lifecycle clean (foreground→home→return) | **BLOCKED** | requires tag callback to be meaningful |
| AR-09 | Rapid taps / debounce evidence | **BLOCKED** | no tag |
| AR-10 | Tag removed mid-read (`TagLostException`) | **BLOCKED** | no tag |
| AR-11 | API 23–25 `ignore()` guard | **BLOCKED** | no API 23–25 device available |
| AR-12 | Backgrounded → no callback | **BLOCKED** | no tag |
| AR-13 | Locked screen → no callback | **BLOCKED** | no tag |
| AR-14 | Custom MIME parse (`application/x-flint-nfc`, 19 B) | **BLOCKED** | no written tag |
| AR-15 | Foreign NDEF does nothing harmful | **BLOCKED** | no tag |
| AR-16 | Two stickers back-to-back | **BLOCKED** | no tags |

### 5.1 Requested measurements

| Measurement | Result |
| --- | --- |
| UID | **not captured** |
| MIME type | **not captured** |
| Payload length | **not captured** |
| Reader callback fired | **never** — no tag could be presented |
| Scan timing | **not measurable** |
| NFC disabled behaviour | **not testable** (no NFC to disable) |
| Foreground behaviour | **not run** |
| Background behaviour | **not run** |
| Locked-device behaviour | **not run** |

**No timing figure, no UID, and no MIME string in this document is invented.**

---

## 6. Task 3 — Isolated harness prepared (not compiled here)

Created **outside** the repository so `android-app` is untouched:

```
C:\Windows\Temp\opencode\nfc-scratch\
├── settings.gradle.kts
├── README.md
└── app\
    ├── build.gradle.kts
    └── src\main\
        ├── AndroidManifest.xml
        └── java\com\flint\nfcphase0\MainActivity.kt
```

The harness implements exactly the required calls — `NfcAdapter`, `enableReaderMode`, `NfcA`
transceive (`0x60`), `Tag.getId()`, `Ndef` read/write, 10× verify — behind three buttons, with
`logcat` tag `NfcPhase0`.

**Not compiled or installed here**, for two honest reasons:

1. No device exists to run it on, so compiling would produce no NFC evidence.
2. A first Gradle build requires downloading the AGP/Kotlin plugins; Phase 0 forbids dependency
   installation, and this host additionally lacks `make` and JDK 21.

Build/run instructions are in the scratch `README.md`.

---

## 7. Reproduction procedure (for whoever has the phone)

```bat
cd C:\Windows\Temp\opencode\nfc-scratch
gradle wrapper --gradle-version 8.11.1
gradlew.bat :app:installDebug
%ANDROID_HOME%\platform-tools\adb.exe shell am start -n com.flint.nfcphase0/.MainActivity
%ANDROID_HOME%\platform-tools\adb.exe logcat -c
%ANDROID_HOME%\platform-tools\adb.exe logcat -s NfcPhase0:I
```

Then: mode 1 → tap sticker #1, #2 (expect `… 11 03`); mode 2 → read; mode 3 → 10× round trip.
Paste the raw `logcat` transcript back into this file. **Do not edit results without a transcript.**

---

## 8. Remaining Android blockers

| ID | Blocker | Severity |
| --- | --- | --- |
| **AB-1** | **No physical Android phone with NFC** — the only attached target is an emulator with no NFC feature and no NFC service | 🔴 Blocks every AR-* and V-* test |
| **AB-2** | **Stickers unverified** — `GET_VERSION` never executed | 🔴 Blocks payload freeze |
| **AB-3** | No API 23–25 device with NFC for the `ignore()` guard (AR-11) | 🟡 Can be waived with documented risk |
| **AB-4** | No OEM device (Samsung/Xiaomi/Oppo) for locked-screen variance (A-06…A-08) | 🟡 Can defer to Phase 5 |
| **AB-5** | JDK 21 + `make` missing on this host → cannot run Flint's own Gradle gates | 🟡 Environment only |
| **AB-6** | Scratch harness uncompiled (no device, no dependency install permitted) | 🟢 Low — source is complete and self-contained |

---

## 9. What Developer A must finish on iOS (Task 8.6)

Per `ios-entitlement-execution-checklist.md`:

1. **A2.1** On macOS: `make ios-gen` → Signing & Capabilities → confirm *Near Field Communication Tag Reading* is selectable for `com.flint.peakfocus`.
2. **A2.2** Record the exact `com.apple.developer.nfc.readersession.formats` array — this resolves open question **U3** (`TAG` vs `NDEF`).
3. **A2.4/A2.5** Confirm the portal App ID shows the capability and the provisioning profile regenerated.
4. **A3.1** Add `NFCReaderUsageDescription` **via `project.yml`** `info.properties` — never by editing the generated plist.
5. **A3.3** Physical iPhone XS+ foreground read spike **in a scratch target** (not `flint-app`): capture UID + NDEF.
6. **A3.4** Negative control — build without the usage string and confirm the app terminates on first scan.
7. If the capability is **not** selectable: submit the entitlement request (A4.1–A4.3), record status, and leave iOS `BLOCKED`. **No turnaround is predicted.**
8. Provide **MVE-3** (capability + formats array) and **MVE-4** (physical read transcript or a written waiver) to close the iOS side.

**iOS is independent of the Android blocker** — Developer A can proceed in parallel today.

---

## 10. Have the Android MVE requirements been satisfied? (Task 8.7)

| MVE | Requirement | Android state |
| --- | --- | --- |
| **MVE-1** | `GET_VERSION` byte 6 = `0x11` on ≥2 stickers | ❌ **NOT SATISFIED** — BLOCKED, no reader |
| **MVE-2** | Android `logcat`: UID + MIME + 19-byte payload | ❌ **NOT SATISFIED** — BLOCKED, no device |
| MVE-3 | iOS capability obtainable | n/a (iOS track) |
| MVE-4 | iOS physical read | n/a (iOS track) |
| **MVE-5** | Foreground-only proven | ❌ **NOT SATISFIED** for Android — AR-12/AR-13 BLOCKED |
| **MVE-6** | Wire-format Option A approved | ⏳ awaiting developer sign-off (independent of hardware) |
| **MVE-7** | Decisions B1–B11 signed off | ⏳ awaiting developer sign-off (independent of hardware) |

**Verdict: Android is NOT cleared for Phase 1.** Two of the three Android-relevant minimum-evidence
items (MVE-1, MVE-2) and the Android half of MVE-5 require hardware that is not attached. MVE-6/7 are
paperwork and can be closed without a phone.

---

## 11. Status tally (counted exactly)

**Test IDs in scope: 30** — V-01…V-12 (12), AR-01…AR-16 (16), H-08/H-09 protection (2).

| Status | Count | Which |
| --- | --- | --- |
| **PASS** | **1** | AR-03 — platform half only (`android.hardware.nfc` absent, no `nfc` service). Its app-level half is NOT RUN. |
| **FAIL** | **0** | — |
| **BLOCKED** | **29** | V-01…V-12 (12) · AR-01, AR-02 (2) · AR-04…AR-16 (13) · H-08/H-09 (2) |
| **NOT RUN** | **0 recorded** | Everything unexecutable was recorded as `BLOCKED` **with an explicit reason** rather than left ambiguous. |

Arithmetic: 1 PASS + 29 BLOCKED = 30 IDs. Cross-platform V-09 is counted once, inside V-01…V-12.

**No test was marked PASS without evidence, and no result was inferred from documentation.**

---

## 12. Git / repository integrity

| Check | Result |
| --- | --- |
| Branch | `feat/streaks-experience` (unchanged) |
| HEAD | `491afca` (unchanged) |
| Pre-existing working-tree entries | **44, identical to session start** — streaks work untouched |
| Files created by this task | this document only, inside `docs/research/nfc-automation/phase-0-validation/` |
| Scratch harness | **outside** the repo (`C:\Windows\Temp\opencode\nfc-scratch`) |
| Commits / pushes / resets | **none** |
| Dependencies installed into Flint | **none** |
| Application source / manifests / Gradle | **not modified** |
| Production NFC feature | **not implemented** |
