# Android reader-mode validation — Phase 0

**Status: PASS (static API sufficiency) — 2 configuration additions required before implementation**
**Environment:** Windows host, Android SDK present at `%ANDROID_HOME%` (`platforms/android-35`,
`platforms/android-36`, `platform-tools/adb.exe`). **No `make`, JDK 17 only (repo expects JDK 21).**
**Method:** static inspection of `android.jar`, the SDK's own `api-versions.xml`, and manifests.
No file was modified; no Gradle build was run.
**Date:** 2026-11-14

---

## 1. Baseline configuration (verified from source)

| Item | Value | Source | Status |
| --- | --- | --- | --- |
| `minSdk` | **23** | `android-app/app/build.gradle.kts:51` | PASS |
| `targetSdk` | **36** | `android-app/app/build.gradle.kts:52` | PASS |
| `compileSdk` (app) | **36** | `android-app/app/build.gradle.kts:47` | PASS |
| `compileSdk` (library modules) | 35 | all `build.gradle.kts` | PASS |
| AGP / Kotlin | 9.5.0 / 2.1.21 | `gradle/libs.versions.toml:4-5` | PASS |
| Gradle wrapper | 9.8.2 | `gradle/wrapper/gradle-wrapper.properties` | PASS |
| `android.permission.NFC` declared | **absent** | `app/src/main/AndroidManifest.xml` | **FAIL (expected — feature not started)** |
| `<uses-feature android.hardware.nfc>` declared | **absent** | same | **FAIL (see §4)** |
| NFC `intent-filter` anywhere | **none** | repo-wide manifest search | **PASS (desired — reader mode needs none)** |

A repo-wide search for `android.nfc`, `NfcAdapter`, `permission.NFC` across `*.{xml,kts,kt}`
returns **zero matches**. The Android NFC surface is entirely greenfield.

---

## 2. API availability — verified against the installed SDK

### 2.1 Classes present in `platforms/android-36/android.jar`

Extracted directly from the JAR (36 entries under `android/nfc/`), the classes our design needs:

```
android/nfc/NfcAdapter.class
android/nfc/NfcAdapter$ReaderCallback.class
android/nfc/Tag.class
android/nfc/NdefMessage.class
android/nfc/NdefRecord.class
android/nfc/NfcManager.class
android/nfc/TagLostException.class
android/nfc/tech/Ndef.class
android/nfc/tech/NdefFormatable.class
android/nfc/tech/NfcA.class
android/nfc/AvailableNfcAntenna.class   (Android 12+)
android/nfc/NfcAntennaInfo.class        (Android 12+)
```

**Status: PASS.** Everything required compiles against `compileSdk 36`.

### 2.2 Method signatures (`javap` against `android.jar`)

```
public void enableReaderMode(android.app.Activity, android.nfc.NfcAdapter$ReaderCallback, int, android.os.Bundle);
public void disableReaderMode(android.app.Activity);
public boolean ignore(android.nfc.Tag, int, android.nfc.NfcAdapter$OnTagRemovedListener, android.os.Handler);
public boolean isEnabled();
public static android.nfc.NfcAdapter getDefaultAdapter(android.content.Context);
public interface android.nfc.NfcAdapter$ReaderCallback { void onTagDiscovered(android.nfc.Tag); }
public final class android.nfc.Tag { public byte[] getId(); public String[] getTechList(); ... }
```

Reader-mode flags confirmed present: `FLAG_READER_NFC_A`, `FLAG_READER_SKIP_NDEF_CHECK`,
`FLAG_READER_NO_PLATFORM_SOUNDS`, `FLAG_READER_DISABLE`, `FLAG_READER_KEEP`.

Dispatch constants also exist (`ACTION_NDEF_DISCOVERED`, `ACTION_TECH_DISCOVERED`,
`ACTION_TAG_DISCOVERED`, `enableForegroundDispatch`) but **C1 does not use them** — see §4.

### 2.3 Authoritative API levels — from the SDK's own `api-versions.xml`

