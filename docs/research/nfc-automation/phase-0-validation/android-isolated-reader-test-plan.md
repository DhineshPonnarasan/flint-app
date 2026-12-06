# Isolated Android NFC reader test plan — Phase 0

**Status: NOT RUN (0 of 16 cases executed)**
**Purpose:** prove the Android reader-mode path works on physical hardware **without touching
`android-app`**.
**Isolation rule:** every step happens in a **scratch project created outside this repository**
(e.g. `C:\Users\diino\Desktop\nfc-scratch\`). No file inside `flint-app` is created, edited or
deleted by this plan. No dependency is added to Flint.

**Environment available (verified):** Android SDK at `%ANDROID_HOME%`, `platform-tools\adb.exe`,
`platforms/android-36`, JDK **17.0.17**, Gradle wrapper 9.8.2 in the repo (**not used** here).
**Not available:** `make`, JDK 21, any attached device at time of writing.

---

## 1. Preconditions

- [ ] Physical Android device with NFC (`PackageManager.FEATURE_NFC`), Android 6.0+ (API 23+)
- [ ] Device connected: `%ANDROID_HOME%\platform-tools\adb.exe devices` → exactly one device listed
- [ ] Developer options + USB debugging enabled
- [ ] **One of our NTAG215 stickers** (see `ntag215-get-version-and-ndef-procedure.md`)
- [ ] Scratch project created **outside** `flint-app`
- [ ] NFC radio enabled on the device

> **The emulator cannot run this plan.** `flint-windows-local` has no `hw.nfc` and the Android
> emulator exposes **no API to present a tag**. Any emulator result is invalid as NFC evidence.

---

## 2. Scratch harness (minimal)

```kotlin
// MainActivity.kt — scratch project only. NOT for android-app.
class MainActivity : AppCompatActivity() {
    private var adapter: NfcAdapter? = null
    private val log = StringBuilder()

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        adapter = NfcAdapter.getDefaultAdapter(this)   // null => no NFC hardware
    }

    override fun onResume() {
        super.onResume()
        val a = adapter ?: return
        // API-24 guard: NfcAdapter.ignore() is @RequiresApi(24); minSdk in Flint is 23
        a.enableReaderMode(this, { tag ->
            val uid = tag.getId().joinToString(":") { "%02x".format(it) }
            val ndef = Ndef.get(tag)                    // Type-2 tag path (NTAG215)
            val msg  = ndef?.ndefMessage
            val rec  = msg?.records?.firstOrNull()
            val mime = rec?.toMimeType()
            val body = rec?.payload
            Log.i("NfcPhase0", "uid=$uid mime=$mime len=${body?.size} body=${body?.toHex()}")
        }, NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK, null)
    }

    override fun onPause() { adapter?.disableReaderMode(this); super.onPause() }
}
```

Manifest additions **in the scratch project only**:

```xml
<uses-permission android:name="android.permission.NFC" />
<uses-feature android:name="android.hardware.nfc" android:required="true" />
```

Commands:

```bat
cd C:\Users\diino\Desktop\nfc-scratch
gradlew.bat installDebug
%ANDROID_HOME%\platform-tools\adb.exe shell am start -n com.example.nfcphase0/.MainActivity
%ANDROID_HOME%\platform-tools\adb.exe logcat -c
%ANDROID_HOME%\platform-tools\adb.exe logcat -s NfcPhase0:D
```

---

## 3. Test cases

| ID | Case | Steps | Expected | Status |
| --- | --- | --- | --- | --- |
| **AR-01** | Adapter present | Launch harness on NFC device | `getDefaultAdapter` non-null; no crash | **NOT RUN** |
| **AR-02** | NFC disabled | Turn NFC off in Settings → relaunch | adapter non-null, `isEnabled()==false`; harness must not crash | **NOT RUN** |
| **AR-03** | No NFC hardware | Run on a device without NFC (or assert `hasSystemFeature`) | `getDefaultAdapter` null / feature false → feature hidden | **NOT RUN** |
| **AR-04** | Foreground tag discovery | Harness foreground → tap sticker | `onTagDiscovered` fires; log line printed | **NOT RUN** |
| **AR-05** | UID shape | Read AR-04 log | 7 bytes, first byte `04` (NXP); stable across 3 reads | **NOT RUN** |
| **AR-06** | NDEF read with `SKIP_NDEF_CHECK` | AR-04 with flag set | `Ndef.get(tag).ndefMessage` non-null; MIME == expected | **NOT RUN** |
| **AR-07** | NDEF read without flag | Remove `SKIP_NDEF_CHECK`, rebuild, tap | NDEF delivered on discovery; same payload as AR-06 | **NOT RUN** |
| **AR-08** | Lifecycle clean | Foreground → tap → `Home` → return → tap | No crash; `disableReaderMode` in `onPause` runs cleanly | **NOT RUN** |
| **AR-09** | Rapid taps (debounce evidence) | 10 taps in 2 s | **10 callbacks observed** → proves app-side debounce is mandatory (control M6) | **NOT RUN** |
| **AR-10** | Tag removed mid-read | Tap and pull away quickly | `TagLostException` handled; no crash | **NOT RUN** |
| **AR-11** | API-23 guard | On an API 23–25 device: confirm `ignore()` is **not** called; app-side time gate used | No `NoSuchMethodError` | **NOT RUN** |
| **AR-12** | Backgrounded app | Tap while harness backgrounded | **No callback** (reader mode disabled in `onPause`) | **NOT RUN** |
| **AR-13** | Locked screen | Lock device, tap sticker | **No launch, no callback** (AOSP `DISPATCH_FAIL`; reader mode inactive) | **NOT RUN** |
| **AR-14** | Custom MIME parse | Tap our written tag | `toMimeType()=="application/x-flint-nfc"`, payload 19 B, version byte `0x01` | **NOT RUN** |
| **AR-15** | Foreign NDEF | Tap an arbitrary tag carrying a URL/text record | Parsed as foreign; harness does nothing harmful; no exception escapes | **NOT RUN** |
| **AR-16** | Two stickers back-to-back | Tap sticker A then B within 1 s | Distinct UIDs, no cross-association | **NOT RUN** |

---

## 4. Evidence required per case

- `logcat` transcript (raw), not a paraphrase
- Device model + Android API level + build fingerprint
- Sticker identifier (UID) so results are traceable to a physical unit
- For negative cases (AR-12/AR-13): a **timestamped log proving absence** of the callback, not
  just "nothing happened"

Record every row as `PASS` / `FAIL` / `BLOCKED` / `NOT RUN` in `phase-0-results.md`.

---

## 5. Exit gate

| Condition | Verdict |
| --- | --- |
| AR-01, AR-04, AR-05, AR-06, AR-14 all PASS on physical hardware | **PASS** → Android reader path proven |
| AR-11 PASS on an API-23 device | **PASS** → debounce guard design confirmed |
| AR-12/AR-13 PASS | **PASS** → foreground-only guarantee confirmed |
| No physical device available | **BLOCKED** |
| Any case FAIL | **FAIL** → investigate before Phase 1 |

**Current status: BLOCKED/NOT RUN — requires one physical Android device + one NTAG215 sticker.**
