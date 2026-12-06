# 03 — Android NFC research: sticker tap → focus trigger

> **Status:** Research only. No application source, manifest, Gradle or config file was modified.
> **Author:** Agent 3 (Android NFC specialist), multi-agent NFC research effort.
> **Date:** 2026-11-14.
> **Repo baseline:** `android-app/` — `applicationId com.flint.peakfocus`, single Activity
> (`MainActivity`), Jetpack Compose, no Hilt/Koin, `minSdk 23`, `targetSdk 36`, `compileSdk 36`
> (`android-app/app/build.gradle.kts`). No NFC code exists in the repo today
> (`grep -i nfc android-app/**/*.kt` → no matches).
> **Question:** can a "hold the phone near a sticker to start a focus session" flow be built on
> Android, with what guarantees, and at what cost?

---

## 0. Bottom line

1. **Nothing about NFC tag reading is permission-hard.** `android.permission.NFC` is a **normal**
   (install-time) permission — no runtime dialog, no Play Console permission declaration.
   **[DOCUMENTED]** [S9]
2. **A third-party app cannot scan tags in the background.** Reader mode is torn down by the NFC
   service the moment the app's UID leaves the foreground, and tag polling in AOSP only runs while
   the screen is **on and unlocked**. **[DOCUMENTED, AOSP implementation]** [S18], consistent with
   the guide's "looking for NFC tags when the screen is unlocked". [S2]
3. **Two different mechanisms, two different jobs.**
   *Reader mode* (`enableReaderMode`) = most reliable while a scan UI is visible, but only while
   that Activity is resumed, and it turns **off card emulation** (tap-to-pay) for the whole device
   while active. **[DOCUMENTED]** [S4]
   *Manifest intent filters* = the only way to receive a tag when Flint is backgrounded or dead,
   but they lose to another app's foreground dispatch, to an AAR, and to the user (Android 16 can
   mute Flint's tag intents). **[DOCUMENTED]** [S2][S3][S4]
4. **`ACTION_NDEF_DISCOVERED` is the right filter and needs a precise `<data>` matcher.** A broad
   `TAG_DISCOVERED` (or `*/*`) filter invites the activity chooser on every tag and is
   deprecated in Android 17. **[DOCUMENTED]** [S2][S4]
5. **Do not put an `https://` URL on the sticker.** Since Android 16, a tag carrying an
   `http(s)` link is dispatched as `ACTION_VIEW`, not `ACTION_NDEF_DISCOVERED`; from Android 17 it
   becomes an "open link" notification requiring an extra user tap. **[DOCUMENTED]** [S2]
6. **The tag UID is an identifier, not an authenticator.** `Tag.getId()` may be stable, random per
   detection (RID), or zero-length, and it is not secret. A UID-only check is trivially defeated by
   a cloneable sticker. **[DOCUMENTED for RID/zero-length]** [S5]; cloning is **[OBSERVED/COMMUNITY]**.
7. **`minSdk 23` costs exactly one API guard:** `NfcAdapter.ignore(Tag, int, …)` is API 24.
   Everything else in the recommended design is API 19–23. **[DOCUMENTED]** [S4][S8-api]
8. **Biggest unresolved uncertainty:** no official statement pins down OEM differences (wallet
   pre-emption, vendor "NFC on/off" toggles, per-OEM activity-start suppression). Nothing here was
   verified on a physical NFC device in this session.

---

## 1. Evidence and method

Every claim below carries a label and a source key:

| Label | Meaning |
| --- | --- |
| **[DOCUMENTED]** | Stated by official Android/Google Play documentation, or by the API reference/javadoc shipped with the platform. |
| **[DOCUMENTED, AOSP]** | Not a public API contract, but the actual behaviour of the Android Open Source Project implementation. Treat as strong evidence, not a promise: OEM forks may differ. |
| **[OBSERVED/COMMUNITY]** | Widely reported field behaviour, community tooling, or reasoned inference from platform mechanics. Not backed by an official statement. |
| **[UNCERTAIN]** | Could not be verified from any authoritative source in this session. Flagged rather than guessed. |

**What was actually verified in this session**

* Official guide pages were fetched on 2026-11-14 (pages carry "Last updated 2026-10-23"):
  NFC overview, NFC basics, Advanced NFC, App Links verification, background activity launches.
* API reference pages were fetched for `NfcAdapter`, `Tag`, `Ndef`, `NdefRecord`, `PendingIntent`,
  `Manifest.permission`.
* **API levels were cross-checked against the local SDK**, not from memory:
  `%LOCALAPPDATA%\Android\Sdk\platforms\android-36\data\api-versions.xml` (authoritative
  `since=` / `deprecated=` / `removed=` attributes) and the `android-36` framework sources at
  `%LOCALAPPDATA%\Android\Sdk\sources\android-36\android\nfc\*.java`. [S17]
* Platform dispatch/lock-screen behaviour was read from AOSP `packages/apps/Nfc`
  (`android15-release`): `NfcDispatcher.java`, `NfcService.java`, `ScreenStateHelper.java`. [S18]

**What was NOT verified**

* No physical NFC tag, phone or NFC-capable emulator image was used. Every timing, reliability and
  battery statement below is documentation- or source-derived, never measured here.
* The Android emulator (`flint-test`, `android-35;google_apis;arm64-v8a`) is **not** an NFC test
  target: it has no NFC controller and no tag injection path reachable from the app.
* OEM behaviour claims are explicitly labelled community-level.

---

## 2. API surface and minimum levels

All `since` values below are from `api-versions.xml` in the local `android-36` SDK [S17], and match
the reference pages [S4].

| API | Since | Notes for Flint (`minSdk 23`) |
| --- | --- | --- |
| `NfcAdapter.getDefaultAdapter(Context)` | 10 | Returns **`null`** when the device has no NFC adapter. Use this as the availability check. **[DOCUMENTED]** [S4] |
| `NfcAdapter.getDefaultAdapter()` (no-arg) | 9, deprecated 10, **removed 16** | Not public API any more. Do not reference it. **[DOCUMENTED]** [S4][S17] |
| `NfcManager.getDefaultAdapter()` | 10 | Equivalent route via `getSystemService(Context.NFC_SERVICE)`. Same `null` semantics. **[DOCUMENTED]** [S4] |
| `NfcAdapter.isEnabled()` | 1 | True only if the adapter has *any* feature enabled; `false` guarantees the radio will not emit/respond. **[DOCUMENTED]** [S4] |
| `ACTION_ADAPTER_STATE_CHANGED` + `EXTRA_ADAPTER_STATE` | 18 | Runtime observation of the user toggling NFC (states `STATE_OFF/TURNING_ON/ON/TURNING_OFF`). **[DOCUMENTED]** [S4] |
| `enableForegroundDispatch(Activity, PendingIntent, IntentFilter[], String[][])` | 10 | Must be called on the main thread while the Activity is resumed. **[DOCUMENTED]** [S3][S4] |
| `disableForegroundDispatch(Activity)` | 10 | Must complete before `onPause()` returns. **[DOCUMENTED]** [S3][S4] |
| `enableReaderMode(Activity, ReaderCallback, int flags, Bundle)` | 19 | **No `minSdk` guard needed.** **[DOCUMENTED]** [S4][S17] |
| `disableReaderMode(Activity)` | 19 | — |
| `FLAG_READER_NFC_A / _B / _F / _V / _BARCODE` | 19 | Poll-technology mask, `0x1/0x2/0x4/0x8/0x10`. **[DOCUMENTED]** [S4] |
| `FLAG_READER_SKIP_NDEF_CHECK` | 19 | `0x80`. Skips the platform NDEF probe. **[DOCUMENTED]** [S4] |
| `FLAG_READER_NO_PLATFORM_SOUNDS` | 19 | `0x100`. Suppresses the system tag beep. **[DOCUMENTED]** [S4] |
| `EXTRA_READER_PRESENCE_CHECK_DELAY` | 19 | Presence-check delay used to detect tag removal. **[DOCUMENTED]** [S4] |
| `NfcAdapter.ignore(Tag, int debounceMs, OnTagRemovedListener, Handler)` | **24** | Needs `Build.VERSION.SDK_INT >= 24`. The platform's own debounce primitive. **[DOCUMENTED]** [S4][S17] |
| `NfcAdapter.getNfcAntennaInfo()` | 34 | Antenna position(s), for a "tap here" hint. **[DOCUMENTED]** [S4][S20] |
| `NfcAdapter.setDiscoveryTechnology(…)` | 35 | Reader/listen tech selection; throws if combined with reader mode. **[DOCUMENTED]** [S4][S17] |
| `isTagIntentAppPreferenceSupported()` / `isTagIntentAllowed()` | 36 | Per-app "may receive NFC tag intents" user setting. **[DOCUMENTED]** [S4][S17] |
| `ACTION_CHANGE_TAG_INTENT_PREFERENCE` | 36 | Settings screen deep link for that user setting. **[DOCUMENTED]** [S4] |
| `Tag`, `Tag.getId()`, `Tag.getTechList()` | 10 | `Tag` is immutable-at-discovery; a new `Tag` is created on every detection. **[DOCUMENTED]** [S5] |