| API | Since | vs `minSdk 23` | Status |
| --- | --- | --- | --- |
| `NfcAdapter.enableReaderMode(...)` | **19** | 23 ≥ 19 | **PASS** |
| `NfcAdapter.disableReaderMode(...)` | **19** | 23 ≥ 19 | **PASS** |
| `NfcAdapter.getDefaultAdapter(Context)` | 10 | OK | **PASS** |
| `NfcAdapter.ignore(Tag, int, OnTagRemovedListener, Handler)` | **24** | **23 < 24** | **FAIL — needs a `Build.VERSION` guard** |
| `Tag.getId()` (class `android.nfc.Tag` since 10) | 10 | OK | **PASS** |
| `NdefRecord.createMime(String, byte[])` | **16** | 23 ≥ 16 | **PASS** |
| `NdefRecord.createExternal(String, String, byte[])` | 16 | OK | PASS (alternative TNF) |
| `NdefRecord.createUri(...)` | 14 | OK | **Not used by design** (`13-D5`: never write URLs) |
| `Ndef.getNdefMessage()` / `isWritable()` / `getMaxSize()` / `makeReadOnly()` / `canMakeReadOnly()` | — | — | present (see `javap`) |

> **Correction to research `03`:** `ignore()` is a method of **`NfcAdapter`**, not of `Tag`.
> The API level claimed there (24) is **confirmed correct**. Debounce on API-23 devices must fall
> back to an app-side time gate.

**Conclusion: the Android APIs are sufficient for C1 with no third-party dependency.**

---

## 3. Reader-mode test plan (isolated, no app changes)

This plan is **prepared only**. It must be executed in a scratch/throwaway project or a
`androidTest` harness — **not** in `android-app` — because Phase 0 forbids modifying the application.

### 3.1 Preconditions

- Physical Android device with NFC (**not** an emulator — see §5).
- `adb` at `%ANDROID_HOME%\platform-tools\adb.exe`.
- Device: developer options + USB debugging enabled.

### 3.2 Minimal isolated harness (scratch project outside the repo)

```kotlin
// Pseudocode — do NOT add to android-app during Phase 0
val adapter = NfcAdapter.getDefaultAdapter(this)
requireNotNull(adapter) { "no NFC hardware" }
if (!adapter.isEnabled) { /* show enable-NFC guidance */ }

override fun onResume() {
    super.onResume()
    adapter.enableReaderMode(this, { tag ->
        val uid = tag.getId().joinToString(" ") { "%02x".format(it) }
        val ndef = Ndef.get(tag)                 // NTAG215 is a Type-2 tag
        val msg  = ndef?.ndefMessage              // null if FLAG_READER_SKIP_NDEF_CHECK
        log("uid=$uid ndef=$msg")
    }, FLAG_READER_NFC_A or FLAG_READER_SKIP_NDEF_CHECK, null)
}
override fun onPause() { adapter.disableReaderMode(this); super.onPause() }
```

### 3.3 Test cases

| ID | Case | Expected | Status |
| --- | --- | --- | --- |
| AR-01 | `getDefaultAdapter` on NFC device | non-null | **NOT RUN** |
| AR-02 | `isEnabled == false` (NFC off) | adapter present, `isEnabled` false → honest unavailable state | **NOT RUN** |
| AR-03 | Device without NFC (`FEATURE_NFC` absent) | `hasSystemFeature(FEATURE_NFC)` false → hide feature | **NOT RUN** |
| AR-04 | Tap NTAG215 while harness foregrounded | `onTagDiscovered` fires; UID hex printed | **NOT RUN** |
| AR-05 | UID matches tag's 7-byte factory UID | matches `04 …` (NXP) per `05` | **NOT RUN** |
| AR-06 | NDEF read with `FLAG_READER_SKIP_NDEF_CHECK` | `Ndef.get(tag).ndefMessage` returns our 19-byte record | **NOT RUN** |
| AR-07 | NDEF read without the flag | OS delivers NDEF on discovery | **NOT RUN** |
| AR-08 | Tap then immediately `onPause` | no crash; `disableReaderMode` clean | **NOT RUN** |
| AR-09 | Rapid 10 taps within 2 s | 10 callbacks observed → app-side debounce required (design control M6) | **NOT RUN** |
| AR-10 | Tag removed mid-read (`TagLostException`) | handled, no crash | **NOT RUN** |
| AR-11 | API-23 device: call `ignore()` | **must not be called** — API 24 guard | **NOT RUN** (needs an API-23 NFC device) |
| AR-12 | Tap while harness backgrounded | `onTagDiscovered` does **not** fire (reader mode disabled leaving foreground) | **NOT RUN** |
| AR-13 | Locked screen + NFC dispatch | no launch (reader mode inactive; AOSP `DISPATCH_FAIL` applies to dispatch) | **NOT RUN** |
| AR-14 | Custom MIME record parse | `NdefRecord.toMimeType() == "application/x-flint-nfc"`; payload == version+token+flags | **NOT RUN** |

