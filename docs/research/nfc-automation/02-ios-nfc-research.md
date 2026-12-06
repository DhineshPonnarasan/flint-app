# iOS NFC Research — Flint NFC Automation (Agent 2)

> **Status:** research-only deliverable. No application source was modified.
> **Date compiled:** 2026-11-14.
> **Method:** Apple official developer documentation (fetched via the documentation JSON API, current 2026 content), Apple Support guides, App Review Guidelines. Secondary sources (NXP, community) are used only where labeled.
> **Flint context:** native SwiftUI iOS 16+ app (`com.flint.peakfocus`), local-first, no accounts, no analytics. Existing App Intents: `StartSessionIntent`, `StopSessionIntent`, `StartPomodoroIntent` (ios-app/Flint/Features/Shortcuts/), registered via `FlintShortcuts: AppShortcutsProvider`. Current entitlements (`ios-app/Flint/Flint.entitlements`): `com.apple.developer.family-controls` + App Group only — **no NFC entitlement, no Associated Domains today**.

**Confidence legend**

- **[DOCUMENTED]** — verified directly in Apple official documentation fetched for this research (URL given).
- **[OBSERVED/COMMUNITY]** — widely reported by reputable engineering/community sources or standard chip specs; not stated in the fetched Apple pages; URL given where possible.
- **[UNCERTAIN]** — could not be verified; the item states what would resolve it.

---

## 1. Core NFC API surface