**`minSdk 23` summary:** the whole reader-mode + manifest-filter design is available at 23. Only
`ignore()` (24), antenna info (34) and the tag-intent-preference introspection (36) need guards.

---

## 3. The two receive paths, and which one Flint wants

### 3.1 Reader mode — `enableReaderMode` / `ReaderCallback`

*Signature:* `enableReaderMode(Activity, ReaderCallback, int flags, Bundle extras)`. **[DOCUMENTED]** [S4]

* **Delivery is a callback, not an Intent.** `ReaderCallback.onTagDiscovered(Tag)` is invoked
  directly. **[DOCUMENTED]** [S4]
* **Thread:** the callback arrives through `IAppCallback.Stub.onTagDiscovered` — a **Binder
  thread**, not the main thread. Any Compose state write must be marshalled to the main
  dispatcher. **[DOCUMENTED, AOSP]** [S18]; the public javadoc does **not** state the thread, which
  is why it is easy to get wrong.
* **Resumed-Activity only.** The platform stores the reader-mode request per Activity and applies
  it on `onActivityResumed`, clears it on `onActivityPaused`, and — independently — the NFC service
  **resets reader-mode params when the app's UID goes to background** (`onUidToBackground` →
  `resetReaderModeParams()`). **[DOCUMENTED, AOSP]** [S18]
* **Silent no-ops.** `NfcService.setReaderMode` returns without error when the caller is not in the
  foreground, or when NFC is disabled. **Do not rely on an exception to detect failure.**
  **[DOCUMENTED, AOSP]** [S18]
* **Creates a device-wide mode change.** While reader mode is active the controller "will only act
  as an NFC tag reader/writer, thus disabling any peer-to-peer (Android Beam) and card-emulation
  modes of the NFC adapter on this device." **Consequence: tap-to-pay stops working while a scan
  screen is open.** **[DOCUMENTED]** [S4]
* **`FLAG_READER_SKIP_NDEF_CHECK` semantics:** the platform does not probe the tag for NDEF, which
  also means the `Ndef` technology is **not enumerated** and NDEF-based dispatch is inert for that
  tag. Cheaper and faster, but then you must parse bytes yourself. **[DOCUMENTED]** [S4]
* **`FLAG_READER_NFC_A | FLAG_READER_SKIP_NDEF_CHECK`** is the combination the docs recommend
  specifically "for interacting with tags that are emulated on another Android device using
  host-based card emulation" — i.e. peer-phone emulation, not the normal sticker case.
  **[DOCUMENTED]** [S4]
* **Locked/off screen:** reader mode's poll flags are only applied when
  `screenState >= SCREEN_STATE_ON_UNLOCKED`; locked or screen-off states produce no polling.
  **[DOCUMENTED, AOSP]** [S18]

### 3.2 Foreground dispatch — `enableForegroundDispatch` + `PendingIntent`

*Signature:* `enableForegroundDispatch(Activity, PendingIntent, IntentFilter[] filters, String[][] techLists)`.
**[DOCUMENTED]** [S3][S4]