### 3.4 Required execution command (for the implementer, on a real device)

```bat
:: from a scratch project directory — NOT from android-app
gradlew.bat :app:installDebug
%ANDROID_HOME%\platform-tools\adb.exe shell am start -n <scratch.package>/.MainActivity
%ANDROID_HOME%\platform-tools\adb.exe logcat -s NfcReaderTest
```

---

## 4. Security-relevant configuration findings

| Check | Finding | Status |
| --- | --- | --- |
| Does reader mode require an exported component? | **No.** `enableReaderMode` binds to a live `Activity` callback; no manifest entry, no `PendingIntent`, no `intent-filter` | **PASS** |
| Does the current manifest expose any NFC dispatch surface? | No NFC intent filters, no `permission.NFC`, no NFC activity | **PASS** |
| Would foreground dispatch reintroduce risk? | Yes — it requires an exported target + a **`FLAG_MUTABLE`** `PendingIntent` on API 31+ (`FLAG_IMMUTABLE` silently breaks delivery) | **PASS (avoided by C1)** |
| Are `ACTION_*_DISCOVERED` handlers present? | None | **PASS** |
| Existing exported components (unchanged by NFC) | `MainActivity` (LAUNCHER), widget receiver (main), plus **debug/androidTest-only** activities | Informational |

**Design consequence:** because C1 uses reader mode with **no manifest changes beyond the
permission**, threats T1 (forged NFC intent), T2 (MIME competition) and T13 (task injection) from
`06-security-threat-model.md` are eliminated *by construction* rather than by validation code.

---

## 5. Why the emulator cannot validate NFC

| Check | Result |
| --- | --- |
| AVD `flint-windows-local` exists | Yes (pixel_6, x86_64, `android-36`, `google_apis_playstore`) |
| `hw.nfc` in `config.ini` | **absent** |
| Android emulator NFC tag injection | **No supported mechanism exists** — the emulator exposes no API to present a physical or virtual tag to `NfcAdapter` |
| `adb devices` during this session | empty (no device/emulator attached) |

**Status: BLOCKED.** Emulator NFC testing is not possible in principle here. All `AR-*` cases
require physical hardware.

---

## 6. Build/test execution status

| Command | Status | Reason |
| --- | --- | --- |
| `make verify-android` | **BLOCKED** | `make` not installed on this host |
| `android-app\gradlew.bat test` | **BLOCKED** | (a) repo requires **JDK 21** tooling; only **JDK 17.0.17** is installed; (b) Gradle would download AGP/Kotlin/plugin artifacts, which Phase 0 forbids (*"do not install dependencies"*) |
| Unit tests | **NOT RUN** | follows from the above |

> No test result is claimed anywhere in this document.

---

## 7. Overall Android assessment

**PASS — the Android platform APIs are sufficient for architecture C1 with zero third-party
dependencies.** Reader mode, NDEF read/write, UID access and MIME record construction are all
present and API-compatible with `minSdk 23`.

Two configuration additions are required **before implementation begins** (both are expected —
the feature does not exist yet):

1. **`<uses-permission android:name="android.permission.NFC" />`** — normal, install-time,
   no runtime prompt, no Play permission declaration.
2. **`<uses-feature android:name="android.hardware.nfc" android:required="false" />`** — so
   NFC-less devices can still install Flint from Play; the feature hides itself at runtime via
   `PackageManager.FEATURE_NFC`.

Plus one code guard: **`NfcAdapter.ignore()` requires API 24** while `minSdk` is 23.