**Framework availability.** Core NFC is available on iOS 11.0+, iPadOS 11.0+, Mac Catalyst 13.1+.
**[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc
The overview states: apps can "read Near Field Communication (NFC) tags of types 1 through 5 that contain data in the NFC Data Exchange Format (NDEF)", "write data to tags", and "interact with protocol-specific tags such as ISO 7816, ISO 15693, FeliCa™, and MIFARE® tags". **Core NFC "isn't available for use in app extensions"** and requires a device that supports NFC — apps must check `NFCReaderSession.readingAvailable` before creating a session.

**Device capability check.** `NFCReaderSession.readingAvailable` (type property, iOS 11+): "A Boolean value that determines whether the device supports NFC tag reading"; "Before creating a reader session, always check [it]".
**[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfcreadersession-swift.class/readingavailable

### 1.1 NDEF path — `NFCNDEFReaderSession` (iOS 11+)

**[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfcndefreadersession

- `init(delegate:queue:invalidateAfterFirstRead:)` — creates the session. `invalidateAfterFirstRead: true` reads a single tag then invalidates (delegate receives `readerSessionInvalidationErrorFirstNDEFTagRead`, which is a *success* code, not an error); `false` allows multiple tags.
- **Only one reader session of any type may be active system-wide at a time; additional sessions queue FIFO.** (Stated on both the NDEF session and `NFCTagReaderSession` pages.)
- `connect(to:completionHandler:)` activates a tag; `restartPolling()` re-polls for new tags.
- Delegate (`NFCNDEFReaderSessionDelegate`, iOS 11+): `readerSessionDidBecomeActive(_:)`, `readerSession(_:didDetectNDEFs:)` (messages, read-only), `readerSession(_:didDetect:)` (tags — enables read/write), `readerSession(_:didInvalidateWithError:)`.
  **[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfcndefreadersessiondelegate
- `NFCNDEFMessage` / `NFCNDEFPayload` represent the message/records; `NFCTypeNameFormat.nfcWellKnown` with type `"U"` is the URI record (relevant to §3).
- Official sample flow (scan button → session → delegate → write): **[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/building-an-nfc-tag-reader-app

### 1.2 Tag path — `NFCTagReaderSession` (iOS 13+)

**[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfctagreadersession

- iOS 13.0+ (Mac Catalyst 13.1+). Requires:
  1. `com.apple.developer.nfc.readersession.formats` entitlement, and
  2. a non-empty `NFCReaderUsageDescription` in Info.plist.
- For ISO 7816 tags additionally: `com.apple.developer.nfc.readersession.iso7816.select-identifiers` (AID list). The session SELECTs each AID in order and reports the first successful one via `NFCISO7816Tag.initialSelectedAID`.
  **[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfciso7816tag
- AID routing detail: including the DESFire NDEF application identifier `D2760000850101` makes the session deliver an `NFCISO7816Tag`; **excluding** it delivers the same DESFire part as an `NFCMiFareTag`. Payment-related AIDs are unsupported outside `NFCPaymentTagReaderSession` (EU).
- Initializers: `init(pollingOption:delegate:queue:)` (deprecated) and `init(configuration:delegate:queue:)`. Methods: `connect(to:)`, `connectedTag`, `restartPolling()`, `restartPolling(configuration:)`. Note: after `restartPolling`, previously returned tags become invalid.

### 1.3 Discovered-tag types — `NFCTag` enum (iOS 13+)

**[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfctag-swift.enum

Cases: `.iso7816(NFCISO7816Tag)`, `.iso15693(NFCISO15693Tag)`, `.feliCa(NFCFeliCaTag)`, `.miFare(NFCMiFareTag)`.

> **Correction to the research brief:** there is **no `nfcaTag` case** in Core NFC. ISO 14443-3A (NFC-A) tags such as NTAG215 surface under **`.miFare`** with `mifareFamily == .ultralight`. Apple's own sample code on that page demonstrates exactly this pattern: it searches for "a MIFARE Ultralight tag (NFC Forum T2T tag platform)" via `case let .miFare(mifareTag) = nfcTag` and `mifareTag.mifareFamily == .ultralight`.

**[OBSERVED/COMMUNITY]** — NTAG215 belongs to that MIFARE-Ultralight/T2T family (see §2).

### 1.4 Is the raw tag UID obtainable? — **Yes, via `NFCTagReaderSession` on iOS 13+.**

**[DOCUMENTED]**

- `NFCMiFareTag.identifier` — "The unique hardware identifier of the tag" (`Data`), iOS 13.0+.
  https://developer.apple.com/documentation/corenfc/nfcmifaretag/identifier
- `NFCISO7816Tag.identifier` — same definition, iOS 13.0+.
  https://developer.apple.com/documentation/corenfc/nfciso7816tag
- `NFCISO15693Tag` exposes `icManufacturerCode` / `icSerialNumber`; `NFCFeliCaTag` exposes `currentSystemCode` / `IDm` (URLs on the respective pages, listed under the same "Tag types" section). **[DOCUMENTED — section listing]** https://developer.apple.com/documentation/corenfc (Tag types section)

Scope of UID availability:

- The identifier is exposed **only on tag objects delivered by `NFCTagReaderSession`** (iOS 13+). **[DOCUMENTED]** (the `identifier` properties live on the tag protocols used by that session)
- **Not** available from `NFCNDEFReaderSession`: its delegate hands back `NFCNDEFMessage`s / `NFCNDEFTag`s, and neither carries a UID property. An app that only needs NDEF payloads gets no UID from the NDEF path. **[DOCUMENTED by absence on the protocol pages]** https://developer.apple.com/documentation/corenfc/nfcndeftag
- **Not** available from background tag reading: the system delivers only the `NFCNDEFMessage` (`NSUserActivity.ndefMessagePayload`), never the tag identifier. **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading
- **[OBSERVED/COMMUNITY]** — the UID is randomized per session by the *tag* only if the tag uses random UID mode (not applicable to NTAG215, whose 7-byte UID is fixed at manufacture).
- **[UNCERTAIN]** — whether App Review treats persistent collection of tag UIDs as device-identifier collection under privacy rules. Resolution: Apple's privacy manifests guidance + a real review submission; no guideline text fetched here names NFC UIDs.

### 1.5 NDEF read/write on any detected tag

`NFCNDEFTag` protocol (iOS 13+), adopted by `NFCMiFareTag`, `NFCISO7816Tag`, `NFCISO15693Tag`, `NFCFeliCaTag`: `isAvailable`, `queryNDEFStatus(completionHandler:)` → `NFCNDEFStatus` (`.notSupported` / `.readOnly` / `.readWrite`) + capacity, `readNDEF(completionHandler:)`, `writeNDEF(_:completionHandler:)`, `writeLock(completionHandler:)` (sets tag read-only).
**[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/nfcndeftag
Note `writeLock` only flips NDEF read-only; it is **not** NTAG215 password protection.

---

## 2. NTAG215 compatibility with Core NFC

NTAG215 is an NXP NFC Forum **Type 2 Tag (T2T)** part, ISO 14443-3A, 504 bytes user memory, 7-byte UID, with optional password (PWD/AUTH0/PACK) protection and page-locking.
**[OBSERVED/COMMUNITY]** — NXP NTAG213/215/216 datasheet: https://www.nxp.com/docs/en/data-sheet/NTAG213_215_216.pdf
(Research note: this environment could not fetch the PDF — `Unsupported fetched file content type: application/pdf` — so chip-spec numbers are stated from the datasheet as community/secondary knowledge, to be re-verified against the datasheet before writing provisioning claims.)

Compatibility findings:

- **Delivery path:** with `NFCTagReaderSession` and polling option `.miFare`, an NTAG215 is delivered as `NFCTag.miFare(...)` with `mifareFamily == .ultralight` — the exact pattern in Apple's sample code for a "MIFARE Ultralight tag (NFC Forum T2T tag platform)". **[DOCUMENTED for the API pattern]** https://developer.apple.com/documentation/corenfc/nfctag-swift.enum ; **[OBSERVED/COMMUNITY]** for the chip-family mapping (datasheet).
- **It will never arrive as `NFCISO7816Tag`.** ISO 7816 delivery requires a successful SELECT of an AID declared in `com.apple.developer.nfc.readersession.iso7816.select-identifiers`; NTAG215 has no ISO 7816 application layer. **[DOCUMENTED for the mechanism]** https://developer.apple.com/documentation/corenfc/nfciso7816tag
- **NDEF read/write:** NTAG215 is NDEF-formattable; via `NFCMiFareTag` (which inherits `NFCNDEFTag`) the app can `queryNDEFStatus` / `readNDEF` / `writeNDEF` / `writeLock`. **[DOCUMENTED for the API; OBSERVED/COMMUNITY that NTAG215 works with it — universally reported by tag-tooling apps]**
- **Raw UID:** `tag.identifier` gives the 7-byte UID. **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/nfcmifaretag/identifier
- **Password / locking commands reachable?**
  - `sendMiFareCommand(commandPacket:completionHandler:)` sends a **native MIFARE command** to the tag. **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/nfcmifaretag/sendmifarecommand(commandpacket:completionhandler:)
  - NTAG215's PWD/AUTH0/PACK and CFGLCK commands *are* native MIFARE (T2T) commands, so they are in principle reachable via `sendMiFareCommand`. **[OBSERVED/COMMUNITY]** — the mapping of NTAG215 password commands onto `sendMiFareCommand` is standard practice in tag-reading apps (e.g. tag-info utilities); not shown in Apple docs. Resolution if critical: prototype on hardware.
  - `sendMiFareISO7816Command` exists for DESFire-style ISO 7816 wrapping; not applicable to NTAG215. **[DOCUMENTED for the API]** https://developer.apple.com/documentation/corenfc/nfcmifaretag/sendmifareiso7816command(_:completionhandler:)
  - `writeLock` (NDEF read-only) works but is weaker than password protection. **[DOCUMENTED]**
- **`NFCNDEFReaderSession` also works with NTAG215** (it is an NDEF tag of type 2), but exposes no UID. **[DOCUMENTED for the API surface; OBSERVED/COMMUNITY for the specific chip]**

---

## 3. Background tag reading (critical path)

Primary source (all bullets below **[DOCUMENTED]** unless noted):
https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading ("Adding Support for Background Tag Reading")

### 3.1 What it is

> "On iPhones that support background tag reading, the system scans for and reads NFC data without requiring users to scan tags using an app. The system displays a pop-up notification each time it reads a new tag. After the user taps the notification, the system delivers the tag data to the appropriate app."

- **Hardware:** "iPhone XS and later support background tag reading." **[DOCUMENTED]**
- **iOS version of introduction:** the article does not state it. **[OBSERVED/COMMUNITY]** — shipped with iOS 12.1 on XS/XS Max/XR (Nov 2018); widely reported at the time. Resolution: WWDC/session materials or iOS release notes.
- **Works with the app terminated:** yes — the system reads the tag, and launching/foregrounding the associated app happens **only after the user taps the notification**; if no installed app claims the universal link, the link opens in Safari. **[DOCUMENTED]**

### 3.2 Documented restrictions (background reading disabled even with display on)

The system reads tags in the background **"only when the user's iPhone is in use"**, and is unavailable when:

1. "The device has never been unlocked." (i.e., after first boot until first unlock)
2. "A Core NFC reader session is in progress."
3. "Apple Pay Wallet is in use."
4. "The camera is in use."
5. "Airplane mode is enabled."

**Locked device:** "If the iPhone is locked, the system prompts the user to unlock the phone before providing the tag data to the app." So a tap on a locked phone can still produce the notification, but data delivery to the app requires an unlock interaction. **[DOCUMENTED]**

**Settings:** there is no per-app toggle. **[OBSERVED/COMMUNITY]** — iOS ≥ 14.2 exposes Settings → General → NFC → "Background Tag Reading" (device-level on/off) on supported iPhones; the exact iOS version of that toggle is **[UNCERTAIN]** (verify on-device against a supported iPhone).

### 3.3 NDEF payload requirements

The system inspects the tag's NDEF message for a URI record with:

- `NFCNDEFPayload.typeNameFormat` == `NFCTypeNameFormat.nfcWellKnown`
- `NFCNDEFPayload.type` == `"U"` (well-known URI record)

Multiple URI records → the **first** one wins. The URI must be **a universal link or a supported URL scheme**. Supported schemes: `http/https`, `mailto`, `sms`, `tel`, `facetime`, `facetime-audio`, Apple Maps (`maps.apple.com`), HomeKit accessory setup (`x-hm`). **"Background tag reading doesn't support custom URL schemes. Use universal links instead."** **[DOCUMENTED]**

For Flint this means: the sticker's NDEF record must be `https://<flint-domain>/<something>` and the app must claim that domain via Associated Domains (§5). A `flint://` custom-scheme sticker **will not** launch the app from background reading.

### 3.4 App configuration and delivery

- Enable **Associated Domains** capability → adds `com.apple.developer.associated-domains` entitlement + App ID capability; enter each universal-link domain. **[DOCUMENTED]** (also https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.associated-domains)
- Delivery: the system calls `application(_:continue:restorationHandler:)` with an `NSUserActivity` whose `activityType` is `NSUserActivityTypeBrowsingWeb` and whose **`ndefMessagePayload`** property carries the full `NFCNDEFMessage`. **[DOCUMENTED]** — https://developer.apple.com/documentation/foundation/nsuseractivity/ndefmessagepayload
- **[DOCUMENTED]** note: the fetched page marks `application(_:continue:restorationHandler:)` as deprecated. The scene-based equivalent `scene(_:continue:)` (UISceneSession activation / SwiftUI `.onContinueUserActivity(NSUserActivityTypeBrowsingWeb)`) is the modern handoff point. **[OBSERVED/COMMUNITY for the SwiftUI modifier name]** — verify in UIKit/SwiftUI docs during implementation.
- For non-background-tag `NSUserActivity` objects, `ndefMessagePayload` returns a single `.empty` payload — code must guard `typeNameFormat != .empty`. **[DOCUMENTED]**
- Apple explicitly instructs: "Not all devices support background tag reading, so be sure to provide the user the option to read tags directly from your app." **[DOCUMENTED]** — i.e., an in-app foreground session path must coexist.

### 3.5 Launch state when the app is cold-started by a background tap

**[OBSERVED/COMMUNITY]** — a background tap with the app terminated produces a normal universal-link launch: standard `didFinishLaunching` / scene `willConnect`, then `continue userActivity` (or scene `continue`) fires once the app is active; SwiftUI apps receive it via `.onContinueUserActivity`. The notification tap is the **required user interaction** before any UI appears — the app never silently launches. **[DOCUMENTED]** for the notification-tap gate; **[OBSERVED/COMMUNITY]** for exact SwiftUI routing details.

---

## 4. App lifecycle matrix (tap on a registered sticker)

| App/device state | Foreground Core NFC session (`NFCNDEFReaderSession`/`NFCTagReaderSession`) | Background tag reading (system) | Outcome for Flint |
| --- | --- | --- | --- |
| App foreground, unlocked | ✅ App-initiated session can poll, read, write, get UID | ❌ Disabled while a Core NFC session is in progress [DOCUMENTED] | In-app "Scan sticker" flow works |
| App foreground, no session started | ❌ Nothing is received — reading requires an **active session the app creates** (`begin()`); the system polls only for an initiated session | ✅ System still scans; notification appears on tap | Sticker tap routes through notification → app foregrounded via universal link |
| App background (suspended), unlocked | ❌ No session running; Core NFC cannot poll in background | ✅ Notification → tap → app foregrounded, NDEF delivered via `NSUserActivity` | Universal-link automation path works |
| App terminated | ❌ | ✅ Notification → tap → cold launch + `continue userActivity` | Works; requires domain + AASA + Associated Domains |
| Device locked (screen off/on), any app state | ❌ Session cannot be user-initiated; existing session is invalidated when app leaves foreground [OBSERVED/COMMUNITY] | ⚠️ Read happens but **system prompts to unlock before delivering data** [DOCUMENTED] | Automation requires one unlock gesture |
| Device booted, never unlocked | n/a | ❌ Disabled [DOCUMENTED] | No trigger until first unlock |
| Airplane mode | Session fails with `readerErrorRadioDisabled` [DOCUMENTED — error case] | ❌ Disabled [DOCUMENTED] | — |

**Be explicit:** foreground reading in Core NFC **always** requires the app to create and `begin()` an `NFCNDEFReaderSession` (NDEF path) or an `NFCTagReaderSession` (tag/UID path) while it is in the foreground. There is no API for an app to receive tag events without that. **[DOCUMENTED by API design; the one-session/FIFO rules]** https://developer.apple.com/documentation/corenfc/nfcreadersession-swift.class

**[OBSERVED/COMMUNITY]** — backgrounding the app invalidates the running session (commonly `readerSessionInvalidationErrorSessionTerminatedUnexpectedly` / `...UserCanceled`); not stated in the fetched pages. `NFCReaderError.Code` documents the error codes themselves (session timeout, user cancel, session terminated unexpectedly, system busy, radio disabled, security violation, unsupported feature, transceive errors). **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/nfcreadererror-swift.struct/code

---

## 5. Entitlements & Info.plist

| Key | Type | iOS | Purpose | Source |
| --- | --- | --- | --- | --- |
| `com.apple.developer.nfc.readersession.formats` | array of strings | 11.0+ | Required for `NFCTagReaderSession`. Documented possible value: **`TAG`** — "Allows read and write access to a tag using NFCTagReaderSession". Added by enabling "Near Field Communication Tag Reading" in Xcode capabilities. | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.readersession.formats **[DOCUMENTED]** |
| (same key) `NDEF` value | string | 11.0+ | Enables `NFCNDEFReaderSession`. The **current** entitlement page lists only `TAG`; `NDEF` remains the value present in Xcode-generated entitlements files for years. | **[OBSERVED/COMMUNITY]** — resolution: build an Xcode project with the capability and read the generated entitlements |
| `com.apple.developer.nfc.readersession.iso7816.select-identifiers` | array of strings (AIDs) | 13.0+ | Required for ISO 7816 tag delivery | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.readersession.iso7816.select-identifiers **[DOCUMENTED]** |
| `com.apple.developer.nfc.readersession.felica.systemcodes` | array of strings | 13.0+ | FeliCa system codes | same section **[DOCUMENTED]** |
| `NFCReaderUsageDescription` (`Privacy - NFC Scan Usage Description`) | string | 11.0+ | "You're required to provide this key if your app uses APIs that access the NFC hardware." Sample doc: "If the app attempts to read a tag without providing this key and string, the app exits." | https://developer.apple.com/documentation/bundleresources/information-property-list/nfcreaderusagedescription **[DOCUMENTED]** |
| `com.apple.developer.associated-domains` | array | — | Universal links (needed for background tag reading routing). Added via Xcode Associated Domains capability. | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.associated-domains **[DOCUMENTED]** |

- **Provisioning/App ID:** enabling the NFC Tag Reading capability "adds the NFC tag-reading feature to the App ID" and the entitlement to the file (official sample doc). **[DOCUMENTED]** — https://developer.apple.com/documentation/corenfc/building-an-nfc-tag-reader-app (with Xcode help link https://help.apple.com/xcode/mac/current/#/dev88ff319e7)
- **Unlike `family-controls`, the NFC entitlement is freely available** to all paid Apple Developer Program accounts via the Xcode capability toggle — no special Apple approval is documented for `TAG`/`NDEF`. **[OBSERVED/COMMUNITY]** (no restriction appears anywhere in the fetched entitlement docs; resolution: confirm during provisioning)
- **HCE/CardSession (`com.apple.developer.nfc.hce`, iOS 17+)** exists for card *emulation* (transmitting credentials to terminals) with restricted entitlements — **not relevant** to Flint's sticker-reading goal. **[DOCUMENTED]** — https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.hce
- **No `UIRequiredDeviceCapabilities` NFC value was verified.** The research brief mentioned "required-capabilities"; whether an `nfc` value exists in `UIRequiredDeviceCapabilities` is **[UNCERTAIN]** — resolution: fetch https://developer.apple.com/documentation/bundleresources/information-property-list/uirequireddevicecapabilities. Flint should not hard-require NFC anyway (§6: iPhone 7 gate).

---

## 6. Supported hardware

- **Background tag reading:** "iPhone XS and later support background tag reading." **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading
- **Core NFC generally:** "requires a device that supports Near Field Communication" — the docs deliberately avoid naming models; runtime gate is `readingAvailable`. **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc — first Core NFC-capable devices were iPhone 7 / 7 Plus (iOS 11). **[OBSERVED/COMMUNITY]**
- **Practical device floor for Flint's sticker feature:** iPhone XS or newer for background taps (i.e., 2018+); iPhone 7+ for in-app foreground scanning. **[DOCUMENTED + OBSERVED/COMMUNITY mix as above]**
- **Regional/carrier:** the fetched docs document no carrier dependency for tag reading. FeliCa reading is possible via `NFCFeliCaTag` + system-codes entitlement (relevant to Japan-market hardware). **[DOCUMENTED for the API]** — any claim that specific regional SKUs restrict third-party tag reading is **[UNCERTAIN]** (would need Apple support/regional docs).
- **Apple Watch:** Core NFC is not offered on watchOS (the framework's platform list contains only iOS/iPadOS/Mac Catalyst). **[DOCUMENTED — absence from platform list]** https://developer.apple.com/documentation/corenfc — a sticker tap cannot wake an Apple Watch app via Core NFC; the Shortcuts-on-Watch angle also has no NFC trigger. **[OBSERVED/COMMUNITY]**
- **Simulator:** Core NFC sessions do not work in the iOS Simulator; hardware required. **[OBSERVED/COMMUNITY]**

---

## 7. App Store review considerations

Source: https://developer.apple.com/app-store/review/guidelines/ (fetched 2026-11-14). **[DOCUMENTED]** for all guideline text below.

- **2.5.4** — "Multitasking apps may only use background services for their intended purposes: VoIP, audio playback, location, task completion, local notifications, etc." Background tag reading does **not** run *app* background services — it is an OS-level scan delivering a universal link through the standard `NSUserActivity` path. There is no guideline text prohibiting or requiring review approval for background tag reading, and the official Core NFC article instructs developers to support it. **Assessment [OBSERVED — from absence]:** shipping background tag reading is acceptable; it is a documented system feature (same routing as any universal link).
- **2.5.1** — public APIs only (Core NFC is public; no concern for Flint).
- **5.1.1(ii) Permission** — "Ensure your purpose strings clearly and completely describe your use of the data." `NFCReaderUsageDescription` must therefore genuinely describe why Flint scans tags (e.g., "Flint uses NFC to start a focus session when you tap your Flint sticker"), not boilerplate. **[DOCUMENTED guideline]**
- **5.1.1(iii) Data Minimization** — only request access relevant to core functionality. If Flint reads tag UIDs, it should justify/limit retention; storing a UID as a local sticker identifier is defensible for a local-first app but should be disclosed in the privacy policy. **[DOCUMENTED guideline + OBSERVED assessment]**
- **2.5.11** — SiriKit/Shortcuts guidance: sign up only for intents users would expect (Flint's session intents satisfy this).
- **2.5.14** — recording/logging user activity requires consent — relevant if tag scans were ever logged off-device (Flint: local-only).

---

## 8. Shortcuts / App Intents bridge

**[DOCUMENTED]** — Apple Support, "Add automations to Shortcuts on iPhone or iPad" (iOS 27 guide, fetched 2026-11-14): https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/ios

- **NFC is a first-class personal-automation trigger.** The documented list of automations that "can be run automatically" includes: Time of Day, Alarm, Sleep, Arrive, Leave, CarPlay, Email, Message, Transaction, Wi-Fi, Bluetooth, Apple Watch Workout, **NFC**, App, Airplane Mode, Do Not Disturb, Low Power Mode, Battery Level, Charger, Sound Recognition.
- Automations can run without confirmation: shortcut → Edit → Info → **Privacy → "Allow Running When Locked"**. **[DOCUMENTED]**
- **[OBSERVED/COMMUNITY]** — NFC automation setup requires the user to scan the tag once inside the Shortcuts editor (to register it); the trigger fires when the same tag is subsequently scanned **while the iPhone is in use** (same "in use" constraints as background reading; the tag scan itself does not happen with the device locked/screen-off). Resolution for the lock-state nuance: test on hardware with iOS 17/18/26.
- **Bridge to Flint:** a Shortcuts NFC automation whose action is any of Flint's existing **App Intents** (`StartSessionIntent`, `StartPomodoroIntent`, `StopSessionIntent`) gives tap-sticker → start focus session **without any Core NFC entitlement, without Associated Domains, without a website**. Flint already publishes `AppShortcutsProvider` (ios-app/Flint/Features/Shortcuts/FlintShortcuts.swift), so the actions appear in Shortcuts. **[DOCUMENTED that App Intents surface as Shortcuts actions — App Intents framework; OBSERVED/COMMUNITY for the exact picker flow]**
- **Limitations [OBSERVED/COMMUNITY]:**
  1. Entirely **user-configured** — no API for Flint to register NFC triggers programmatically; Flint can only ship instructions (onboarding/screenshots).
  2. The tag's identity/UID is **not** passed into the shortcut — the automation can't branch on *which* sticker unless the user builds separate automations per tag.
  3. One tag → one automation; running requires the Shortcuts process, and unconfirmed automations show a confirmation banner unless "run without asking" is enabled.
  4. If the sticker also carries a universal link claimed by an app, the background-reading notification may compete with the automation trigger (routing between the two is not documented — **[UNCERTAIN]**; test both on one sticker).
  5. No App Intents NFC *detection* trigger exists for third-party apps as of the fetched iOS 27 documentation (Flint cannot declare its own NFC automation trigger; only Apple's built-in ones are offered). **[UNCERTAIN for future iOS versions]**

---

## 9. Can Core NFC sessions run persistently in background?

**No — not as a first-class capability.** Findings:

- Only **one** reader session of any type may be active system-wide at a time (FIFO queue). **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/nfcndefreadersession
- Core NFC is **not available in app extensions**, so no extension can host a session either. **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc
- The documented session lifecycle is foreground, user-visible, with a system UI sheet; error codes cover `SessionTimeout`, `SystemIsBusy`, `SessionTerminatedUnexpectedly`. **[DOCUMENTED]** https://developer.apple.com/documentation/corenfc/nfcreadererror-swift.struct/code
- No API exists to start a session from the background, to keep polling without the system sheet, or to resume a session after backgrounding. **[DOCUMENTED by absence]** — the only "persistent" scanning the OS provides to *any* app is system background tag reading, whose delivery is gated on a notification tap (§3).
- `restartPolling()` permits a long-lived *foreground* session to scan repeatedly (single sheet, repeated tags). **[DOCUMENTED]**
- **[OBSERVED/COMMUNITY]** — apps that keep a session alive while backgrounded get it invalidated (typically `SessionTerminatedUnexpectedly`); there are no documented exceptions. iOS 17's `CardSession`/HCE is the only long-lived NFC mode and is for card emulation under restricted entitlements, not for tag polling. **[DOCUMENTED for HCE scope]** https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.hce

---

## 10. Implications for Flint (synthesis, not requirements)

1. **Two viable paths, one cheap and one fully native:**
   - **Shortcuts NFC automation → existing App Intents** — zero new entitlements, works today with `FlintShortcuts`, purely user-configured, no website/domain needed. Best fit for Flint's local-first/no-account posture. Limits: manual setup, no per-tag identity passed into the shortcut.
   - **Universal-link stickers (background tag reading)** — true one-tap OS experience but requires: an `https` domain the project controls + AASA file, Associated Domains entitlement on the App ID, NDEF URI stickers, iPhone XS+, and handling `NSUserActivityTypeBrowsingWeb` + `ndefMessagePayload` in the scene lifecycle. Adds a web dependency that must be reconciled with the local-first posture.
2. **If Flint needs sticker *identity*** (e.g., different stickers = different presets), only `NFCTagReaderSession` + `NFCMiFareTag.identifier` (iOS 13+) provides the UID — and only during an app-initiated foreground session; background taps deliver NDEF content only, so identity must be encoded in the **URL path** (e.g., `https://domain/s/<preset-id>`).
3. **NTAG215 works for everything** — NDEF write (sticker provisioning), background tap (URI record), foreground UID read, and even password/lock commands via `sendMiFareCommand` if needed.
4. **Locked-device UX:** every background path requires at least one user interaction (notification tap; unlock if locked). A "tap sticker while phone lies locked → session silently starts" experience is **not possible** on iOS.

## 11. Open uncertainties (explicit)

| # | Uncertainty | What would resolve it |
| --- | --- | --- |
| U1 | Exact iOS version background tag reading shipped (12.1 per community) | iOS release notes / WWDC18-19 session notes |
| U2 | iOS version of the Settings → General → NFC → "Background Tag Reading" toggle | On-device check on an XS+ |
| U3 | Whether `NDEF` remains a valid value of `com.apple.developer.nfc.readersession.formats` (current doc lists only `TAG`) | Xcode capability output on current Xcode |
| U4 | Whether `UIRequiredDeviceCapabilities` supports an `nfc` value | Fetch the `UIRequiredDeviceCapabilities` doc page |
| U5 | SwiftUI exact modifier routing for background-tap NDEF delivery (`.onContinueUserActivity`) in current iOS 26/27 | UIKit/SwiftUI doc fetch |
| U6 | Shortcuts NFC trigger behavior with device locked (does the scan register?) | Hardware test |
| U7 | Whether an AASA-claimed App Clip can be invoked by background tag reading | App Clip doc fetch / hardware test |
| U8 | App Review's stance on storing NFC tag UIDs locally | Apple privacy guidance fetch / review submission |
| U9 | Regional SKU restrictions on third-party tag reading (none found in docs) | Apple regional support docs |
| U10 | NTAG215 password commands over `sendMiFareCommand` in practice | NXP datasheet PDF fetch (blocked in this environment) / hardware prototype |

## 12. Source list

Apple developer documentation (all fetched 2026-11-14, current content):

- Core NFC framework overview — https://developer.apple.com/documentation/corenfc
- NFCNDEFReaderSession — https://developer.apple.com/documentation/corenfc/nfcndefreadersession
- NFCNDEFReaderSessionDelegate — https://developer.apple.com/documentation/corenfc/nfcndefreadersessiondelegate
- NFCReaderSession.readingAvailable — https://developer.apple.com/documentation/corenfc/nfcreadersession-swift.class/readingavailable
- NFCTagReaderSession — https://developer.apple.com/documentation/corenfc/nfctagreadersession
- NFCTag enum (cases + Ultralight sample) — https://developer.apple.com/documentation/corenfc/nfctag-swift.enum
- NFCNDEFTag — https://developer.apple.com/documentation/corenfc/nfcndeftag
- NFCMiFareTag (+ `.identifier`) — https://developer.apple.com/documentation/corenfc/nfcmifaretag
- NFCISO7816Tag (+ `.identifier`, AID select) — https://developer.apple.com/documentation/corenfc/nfciso7816tag
- Adding Support for Background Tag Reading — https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading
- Building an NFC Tag-Reader App (sample) — https://developer.apple.com/documentation/corenfc/building-an-nfc-tag-reader-app
- NFCReaderError.Code — https://developer.apple.com/documentation/corenfc/nfcreadererror-swift.struct/code
- Entitlement: readersession.formats — https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.readersession.formats
- Entitlement: iso7816.select-identifiers — https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.readersession.iso7816.select-identifiers
- Entitlement: associated-domains — https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.associated-domains
- Entitlement: nfc.hce — https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.hce
- Info.plist: NFCReaderUsageDescription — https://developer.apple.com/documentation/bundleresources/information-property-list/nfcreaderusagedescription
- NSUserActivity.ndefMessagePayload — https://developer.apple.com/documentation/foundation/nsuseractivity/ndefmessagepayload
- App Review Guidelines (2.5.4, 2.5.11, 5.1.1) — https://developer.apple.com/app-store/review/guidelines/

Apple Support (secondary, official):

- Shortcuts automations incl. NFC trigger — https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/ios

Secondary (clearly labeled):

- NXP NTAG213/215/216 datasheet (PDF; not fetchable in this environment) — https://www.nxp.com/docs/en/data-sheet/NTAG213_215_216.pdf