* **Priority:** a resumed Activity that called this outranks every manifest filter, including an
  AAR ("Android application records do not overrule applications that have called
  `enableForegroundDispatch`"). **[DOCUMENTED]** [S19]
* **Filters vs tech lists.** `filters` match `ACTION_NDEF_DISCOVERED` and `ACTION_TAG_DISCOVERED`;
  `ACTION_TECH_DISCOVERED` matching is done through `techLists` (outer array = OR, inner = AND).
  Passing **both `null`** is a wildcard that routes *every* tag to the Activity as
  `ACTION_TAG_DISCOVERED`. **[DOCUMENTED]** [S4]
* **Lifecycle contract:** enable in `onResume`, disable before `onPause` completes, receive in
  `onNewIntent`. **[DOCUMENTED]** [S3]
* **Failure mode reality check:** javadoc says `IllegalStateException` when the Activity is not in
  the foreground, but AOSP just logs `"setForegroundDispatch: Caller not in foreground."` and
  returns. Treat "no exception" as meaningless; only call it from `onResume`.
  **[DOCUMENTED, AOSP]** [S18]
* **Requires `android.permission.NFC`.** **[DOCUMENTED]** [S4]

### 3.3 Comparison

| Dimension | Reader mode | Foreground dispatch |
| --- | --- | --- |
| Works while Activity resumed | Yes | Yes |
| Works when app is backgrounded / dead | **No** (platform tears it down) [S18] | **No** (must be resumed) [S3] |
| Competing app can steal the tag | No — the callback wins | No — foreground dispatch is top priority [S19] |
| Activity chooser possible | No | No (you own dispatch) |
| Delivers a `Tag` | Yes | Yes, via `EXTRA_TAG` |
| Kills card emulation / tap-to-pay | **Yes, device-wide while active** [S4] | No |
| Needs a `PendingIntent` | No | Yes, and it must be **mutable** [S3][S7] |
| Extra per-tag RF work | Avoidable with `SKIP_NDEF_CHECK` [S4] | Platform NDEF probe always runs |
| Callback thread | Binder thread [S18] | Main thread (`onNewIntent`) |
| Minimum API | 19 | 10 |

### 3.4 Recommendation

| Product requirement | Correct mechanism |
| --- | --- |
| "Scan a sticker" screen inside Flint | **Reader mode**, enabled while that screen's Activity is resumed, disabled on pause. |
| "Tap a sticker anywhere and Flint opens / starts a session" | **Manifest `ACTION_NDEF_DISCOVERED` filter** on `MainActivity` (+ `singleTop`/`onNewIntent`). |
| "Always-on background listener" | **Not possible.** No third-party API exists for it. Do not design around it. |

Reader mode is the more *reliable* in-app path because it removes the resolution step entirely: no
chooser, no other app's filters, no AAR override. It is also the more *intrusive* path because it
disables card emulation. The right compromise is to scope reader mode to the scan surface's
lifecycle, not to the app's.

---

## 4. Manifest intent dispatch

### 4.1 Priority order

Android performs a **four-stage dispatch**, stopping at the first stage that resolves:

1. **Foreground dispatch** — the resumed Activity that called `enableForegroundDispatch`.
2. **NDEF data dispatch** — `ACTION_NDEF_DISCOVERED`, only if the first record's TNF/type maps to a
   URI, SmartPoster or MIME type.
3. **Tag technology dispatch** — `ACTION_TECH_DISCOVERED`, matched against the activity's
   `tech-list` XML, or used directly when the NDEF data cannot be mapped.
4. **Fall-back** — `ACTION_TAG_DISCOVERED`.

Within any single stage, if **more than one** activity matches, the **activity chooser** is shown.
**(both) [DOCUMENTED]** [S5][S2]

### 4.2 Intent-filter XML requirements

`ACTION_NDEF_DISCOVERED` — match the exact payload type, and always include `DEFAULT`:

```xml
<activity android:name=".MainActivity" android:exported="true">
    <intent-filter>
        <action android:name="android.nfc.action.NDEF_DISCOVERED" />
        <category android:name="android.intent.category.DEFAULT" />
        <!-- MIME route -->
        <data android:mimeType="application/vnd.flint.peakfocus.sticker" />
        <!-- or URI route: scheme + host (+ optional pathPrefix) -->
        <!-- <data android:scheme="flint" android:host="sticker" /> -->
    </intent-filter>
</activity>
```

**[DOCUMENTED]** — the examples and `<data>` forms are given in the guide. [S2]

`ACTION_TECH_DISCOVERED` — needs a `meta-data` pointer **and** a `res/xml` tech-list file:

```xml
<activity android:name=".MainActivity" android:exported="true">
    <intent-filter>
        <action android:name="android.nfc.action.TECH_DISCOVERED" />
    </intent-filter>
    <meta-data android:name="android.nfc.action.TECH_DISCOVERED"
               android:resource="@xml/nfc_tech_filter" />
</activity>
```

```xml
<!-- res/xml/nfc_tech_filter.xml -->
<resources xmlns:xliff="urn:oasis:names:tc:xliff:document:1.2">
    <tech-list>
        <tech>android.nfc.tech.NfcA</tech>
        <tech>android.nfc.tech.Ndef</tech>
    </tech-list>
</resources>
```

Semantics: a tag matches if **any** `tech-list` is a **subset** of `Tag.getTechList()` (AND inside a
list, OR between lists). **[DOCUMENTED]** [S2][S4]

`ACTION_TAG_DISCOVERED` — `<action android:name="android.nfc.action.TAG_DISCOVERED" />` only. It is
the lowest-priority catch-all, it is **deprecated starting Android 17 (API 37)**, and it is a poor
choice: a broad filter competes with every other tag app for every tag. **[DOCUMENTED]** [S2]

### 4.3 Intent extras

| Extra | Type | Presence |
| --- | --- | --- |
| `NfcAdapter.EXTRA_TAG` | `Tag` | **Mandatory** on all three discovery intents. **[DOCUMENTED]** [S4] |
| `NfcAdapter.EXTRA_NDEF_MESSAGES` | `NdefMessage[]` | **Mandatory** on `ACTION_NDEF_DISCOVERED`, optional on the other two; when present there is always ≥ 1 element. **[DOCUMENTED]** [S4] |
| `NfcAdapter.EXTRA_ID` | `byte[]` | Optional low-level tag ID. Prefer `tag.getId()`. **[DOCUMENTED]** [S4] |

`EXTRA_NDEF_MESSAGES` is an array "for future compatibility" — read `[0]`, do not assume only one.

### 4.4 Android Application Record (AAR)

`NdefRecord.createApplicationRecord("com.flint.peakfocus")` (API 14) embeds a package hint that
"indicates to other Android devices the package that should be used to handle the entire NDEF
message… the applications contained in those records will be the preferred target for the
`ACTION_NDEF_DISCOVERED` intent, in the order in which they appear". If the package is missing, a
Market link is opened. **It does not overrule foreground dispatch.** **[DOCUMENTED]** [S19]

For Flint's own stickers an AAR is a legitimate way to guarantee delivery and skip the chooser.
It is **not** a security control: any app can write its own package into its own sticker, and an
AAR only *prefers* a package — it does not authenticate the tag.

### 4.5 App Links / `autoVerify` interaction

* App Links verification is enabled by `<intent-filter android:autoVerify="true">` on an `https`
  filter, verified by the system at install on **Android 6.0 (API 23) and higher**. **[DOCUMENTED]** [S12]
* Verification requires a **hosted** `https://<host>/.well-known/assetlinks.json`. Flint has no
  server, and `android-app/app/src/release/AndroidManifest.xml` explicitly strips
  `INTERNET`/`ACCESS_NETWORK_STATE`; the privacy policy states the Android release does not request
  network access. **Therefore App Links cannot be used as the sticker payload route.**
  *(repo fact + [DOCUMENTED] for the verification requirement)* [S12]
* There is **no** NFC-specific domain-verification or `android:nfc_tech_discovery` hosting
  mechanism in the official documentation. The only hosted verification file involved is the App
  Links `assetlinks.json`. Any claim of an NFC-specific hosted verification file should be treated
  as **[UNCERTAIN]** — nothing of the sort was found. [S2][S12]
* Since **Android 16**, an `http(s)` NDEF payload is dispatched as `ACTION_VIEW`, **not**
  `ACTION_NDEF_DISCOVERED`, which is exactly the App Links path — and from **Android 17** the user
  gets an "open link" notification and must tap it. **[DOCUMENTED]** [S2]

### 4.6 Android 16 / 17 dispatch changes worth designing around

| Change | Effect on Flint | Evidence |
| --- | --- | --- |
| Android 16: `http(s)` tag payloads → `ACTION_VIEW` instead of `ACTION_NDEF_DISCOVERED` | An `https://` sticker no longer reaches Flint's NDEF filter; it opens the browser. Use a custom MIME type / non-http scheme / AAR. Whether this is gated on `targetSdk` is **not stated** → **[UNCERTAIN]** on gating. | [S2] **[DOCUMENTED]** behaviour |
| Android 17 (API 37): `ACTION_TAG_DISCOVERED` deprecated | Avoid it now; migrate to NDEF/TECH filters. | [S2] **[DOCUMENTED]** |
| Android 17: activities receiving NFC intents must be protected by `android.permission.DISPATCH_NFC_MESSAGE` when the app targets `> BAKLAVA` (36) | Flint targets 36 today, so not yet applicable; a future `targetSdk 37` bump requires `android:permission="android.permission.DISPATCH_NFC_MESSAGE"` on the receiving `<activity>`. | [S2] **[DOCUMENTED]** |
| Android 17: no NFC intents to **stopped** apps (never launched, or force-stopped) | A freshly installed-but-never-opened Flint will not be cold-started by a tag. | [S2] **[DOCUMENTED]** |
| Android 16 (API 36): per-app tag-intent preference | The user can mute Flint's tag intents in Settings; the system adds the package to the preference list on first dispatch. Check `isTagIntentAllowed()`. | [S4][S17] **[DOCUMENTED]** |

---

## 5. PendingIntent rules (foreground dispatch only)

* **Android 12 (API 31) and higher: mutability must be declared.** "If your app targets Android 12,
  you must specify the mutability of each `PendingIntent` object that your app creates."
  **[DOCUMENTED]** [S8]
* `FLAG_MUTABLE` was **added in API 31**; before `S`, PendingIntents were mutable by default unless
  `FLAG_IMMUTABLE` was set. **[DOCUMENTED]** [S7]
* **Foreground dispatch needs `FLAG_MUTABLE`.** The official sample now reads
  `PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_MUTABLE)`. **[DOCUMENTED]** [S3]
* **Mechanism** (why immutable fails): AOSP delivers the tag with
  `overrideIntent.send(mContext, Activity.RESULT_OK, intent)` — it fills the tag data into the
  Intent at send time. An immutable PendingIntent cannot have its fill-in fields replaced, so the
  receiver gets no `EXTRA_TAG`/`EXTRA_NDEF_MESSAGES`. **[DOCUMENTED, AOSP]** [S18]
  (This is an inference from the implementation plus the official sample; the reference page does
  not spell out the failure mode → the *consequence* is **[OBSERVED/COMMUNITY]** level confidence.)
* **Flags that matter:** `FLAG_UPDATE_CURRENT` if you rebuild the same `requestCode` PendingIntent;
  `FLAG_CANCEL_CURRENT` if the old extras must not survive; keep the `requestCode` stable so the
  platform does not accumulate PendingIntents.
* **Intent flags:** the dispatch Intent must target your Activity explicitly and carry
  `Intent.FLAG_ACTIVITY_SINGLE_TOP` so a resumed instance gets `onNewIntent` instead of a second
  copy. **[DOCUMENTED]** [S3]
* `PendingIntent` identity is `(creator, requestCode, Intent)`-based; a `Bundle` difference does not
  create a new PendingIntent unless `FLAG_UPDATE_CURRENT` is used.

---

## 6. Lifecycle matrix

Rows assume Flint uses **both** mechanisms as recommended: reader mode on a visible scan screen,
plus a manifest `ACTION_NDEF_DISCOVERED` filter for the out-of-app case.

| # | State | Reader mode | Foreground dispatch | Manifest filter (cold/warm start) |
| --- | --- | --- | --- | --- |
| 1 | App foreground, scan screen resumed | **Delivered** to `onTagDiscovered` (Binder thread) [S4][S18] | Delivered to `onNewIntent` (if enabled) [S3] | Not reached — foreground dispatch/reader mode wins [S5] |
| 2 | App foreground, a different screen | **Not delivered** — disabled on pause [S18] | Not delivered if disabled in `onPause` [S3] | `MainActivity` is started/`onNewIntent` fires **on top of the current screen** — this is a real UX hazard |
| 3 | App backgrounded, process alive | **Not delivered** — UID leaving foreground resets reader mode [S18] | Not delivered (must be resumed) [S3] | **Delivered**: activity is brought to front, `onNewIntent` if `singleTop`, else a new instance |
| 4 | App terminated (swiped away / killed), not force-stopped | n/a | n/a | **Delivered**: cold start, `onCreate` receives the NFC Intent |
| 5 | App **force-stopped** (Settings → Force stop) | n/a | n/a | **Not delivered** — force-stopped apps stay stopped; documented as such from Android 17, and observed earlier [S2] |
| 6 | Device locked, screen on | **No polling at all** → no callback [S18] | No polling → nothing [S18] | **Suppressed**: `NfcDispatcher.dispatchTag` returns `DISPATCH_FAIL` unless an NFC unlock handler unlocks the device [S18] |
| 7 | Device screen off | No polling [S18] | No polling [S18] | Not delivered (no polling; `SCREEN_STATE_OFF_*` never reaches `ON_UNLOCKED`) [S18] |
| 8 | NFC turned off (Quick Settings / Settings) | Silent no-op at the service; no callback [S18] | Nothing; `isEnabled()` is `false` [S4] | Nothing. `ACTION_ADAPTER_STATE_CHANGED` fires when toggled at runtime [S4] |
| 9 | Another app is the resumed app with foreground dispatch | Reader mode not active (not our Activity) | Not active | **Loses to that app** (stage 1) [S5][S19] |
| 10 | Tag payload carries an AAR for another package | Reader mode still wins (callback unaffected) | Still wins | **Loses to the AAR package** (stage 2 ordering) [S19][S18] |
| 11 | User muted Flint's tag intents (API 36) | Unaffected | Unaffected | **Not delivered** — `isTagIntentAllowed()` returns false [S4] |
| 12 | Two apps match at the same stage | n/a | n/a | **Activity chooser** shown (user must move the phone → connection may break) [S5][S2] |
| 13 | Tag stays in the field | One callback per detection; re-delivery needs out-of-field then re-detection, or `ignore()` debounce expiry [S4] | Same | Same |

### 6.1 The lock-screen detail, precisely

This is the item most likely to be mis-designed from memory, so it is spelled out:

* The guide states devices "are usually looking for NFC tags **when the screen is unlocked**,
  unless NFC is disabled in the device's Settings menu." **[DOCUMENTED]** [S2]
* AOSP makes it concrete in three places: [S18] **[DOCUMENTED, AOSP]**
  * `ScreenStateHelper` distinguishes `OFF_UNLOCKED(1)`, `OFF_LOCKED(2)`, `ON_LOCKED(4)`,
    `ON_UNLOCKED(8)`.
  * `NfcService.computeDiscoveryParameters()` only applies poll technology when
    `screenState >= NFC_POLLING_MODE`, and `NFC_POLLING_MODE = SCREEN_STATE_ON_UNLOCKED (8)`.
  * `NfcDispatcher.dispatchTag()` short-circuits to `DISPATCH_FAIL` when the state is
    `SCREEN_STATE_ON_LOCKED` and no registered NFC unlock handler unlocked the device.
* So on stock Android: **locked (even screen-on) = no NFC tag reads for normal apps.** The only
  exception is the system-API "NFC unlock handler" path (`addNfcUnlockHandler`, `@SystemApi`,
  `WRITE_SECURE_SETTINGS`) used for trusted-device unlock — not available to Flint.
  **[DOCUMENTED, AOSP]** [S18]
* There is also a "secure NFC" concept (`isSecureNfcSupported()` / `isSecureNfcEnabled()`, API 29)
  that blocks card emulation when locked; it does not change the tag-dispatch answer for Flint.
  **[DOCUMENTED]** [S4]
* OEMs may differ (some allow tag reads on the lock screen for their own wallet/transit flows).
  **No official documentation of OEM variation exists → [UNCERTAIN] / [OBSERVED/COMMUNITY]**.

### 6.2 NFC disabled in Quick Settings

* `isEnabled()` returns `false`; `false` is documented as a hard guarantee that the radio will not
  generate or respond to NFC traffic. **[DOCUMENTED]** [S4]
* Re-check on every resume (`ON_RESUME`) and observe `ACTION_ADAPTER_STATE_CHANGED` for live
  toggles, because a user can flip the tile while your scan surface is visible. **[DOCUMENTED]** [S4]
* Deep link for remediation: `Settings.ACTION_NFC_SETTINGS` (`android.settings.NFC_SETTINGS`).
  **[DOCUMENTED]** [S11]
* **Never call `NfcAdapter.enable()`/`disable()`** — they are `@RequiresPermission(WRITE_SECURE_SETTINGS)`
  and intended for system/DO apps only. **[DOCUMENTED]** [S4]

### 6.3 "Another app claims it first" — the four ways Flint loses

1. **A resumed app with foreground dispatch** outranks everything (stage 1). **[DOCUMENTED]** [S5]
2. **An AAR naming another package** wins stage 2 before generic NDEF matching. **[DOCUMENTED]** [S19]
3. **The user muted Flint** in the Android 16 per-app tag-intent setting. **[DOCUMENTED]** [S4]
4. **Another app's filter is more specific** and the chooser appears — both apps are "right", the
   user must pick. **[DOCUMENTED]** [S5]

Mitigations for Flint's own stickers: narrow MIME/external type + optional AAR + an in-app
"re-enable tag intents" affordance (`ACTION_CHANGE_TAG_INTENT_PREFERENCE`, API 36) + copy that
explains the chooser.

### 6.4 Activity instance reuse

`MainActivity` in `android-app/app/src/main/AndroidManifest.xml` declares **no `android:launchMode`**
→ `standard`. With a manifest NFC filter, a second tag scan while Flint is already visible creates
**a second `MainActivity` instance** instead of delivering `onNewIntent`.

Options, in order of least surprise:

* add `android:launchMode="singleTop"` and handle `onNewIntent` (also required for the
  foreground-dispatch sample pattern) **[DOCUMENTED]** [S3]; or
* keep `standard` and treat every dispatch as a fresh start (loses in-progress UI state).

`onNewIntent` must also call `setIntent(intent)` if later code reads `getIntent()`.

---

## 7. Compatibility

### 7.1 API 31 → 36 (plus 37), NFC-relevant only

| Level | Change | Flint impact |
| --- | --- | --- |
| 31 (12) | **PendingIntent mutability mandatory** for apps targeting 31+ **[DOCUMENTED]** [S8] | Foreground dispatch PendingIntent must be `FLAG_MUTABLE` [S3] |
| 31 (12) | App Links: unverified `https` links no longer open the app by default **[DOCUMENTED]** [S12] | Confirms https-payload NFC routes cannot be relied on |
| 32 (12L) | No NFC-specific behaviour change found **[UNCERTAIN-negative]** — nothing in the all-apps or targeting pages [S8b] | — |
| 33 (13) | No NFC-specific behaviour change found; `getParcelableExtra(String)` deprecated in favour of the typed overload **[DOCUMENTED]** [S4-api] | Use `intent.getParcelableExtra(NfcAdapter.EXTRA_TAG, Tag::class.java)` |
| 34 (14) | `getNfcAntennaInfo()` added **[DOCUMENTED]** [S4][S17] | Optional "tap here" hint |
| 35 (15) | `setDiscoveryTechnology()`/`resetDiscoveryTechnology()` added; `FLAG_READER_DISABLE`/`KEEP` **[DOCUMENTED]** [S4][S17] | Only if you need technology steering; incompatible with reader mode [S18] |
| 36 (16) | `http(s)` tag payloads → `ACTION_VIEW`; per-app tag-intent preference APIs **[DOCUMENTED]** [S2][S4] | Avoid https stickers; add a "tag intents are off" recovery path |
| 37 (17) | `ACTION_TAG_DISCOVERED` deprecated; `DISPATCH_NFC_MESSAGE` requirement when targeting > 36; no dispatch to stopped apps; "open link" notification **[DOCUMENTED]** [S2] | Forward-looking; no action at `targetSdk 36` |

**Explicitly checked and found absent:** the Android 12/14/15/16 "behaviour changes (all apps)" and
"(targeting)" pages contain **no NFC sections**. The only NFC behaviour changes published for those
releases are the ones above, and they appear in the NFC guide, not the behaviour-change pages.
**[DOCUMENTED-negative]** [S8][S8b][S13-api]

### 7.2 `minSdk 23` baseline

| Concern | Reality at API 23 |
| --- | --- |
| Reader mode | Available since 19 — fine |
| Foreground dispatch | Available since 10 — fine |
| `ignore()` debounce | **24** → guard with `Build.VERSION.SDK_INT >= Build.VERSION_CODES.N` |
| `NdefRecord.createExternal` | 16 — fine |
| `NdefRecord.createTextRecord` | 21 — fine |
| Antenna info | 34 → guard |
| Per-app tag-intent setting | 36 → guard (`isTagIntentAppPreferenceSupported()` returns false below) |
| App Links `autoVerify` | 23 — exactly at the floor |

### 7.3 Hardware availability

* `PackageManager.FEATURE_NFC` = `"android.hardware.nfc"`; the SDK's `features.txt` also lists
  `android.hardware.nfc.any`, `android.hardware.nfc.ce`, `android.hardware.nfc.hce`,
  `android.hardware.nfc.hcef`, `android.hardware.nfc.uicc`, `android.hardware.nfc.charging`.
  **[DOCUMENTED]** [S10][S17]
* **`NfcAdapter.getDefaultAdapter(context)` returning `null` is the definitive runtime check.**
  **[DOCUMENTED]** [S4]
* Declaring `<uses-feature android:name="android.hardware.nfc" android:required="false" />` keeps the
  app installable on non-NFC devices; `required="true"` filters it out in Play.
  **[DOCUMENTED]** [S2]
* NFC is **not** universal: many budget/mid-range SKUs (including several Redmi/POCO/realme
  variants) ship without it. **[OBSERVED/COMMUNITY]** — no official per-model list exists; Play's
  device catalogue is the only per-device source of truth.
* **Consequence for Flint:** the sticker feature must be strictly optional and must degrade to a
  clear, non-blocking "this device has no NFC" state. Flint's own safety floor and onboarding must
  not depend on it.

### 7.4 OEM reality (labelled conservatively)

| Observation | Label / source |
| --- | --- |
| Some OEM skins add their own NFC toggles ("NFC", "NFC secure", "Tap & pay") and may disable polling when the screen is off/locked in ways beyond AOSP | **[OBSERVED/COMMUNITY]** — not documented by Google |
| OEM wallets/transit apps may hold foreground dispatch or register broad tag filters on their own tags | **[OBSERVED/COMMUNITY]**; the *mechanism* that lets them win is documented ([S5][S19]) |
| Aggressive OEM power managers (Samsung, Xiaomi/HyperOS, OPPO, vivo, Huawei, OnePlus, realme) kill background components; this can affect a cold start after long idle | **[OBSERVED/COMMUNITY]**; Flint already encodes exactly this list in `android-app/core/core-common/src/main/kotlin/com/flint/peakfocus/core/common/OemUtil.kt` |
| NFC may be absent entirely on some Huawei/Honor and budget SKUs | **[OBSERVED/COMMUNITY]** |
| OEMs may reset permissions/behaviour after an OTA | **[OBSERVED/COMMUNITY]**; already a documented Flint concern in `docs/research/03-android-technical-strategy.md` |

Nothing in this table should be encoded as a hard rule without device evidence. The honest design
position is: *treat NFC as best-effort convenience, verify `getDefaultAdapter()`, and always offer a
non-NFC path.*

---

## 8. Google Play

### 8.1 Permission

* `android.permission.NFC`: **Added in API level 9, protection level `normal`.**
  **[DOCUMENTED]** [S9]
* Normal permissions are granted at install; **no runtime request, no rationale dialog, no
  `ActivityResultContracts.RequestPermission`**. Flint already declares several *special-access*
  permissions but nothing runtime-dangerous for NFC.
* Declaring it is still required to use the APIs that check it — `enableForegroundDispatch` and
  `Ndef` I/O explicitly "Require the `android.permission.NFC` permission". **[DOCUMENTED]** [S4][S6]
* No Play Console permission-declaration form is involved (those are for sensitive/restricted
  permissions such as SMS, call log, accessibility, `QUERY_ALL_PACKAGES`).
  **[OBSERVED/COMMUNITY]** — inferred from the fact that NFC is a normal permission and does not
  appear in Google's sensitive-permission lists. [S16]

### 8.2 Manifest feature

Declare `<uses-feature android:name="android.hardware.nfc" android:required="false" />` so the app
stays available on NFC-less hardware. If omitted entirely, no filtering happens either — but the
explicit `required="false"` documents intent and prevents a future tooling default from excluding
devices. **[DOCUMENTED]** [S2]

### 8.3 Data safety

* Play's definition: **"Collect" means transmitting data from your app off a user's device.**
  **[DOCUMENTED]** [S14]
* A tag UID or NDEF payload read locally, stored locally and never transmitted is **not**
  "collected" and does not need a Data safety row. Flint's release manifest strips `INTERNET`, so
  the release build has no egress path at all (repo fact: `android-app/app/src/release/AndroidManifest.xml`
  removes `INTERNET`/`ACCESS_NETWORK_STATE`; `docs/privacy-policy.md` states the Android release
  does not request network access).
* **Condition:** if a future version uploads tag data (even "anonymous" diagnostics), it becomes
  collected data and must be declared. The local-first posture is what keeps this at zero.
* Data safety still must be *completed*, even for "collects nothing". **[DOCUMENTED]** [S14]

### 8.4 Foreground services

* An FGS is **not needed** for an in-app scan surface.
* If Flint ever wanted a long-lived "connected device" story, `TYPE_CONNECTED_DEVICE` lists
  "Interactions with external devices including data transfer that require a Bluetooth, **NFC**, IR,
  USB, or a network connection", and Play requires a per-type declaration with a demo video.
  **[DOCUMENTED]** [S15]
  A single tap-to-read is **not** "continuous data transfer", so declaring an NFC FGS for this
  feature would be over-declaration. **[OBSERVED/COMMUNITY]** judgement.
* Flint already declares `FOREGROUND_SERVICE_SPECIAL_USE` for enforcement; do not reuse it for NFC.

### 8.5 Background activity launching

* Android restricts app-initiated background activity starts, with a documented exemption: "The
  launch is from a core part of the operating system that must run at all times".
  **[DOCUMENTED]** [S13]
* NFC tag dispatch is a **system-initiated** launch (AOSP routes it through `NfcRootActivity` from
  the NFC service), so BAL rules are not the thing that will block a cold start. The things that
  *will* block it are: force-stop, the Android 17 stopped-app rule, lock screen, and user mute.
  **[DOCUMENTED, AOSP]** [S18] + [S2]
* No Google Play policy section addresses NFC tag dispatch specifically.
  **[DOCUMENTED-negative]** — searched the Device & Network Abuse and Data safety policies; no NFC
  entry. [S16][S14]

### 8.6 Policy risk to avoid

* A wildcard `ACTION_TAG_DISCOVERED` filter (or `*/*` NDEF filter) makes Flint compete for **every**
  tag on the device, including other apps' tags. That is the kind of "interference with other apps"
  Play's Device & Network Abuse policy covers. **[DOCUMENTED policy text]** [S16] +
  **[OBSERVED/COMMUNITY]** for the interpretation.
* Keep filters narrow: one MIME type or one custom scheme/host, optionally one AAR.

---

## 9. Reading the tag safely

### 9.1 `Tag.getId()` and what a UID is worth

`Tag.getId()` returns the identifier "as determined at discovery time, and does not perform any
further RF communication or block". **[DOCUMENTED]** [S5]

Properties that are documented:

* The ID is "a low level serial number, used for anti-collision and identification".
  **[DOCUMENTED]** [S5]
* "Most tags have a stable unique identifier (UID), but some tags will generate a **random ID every
  time they are discovered (RID)**, and there are some tags with **no ID at all** (zero-sized
  array)." **[DOCUMENTED]** [S5]
* "The size and format of an ID is specific to the RF technology used by the tag."
  **[DOCUMENTED]** [S5]
* Arrays are **not cloned** — "be careful not to modify them". Copy before comparing or storing.
  **[DOCUMENTED]** [S5]
* A `Tag` object is only valid for the detection that produced it; reusing it after the tag left the
  field throws `SecurityException` on I/O. **[DOCUMENTED]** [S6]

Security properties (not documented by Google):

* The UID is transmitted in the clear during anti-collision; **any reader in range sees it**. It is
  an identifier, not a secret. **[OBSERVED/COMMUNITY]**
* Cloneable-UID tags exist (MIFARE Classic "magic" cards, NTAG 21x with configurable UID), so a
  UID allow-list is defeated by a ~$1 clone. **[OBSERVED/COMMUNITY]**
* Consequence: **never treat the UID as proof of ownership or as an auth token.** Use it as a
  lookup key only, and bind the *payload* cryptographically (see 9.4).

### 9.2 NDEF parse pipeline

**From an Intent (`ACTION_NDEF_DISCOVERED`)** — the platform already parsed the tag:

```kotlin
val tag: Tag = intent.getParcelableExtra(NfcAdapter.EXTRA_TAG, Tag::class.java) ?: return
val raw = intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES) ?: return
val message = raw.firstOrNull() as? NdefMessage ?: return
```

`EXTRA_NDEF_MESSAGES` is mandatory on this action and always has ≥ 1 element. **[DOCUMENTED]** [S4]

**From a `Tag` (reader mode or any discovery intent)** — no RF until you connect:

| Call | RF? | Notes |
| --- | --- | --- |
| `Ndef.get(tag)` | No | Returns `null` if `Ndef` is not in `getTechList()` (not NDEF-formatted, or a vendor format Android doesn't implement). **[DOCUMENTED]** [S6] |
| `ndef.cachedNdefMessage` | No | What was read at discovery; may be `null` for an INITIALIZED-but-empty tag. **[DOCUMENTED]** [S6] |
| `ndef.connect()` / `ndef.close()` | Yes | I/O; blocking. |
| `ndef.ndefMessage` | Yes | Blocks; throws `TagLostException`, `IOException`, `FormatException`, `SecurityException`. Must not run on the main thread. **[DOCUMENTED]** [S6] |

**Parsing untrusted bytes** — `NdefMessage(byte[])` performs "strict validation of the NDEF binary
structure", converts chunked records to logical records, validates `tnf`/`type`/`id`/`payload`
combinations, and throws `FormatException` on failure. It explicitly does **not** perform "deep
inspection of the type, id and payload fields", so **structurally valid garbage parses fine** —
semantic validation is the app's job. **[DOCUMENTED]** [S17 — `NdefMessage.java` javadoc]

`NdefRecord` exposes `tnf`, `type`, `id`, `payload`; `toUri()` only understands
`TNF_ABSOLUTE_URI`, `TNF_WELL_KNOWN`+`RTD_URI`/`RTD_SMART_POSTER`, and `TNF_EXTERNAL_TYPE`.
AOSP also caps a single record payload at 10 MB (`MAX_PAYLOAD_SIZE`), which is far above anything a
sticker needs. **[DOCUMENTED/AOSP]** [S19][S17]

### 9.3 Rules for hostile tags

Treat every tag as an attacker-controlled input stream:

1. **Bound everything.** Reject messages above a small app-level cap (Flint stickers should be well
   under 1 KB; a 4 KB cap is already generous). Do not trust `getMaxSize()` on the tag either.
2. **One record, one type.** Read `records[0]`, require the expected TNF/type, ignore the rest.
   Never iterate and "try" multiple interpretations.
3. **Never auto-act.** A tag must never open a URL, dial, share, or write. Parse → validate →
   present a confirmation or a local action. (Also avoids the Android 16/17 link-notification path
   entirely.)
4. **Never fetch.** Flint's release has no network; do not add one for tag validation.
5. **Normalise before compare.** Uppercase hex of UID bytes, fixed-length, no locale-sensitive
   formatting.
6. **Catch precisely:** `FormatException`, `IOException`/`TagLostException`, `SecurityException`,
   `IllegalArgumentException`. Anything else is a bug.
7. **Constant-time compare** if the payload carries an HMAC/token.
8. **Do not log payload bytes** — they may identify a physical object the user carries.

### 9.4 Recommended payload for Flint (offline, unforgeable)

Because Flint cannot call a server, the only unforgeable option is a **device-local secret**:

```
TNF_EXTERNAL_TYPE, type = "flint:sticker"        (NdefRecord.createExternal("flint", "sticker", payload))
payload (versioned, e.g. 24 bytes):
  [0]      version = 1
  [1..8]   stickerId (random, assigned at pairing)
  [9..16]  nonce / issue timestamp (for rotation)
  [17..23] truncated HMAC-SHA256(deviceKey, version||stickerId||nonce)
```

* `deviceKey` = 256-bit random generated on first use, stored in app-private storage (Flint has no
  keystore usage today; the Android Keystore `HmacSHA256` key type is available from API 23, which
  matches `minSdk`). **[DOCUMENTED — Android Keystore API levels are a separate research item;
  flagged as needing its own verification before implementation.]**
* The **pairing flow writes the sticker from the app** (`Ndef.writeNdefMessage`, API 10, requires
  NFC permission and must run off the main thread, throwing `TagLostException`/`IOException`/
  `FormatException`). A sticker written by Flint on this device verifies only on this device —
  which is exactly the threat model that matters (a stranger's sticker or a replayed clone fails).
  **[DOCUMENTED]** [S6]
* Tags that are not NDEF-formatted need `NdefFormatable.format(message)` first; read-only tags
  cannot be written. **[DOCUMENTED]** [S6][S17]
* Optional: also append an AAR (`createApplicationRecord`) so the platform prefers Flint when the
  app is closed. **[DOCUMENTED]** [S19]

### 9.5 Minimum viable alternative

If signing is out of scope for v1: store a random 128-bit `stickerId` + a fixed app MIME type, and
treat "tag present" as **convenience only** — never as an unlock, never as a commitment proof, never
as a way to bypass a protection level. The UID may be stored as a secondary hint (it can change if
the tag is RID, so it cannot be the primary key).

---

## 10. Reliability playbook

### 10.1 Recommended shape

```
ScanScreen (Compose)
 ├─ LifecycleResumeEffect / DisposableEffect on ON_RESUME
 │    ├─ adapter = NfcAdapter.getDefaultAdapter(context)   // null => "No NFC on this device"
 │    ├─ if (!adapter.isEnabled) show "Turn on NFC" -> Settings.ACTION_NFC_SETTINGS
 │    └─ adapter.enableReaderMode(activity, callback,
 │           FLAG_READER_NFC_A or FLAG_READER_NFC_B|F|V as needed,
 │           /* extras */ null)
 ├─ onPause / onDispose -> adapter.disableReaderMode(activity)
 └─ callback (Binder thread) -> withContext(Main) { uiState = ... }
```

`LifecycleResumeEffect` is present in the project's `androidx.lifecycle:lifecycle-runtime-compose`
2.8.7 dependency (verified: `androidx/lifecycle/compose/LifecycleEffectKt$LifecycleResumeEffect*`
classes exist in the 2.8.x artifact in the local Gradle cache). Using it keeps enable/disable
exactly aligned with the platform's own resume/pause teardown instead of duplicating the
`onResume`/`onPause` pair by hand. **[VERIFIED — local artifact]**

Recommended flags:

| Goal | Flags |
| --- | --- |
| NDEF stickers, maximum compatibility | `FLAG_READER_NFC_A or FLAG_READER_NFC_B or FLAG_READER_NFC_F or FLAG_READER_NFC_V` |
| NDEF stickers, fastest / quietest | add `FLAG_READER_SKIP_NDEF_CHECK` **only if** you will `connect()` and parse bytes yourself; otherwise `Ndef` is not enumerated [S4] |
| No system beep | add `FLAG_READER_NO_PLATFORM_SOUNDS` [S4] |

Do **not** add `FLAG_READER_DISABLE` (0x0) — it stops polling entirely and is rejected for
non-privileged callers when it would disable polling. **[DOCUMENTED, AOSP]** [S18]

### 10.2 Debounce / duplicate taps

Three layers, cheapest first:

1. **Platform:** `adapter.ignore(tag, debounceMs, listener, handler)` (API 24) — signals you are done
   with this tag, puts the controller into low-power polling, and prevents re-dispatch until the tag
   has been out of range for `debounceMs`. **[DOCUMENTED]** [S4]
2. **App-level identity+time window:** keep `(uidHex, stickerId, elapsedRealtime)` of the last
   accepted read and ignore repeats inside ~1.5–2 s. This is the only layer that works at API 23 and
   the only one that survives a re-detection with a new `Tag` object.
3. **UI lock:** disable the primary action while a trigger is in flight; never queue a second one.

Notes that matter:

* "The NFC controller typically polls at a pretty slow interval (**100 – 500 ms**)". A flaky
  in-and-out tag can therefore be re-dispatched after `debounceMs` even though it never really left.
  **[DOCUMENTED]** [S4]
* `ignore()` is documented as unreliable on **random-UID (RID)** tags — reason alone to have layer 2.
  **[DOCUMENTED]** [S4]
* A tag left sitting on the phone will otherwise re-trigger on every detection cycle.

### 10.3 Tag lost

* `TagLostException extends IOException`; it is thrown by `Ndef.getNdefMessage`,
  `Ndef.writeNdefMessage`, `connect`, and any tech I/O when the tag leaves the field.
  **[DOCUMENTED]** [S6][S17]
* Handle it as **normal**, not as an error: cancel the pending trigger, show a soft "hold the phone
  against the sticker until it confirms" state, and allow an immediate retry (the tag may return in
  < 500 ms).
* Do **not** retry in a tight loop on the same `Tag` object — it is invalid after the tag leaves the
  field and will throw `SecurityException`. Get a fresh `Tag` from the next callback. **[DOCUMENTED]** [S6]
* Presence-check tuning: `EXTRA_READER_PRESENCE_CHECK_DELAY` controls how often the platform verifies
  the tag is still there; raising it reduces RF chatter at the cost of slower "tag removed"
  detection. **[DOCUMENTED]** [S4]
* On the manifest path there is no "tag lost" signal at all — an Intent is a one-shot snapshot.
  Treat `Tag` I/O in an Intent handler as best-effort and expect failure if the user has already
  moved the phone.

### 10.4 UX details worth copying

* **"Hold near the top of the phone."** `getNfcAntennaInfo()` (API 34) exposes antenna location and
  device dimensions for an accurate hint; below 34 use generic copy ("near the camera / top edge").
  **[DOCUMENTED]** [S4][S20]
* **Haptic + custom sound on success**, `FLAG_READER_NO_PLATFORM_SOUNDS` to avoid a double beep.
  Flint already has `rememberFlintHaptics()`.
* **Show NFC state continuously** — off / unavailable / scanning / read / failed — instead of only
  failing on tap.
* **Warn that tap-to-pay is paused** while the scan screen is open, or keep the scan surface very
  short-lived (reader mode is the cause). **[DOCUMENTED]** [S4]

### 10.5 Anti-patterns

| Anti-pattern | Why it breaks |
| --- | --- |
| `enableReaderMode` in `onCreate` and never disabling | Reader mode is cleared on pause anyway; you just pay re-arm cost and risk a stale callback. |
| Reader mode at Application scope / in a Service | Not possible: the API takes an `Activity`; the service rejects non-foreground callers. [S18] |
| `FLAG_IMMUTABLE` on the foreground-dispatch PendingIntent | The platform fills extras at send time; the receiver sees no tag. [S18] |
| Wildcard `TAG_DISCOVERED` or `*/*` NDEF filter | Chooser on every tag, competes with all apps, deprecated at 37. [S2] |
| `https://` payload | Android 16 routes it to `ACTION_VIEW`; Android 17 adds a notification tap. [S2] |
| UID allow-list as authentication | UID is public and cloneable; RID tags change it. [S5] + [OBSERVED/COMMUNITY] |
| Parsing NDEF on the main thread | `getNdefMessage()` blocks and throws `TagLostException`. [S6] |
| Assuming a callback means "the user is still holding the tag" | Delivery is instantaneous; presence must be re-checked. [S4] |
| Expecting background scanning | Not an available capability. [S18] |

---

## 11. Open questions (ranked by risk)

1. **OEM lock-screen and background behaviour** — no official documentation; only AOSP is verified.
   Needs device evidence on Samsung/Xiaomi/Pixel before making product promises.
   **[UNCERTAIN]**
2. **Does the Android 16 `ACTION_VIEW` change gate on `targetSdk`?** The guide does not say. If it is
   target-gated, Flint's `targetSdk 36` build is affected *now*; if not, it affected every app from
   the Android 16 release. Design so it does not matter (no https payloads). **[UNCERTAIN]**
3. **`DISPATCH_NFC_MESSAGE` protection level** — the guide shows `android:permission=` on the
   activity, implying a signature permission the app merely *declares*, but the permission does not
   appear on the current `Manifest.permission` reference page. Before a `targetSdk 37` bump, verify
   against the API 37 reference. **[UNCERTAIN]**
4. **Reader-mode behaviour with NFC off at enable time** — AOSP silently returns; whether any OEM
   throws or shows a system dialog is unverified. Gate on `isEnabled()` and re-check on resume.
   **[UNCERTAIN]**
5. **Android Keystore HMAC availability/behaviour at API 23** for the signed-payload design — needs
   its own verification pass (not covered here). **[UNCERTAIN]**
6. **Real-world read success rate** (distance, sticker type, case thickness, phone position) — no
   measurements were taken. NTAG213/215/216-class stickers are the usual choice; this needs bench
   testing before UX copy is frozen. **[UNCERTAIN]**

---

## 12. Repo impact map (for a future implementation task — nothing changed here)

| Area | File | Change a future task would make |
| --- | --- | --- |
| Manifest | `android-app/app/src/main/AndroidManifest.xml` | `<uses-permission android:name="android.permission.NFC" />`, `<uses-feature android:name="android.hardware.nfc" android:required="false" />`, NDEF intent filter (+ optional `android:launchMode="singleTop"`) |
| Activity | `android-app/app/src/main/kotlin/com/flint/peakfocus/MainActivity.kt` | `onNewIntent` handling for dispatch intents; no other structural change |
| New feature module | `android-app/feature/feature-*` (new) | NFC availability state, scan surface, reader-mode lifecycle, parser + validation |
| Shared | `android-app/core/core-common` | `NfcAvailability`/UID formatting helpers if reused by settings |
| Docs | `docs/architecture/00-architecture-decisions.md` | ADR-003 still says `targetSdk = 35`; `build.gradle.kts` says 36 — stale, worth correcting separately |

Notes for whoever implements it:

* `MainActivity` is `exported="true"` already, so adding an NFC filter does not change its exposure
  model — but it *does* make Flint launchable by any matching tag, so the filter must be narrow.
* Flint's release build has **no `INTERNET` permission**; any NFC design that wants to "check" a tag
  online is out of scope by policy, not just by preference.

---

## 13. Sources

| Key | URL | Used for |
| --- | --- | --- |
| S1 | https://developer.android.com/guide/topics/connectivity/nfc | Overview, reader/writer vs card emulation |
| S2 | https://developer.android.com/guide/topics/connectivity/nfc/nfc | Tag dispatch, priority, filter XML, extras, Android 16/17 changes, lock-screen sentence, `uses-feature` |
| S3 | https://developer.android.com/guide/topics/connectivity/nfc/advanced-nfc | Foreground dispatch sample, `FLAG_MUTABLE`, lifecycle, tech lists |
| S4 | https://developer.android.com/reference/android/nfc/NfcAdapter | All `NfcAdapter` constants/methods, reader mode, `ignore()`, antenna info, tag-intent preference |
| S5 | https://developer.android.com/reference/android/nfc/Tag | Four-stage dispatch, `getId()` semantics (UID/RID/zero-length), chooser |
| S6 | https://developer.android.com/reference/android/nfc/tech/Ndef | `Ndef.get`, cached vs live message, I/O exceptions, write |
| S7 | https://developer.android.com/reference/android/app/PendingIntent | `FLAG_MUTABLE` API 31, explicit mutability |
| S8 | https://developer.android.com/about/versions/12/behavior-changes-12 | PendingIntent mutability requirement |
| S8b | https://developer.android.com/about/versions/16/behavior-changes-all (+ `-16`, 14, 15 equivalents) | Checked: no NFC sections |
| S9 | https://developer.android.com/reference/android/Manifest.permission#NFC | `NFC` permission, API 9, protection level `normal` |
| S10 | https://developer.android.com/reference/android/content/pm/PackageManager#FEATURE_NFC | `android.hardware.nfc` |
| S11 | https://developer.android.com/reference/android/provider/Settings#ACTION_NFC_SETTINGS | `android.settings.NFC_SETTINGS` |
| S12 | https://developer.android.com/training/app-links/verify-android-applinks | `autoVerify`, API 23, hosted `assetlinks.json` |
| S13 | https://developer.android.com/guide/components/activities/background-starts | BAL definition + "core part of the OS" exemption |
| S14 | https://support.google.com/googleplay/android-developer/answer/10787469 | Data safety; "collect" = transmitting off device |
| S15 | https://support.google.com/googleplay/android-developer/answer/13392821 | FGS type declaration; `TYPE_CONNECTED_DEVICE` mentions NFC |
| S16 | https://support.google.com/googleplay/android-developer/answer/9888379 | Device & Network Abuse — interference with other apps |
| S17 | Local SDK: `%LOCALAPPDATA%\Android\Sdk\platforms\android-36\data\api-versions.xml`, `…\data\features.txt`, `%LOCALAPPDATA%\Android\Sdk\sources\android-36\android\nfc\*.java` | Every `since`/`deprecated`/`removed` level; `Tag.getId` javadoc; `NdefMessage` strict/partial validation; `NdefRecord` AAR/MIME/URI javadoc; `NfcAdapter` reader-mode/ignore javadoc |
| S18 | AOSP `platform/packages/apps/Nfc` (`android15-release`): `src/com/android/nfc/NfcDispatcher.java`, `src/com/android/nfc/NfcService.java`, `src/com/android/nfc/ScreenStateHelper.java` — https://android.googlesource.com/platform/packages/apps/Nfc/+/refs/heads/android15-release/src/com/android/nfc/ | Dispatch order, `DISPATCH_FAIL` on `ON_LOCKED`, polling only at `ON_UNLOCKED`, reader-mode reset on background, PendingIntent fill-in at send, silent no-ops |
| S19 | https://developer.android.com/reference/android/nfc/NdefRecord | AAR precedence and its "does not overrule foreground dispatch" rule; TNF/type/payload; `toUri()` limits |
| S20 | https://developer.android.com/reference/android/nfc/NfcAntennaInfo | Antenna position model for tap hints |

**Citation hygiene:** S17/S18 are local/AOSP artifacts rather than web pages; both are cited by exact
path so any claim can be re-checked on a machine with the Android SDK installed, or against the
AOSP Gitiles URL above. Claims that depend only on S17/S18 are marked **[DOCUMENTED, AOSP]** or
**[VERIFIED — local artifact]** rather than **[DOCUMENTED]**, because AOSP behaviour is not a
compatibility promise.
