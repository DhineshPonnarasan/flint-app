# NFC automation — App Store & Google Play compliance

**Agent 8 — Open-Source and Store Compliance Specialist.** Research-only artifact.
Scope: worldwide Apple App Store + Google Play distribution of Flint (iOS 16+, Android minSdk 23 / targetSdk 36), MIT-licensed, local-first, no accounts, no analytics, no production backend. Planned feature: NFC sticker taps trigger existing focus rules.

Legend: **[DOCUMENTED]** = sourced from official docs. **[ANALYSIS]** = author inference; verify before submission.

---

## 1. Apple App Review — relevant guidelines

Sources: Apple App Review Guidelines, https://developer.apple.com/app-store/review/guidelines/ (last updated 2026-10-16); Apple Developer documentation for CoreNFC and entitlements.

- **2.5.1 (public APIs)** [DOCUMENTED]: Apps may only use public APIs. CoreNFC is a public framework; private NFC APIs are prohibited. Mitigation: use `NFCTagReaderSession`/`NFCNDEFReaderSession` only; no reverse-engineered `CoreNFC` internals.
- **2.5.2 (self-contained bundle)** [DOCUMENTED]: No reading/writing outside the designated container; no downloading/executing code. NFC-triggered actions must run from the signed binary; no remote tag payload that alters functionality.
- **2.5.4 (background services intended purposes)** [DOCUMENTED]: Multitasking apps may only use background services for intended purposes (VoIP, audio, location, task completion, local notifications). **[ANALYSIS]** A background NFC-triggered launch that performs a focus action is not itself a "background service"; it is an event-driven launch. Keep the triggered work short and use a background task / local notification, not a long-running process, or risk 2.5.4 rejection.
- **2.5.9 (standard switches/native UI)** [DOCUMENTED]: Apps that alter/disable standard switches or native UI elements are rejected. NFC scan flow must not disable system NFC toggle or override system UI.
- **2.5.14 (consent for recording/logging)** [DOCUMENTED]: Explicit consent + clear visual/audible indication when recording/logging user activity. **[ANALYSIS]** If the NFC flow logs tap timestamps/UIDs, disclose and consent; local-only logging still triggers the spirit of 2.5.14.
- **5.1.1 (data collection & storage)** [DOCUMENTED]: Privacy policy link required in App Store Connect metadata and inside the app; must identify what data is collected, how, all uses, third-party sharing, retention/deletion, and consent withdrawal. Purpose strings must "clearly and completely describe" use. **[ANALYSIS]** Missing/inaccurate `NFCReaderUsageDescription` (Info.plist) causes a runtime crash on first scan and App Review rejection under 5.1.1(ii) (permission purpose strings) plus 2.1 (app completeness). Consequence of missing string: system terminates the app when CoreNFC session starts; reviewer sees a crash.
- **5.1.2 (data use and sharing)** [DOCUMENTED]: Data collected for one purpose may not be repurposed without consent; no surreptitious profiling. **[ANALYSIS]** Tag UID read for "trigger focus rule" must not be reused for analytics/identity.
- **Entitlement `com.apple.developer.nfc.readersession.formats`** [DOCUMENTED, Apple developer portal]: Required to use CoreNFC reader sessions; requested via Certificates, Identifiers & Profiles; approval is per-app and not automatic. Values: `NDEF`, `TAG` (native tag access incl. UID), `PACE`. **[ANALYSIS]** Flint needs `TAG` (for UID-based sticker identity) and possibly `NDEF`; request both. Until approved, CoreNFC sessions fail at runtime. Approval status must be verified before submission (same pattern as Family Controls entitlement already tracked in `docs/store/ios/review-notes.md`).
- **Background NFC tag reading** [DOCUMENTED, Apple]: iPhone XS+ only; system reads NDEF tags in background and launches the app via Universal Link/URL scheme. No entitlement beyond the formats entitlement; requires Associated Domains for Universal Links. **[ANALYSIS]** A background launch that silently performs a focus action is acceptable only if (a) the action is the user's configured rule, (b) the app shows a local notification/confirmation, and (c) it does not run unrelated background processes (2.5.4). Recommend foreground scan + explicit confirmation for v1 to reduce review risk; background launch as opt-in later.
- **Info.plist keys** [DOCUMENTED]: `NFCReaderUsageDescription` (string, required). Optional: `com.apple.developer.nfc.readersession.formats` declared in entitlements file, not Info.plist. **[ANALYSIS]** Also consider `NSUserTrackingUsageDescription` — not needed (no ATT/tracking).

## 2. Google Play

Sources: https://developer.android.com/develop/connectivity/nfc/nfc ; Play target API policy https://support.google.com/googleplay/android-developer/answer/11926878 ; sensitive permissions https://support.google.com/googleplay/android-developer/answer/16558241 ; accessibility declaration https://support.google.com/googleplay/android-developer/answer/10964491 ; Data Safety https://support.google.com/googleplay/android-developer/answer/10787469.

- **Permission** [DOCUMENTED]: `android.permission.NFC` is a **normal** permission (not runtime, not dangerous). Declared in manifest; no user grant prompt. Must also declare `<uses-feature android:name="android.hardware.nfc" android:required="false" />` if NFC is optional (recommended for Flint, so non-NFC devices can install).
- **Android 16 (API 36) behavior** [DOCUMENTED]: Scanning NFC tags storing web links triggers `ACTION_VIEW` instead of `ACTION_NDEF_DISCOVERED`; Android 17 surfaces an "open link" notification requiring explicit user interaction. **[ANALYSIS]** This changes how Flint's sticker tap can launch the app on Android 16+; design around `ACTION_VIEW`/deep links and test on API 36.
- **Android 17 (API 37) dispatch permission** [DOCUMENTED]: Activity handling NFC intents must be protected by `android.permission.DISPATCH_NFC_MESSAGE`; system won't dispatch to stopped (never-launched/force-stopped) apps.
- **NFC app allowlist (Android 16)** [DOCUMENTED]: First NFC intent triggers a user notification; users can disallow. Check `NfcAdapter.isTagIntentAllowed()`; prompt via `ACTION_CHANGE_TAG_INTENT_PREFERENCE`. Settings path: Settings > Apps > Special app access > Launch via NFC. **[ANALYSIS]** Flint must handle the disallowed state gracefully and not claim NFC "always works."
- **Data Safety form** [DOCUMENTED, Google]: Data processed only on-device is excluded from "collection." **[ANALYSIS]** NFC tag UID processed locally and never transmitted → not "collected" under Google's definition, but must be explained in the Accessibility declaration and privacy policy (consistent with how Flint already treats local foreground app/URL data in `docs/store/android/data-safety.md`). Do not mark NFC data as collected unless transmitted or shared with another app.
- **Background-start restrictions** [DOCUMENTED]: Android 12+ restricts starting activities from background; foreground services have background-start limits. **[ANALYSIS]** NFC-triggered launch is a legitimate user-initiated foreground transition (user taps tag), so an Activity launch is allowed; but if Flint instead starts an FGS from background, restrictions apply. Prefer launching the existing Activity and reusing Flint's enforcement path.
- **AccessibilityService disclosure** [DOCUMENTED, and already handled by Flint]: Flint ships an AccessibilityService (`FlintAccessibilityService`) with a dedicated prominent disclosure, `isAccessibilityTool=false`, no Settings/uninstall interception in submission builds. See `docs/store/android/accessibility.md`. **[ANALYSIS]** NFC feature must not change this declaration; if NFC adds any new data access, update the disclosure and demo video.
- **Target API** [DOCUMENTED]: New apps/updates must target API 36 from 2026-08-31. Flint already targets 36 (per `docs/store/android/target-api.md`). No change needed; re-verify merged AAB.
- **Play policies on modifying settings/usage** [DOCUMENTED]: Sensitive permissions policy restricts Accessibility use to disability assistance; Flint's Accessibility use is justified as foreground-app/URL detection with consent (already documented). NFC must not be framed as Accessibility; keep NFC on the standard NFC APIs to avoid expanding the Accessibility declaration scope.

## 3. Privacy

Sources: Apple 5.1.1/5.1.2 (above); Google Data Safety (above); Flint `docs/privacy-policy.md`.

- **Is reading an NFC tag "data collection"?** [ANALYSIS, honest]:
  - Apple 5.1.1(ii) requires consent for collecting user/usage data "even if considered anonymous." A tag UID read and stored locally to identify a sticker is user-associated data on device. Even though it never leaves the device, Apple's framing treats on-device collection as collection requiring consent + purpose string. **Conclusion:** treat NFC tag identifiers as collected (on-device) data: provide `NFCReaderUsageDescription`, disclose in privacy policy, and offer deletion (app data clear / uninstall).
  - Google: on-device-only processing is excluded from "collection" in Data Safety, but must be explained in policy and Accessibility declaration. Consistent with Flint's existing treatment of local app/URL data.
- **Is a tag UID a "persistent identifier"?** [ANALYSIS]: Yes — a tag UID is a hardware identifier that persists across reads and can identify a physical sticker/location. Apple Kids Category (5.1.4/1.3) treats persistent identifiers as personal data when combined with other data; Flint is not a Kids app, but the same caution applies. Do not use UIDs for cross-app tracking or profiling; use them only to map to a user-configured rule.
- **What the privacy policy must add** [ANALYSIS + documented Flint policy style]: a short subsection (iOS + Android) stating: NFC tap reads tag identifier (UID/NDEF) locally to trigger user-configured focus rules; identifier stored locally in app/app-group storage; never transmitted to Flint or third parties; reading stops when NFC feature disabled/uninstalled; deletion via OS app-data controls. Mirror the existing "iOS Screen Time and local storage" / "Android permissions and local processing" sections.
- **No production privacy policy URL yet** [DOCUMENTED repo fact]: `docs/privacy-policy.md` is a draft. A public URL is required for both stores before submission (Apple 5.1.1(i); Play listing). Must be published and linked in App Store Connect metadata and Play Console.

## 4. Open-source licensing

Sources: https://opensource.org/licenses/MIT ; react-native-nfc-manager repository (GitHub, MIT license); Android/iOS platform NFC APIs (platform SDKs, not redistributed).

- **react-native-nfc-manager** [DOCUMENTED, public repo]: MIT-licensed. However, Flint is native Swift/Kotlin; no RN dependency is needed or recommended. If considered, MIT is compatible with Flint's MIT license, but it adds a transitive dependency and a JS bridge — unnecessary complexity and review surface.
- **Native platform APIs** [DOCUMENTED]: iOS CoreNFC (Apple SDK, proprietary, not redistributed) and Android `android.nfc` (AOSP, Apache 2.0, part of the platform). No new third-party dependency required. **[ANALYSIS]** Prefer native APIs: smaller supply-chain surface, no license notices to add, matches Flint's MIT posture, avoids transitive license obligations.
- **Transitive dependency implications** [ANALYSIS]: Adding any NFC library would require license attribution in the app's "About"/credits and possibly in the store listing. Since native APIs suffice, no new attribution needed. If a third-party library is added later, run a license scan and update `LICENSE`/credits; MIT/Apache-2.0 are compatible with MIT, but GPL/AGPL would be incompatible.

## 5. Accessibility & UX compliance

Sources: Apple 2.1/4.x (above); Google accessibility declaration (above); Flint `docs/store/android/accessibility.md`; WCAG 2.1 (general).

- **Apple 2.1 (app completeness) & 4.x (design)** [DOCUMENTED]: App must be fully functional, accessible. VoiceOver support expected for non-gaming apps. **[ANALYSIS]** NFC scan flow needs: VoiceOver labels for scan button/state, non-visual confirmation (haptic + spoken announcement) of successful tap, clear error states when tag unreadable, and Dynamic Type support. Flint already has accessibility acceptance lanes (R8 in `review-notes.md`); extend to NFC flow.
- **Play accessibility** [DOCUMENTED]: AccessibilityService declaration; TalkBack compatibility. **[ANALYSIS]** NFC status/confirmation must be announced; do not rely on color alone.
- **Non-visual confirmation** [ANALYSIS]: Provide haptic feedback + VoiceOver/TalkBack announcement + on-screen text on successful tap; avoid sound-only cues.

## 6. Global distribution

Sources: Apple guidelines (above); Play target API (above); export compliance — Apple "Export compliance" / BIS EAR; Flint repo (no crypto in NFC plan).

- **Regional NFC norms/restrictions** [ANALYSIS, limited documentation]: NFC is hardware-dependent; some markets have lower NFC penetration. No country-specific legal prohibition on NFC features found in official docs reviewed. **[ANALYSIS]** Some Android OEMs/regions restrict NFC (e.g., certain budget devices); declare `uses-feature` optional and check runtime availability.
- **Localization** [DOCUMENTED Apple/Play general]: New user-facing strings must be localized for target storefronts; at minimum English + major markets. **[ANALYSIS]** NFC usage-description strings (`NFCReaderUsageDescription`) are user-facing and must be localized per locale.
- **Export/encryption** [DOCUMENTED Apple export compliance; ANALYSIS for HMAC]: NFC plan involves no cryptography. If Flint later signs tag payloads with HMAC, HMAC itself is not export-controlled in practice (mass-market crypto exemptions / EAR; Apple export compliance questionnaire "No" for standard crypto). **[ANALYSIS]** Verify at submission time via App Store Connect export compliance questionnaire; do not claim without checking. Android: no export declaration needed for NFC.

## 7. Review risk assessment

**What a reviewer will see:**
- iOS: an app with NFC entitlement request pending/approved; `NFCReaderUsageDescription` present; scan button; permission prompt; haptic/voice confirmation. Reviewer tests on NFC-capable device (iPhone XS+).
- Android: manifest with `android.permission.NFC`, optional `uses-feature`, intent filters; Play Console Data Safety "no collection"; Accessibility declaration unchanged.

**Rejection triggers (and pre-emption):**
1. Missing/inaccurate `NFCReaderUsageDescription` → crash + 5.1.1(ii)/2.1. Pre-empt: add accurate localized string.
2. Unapproved `com.apple.developer.nfc.readersession.formats` entitlement → CoreNFC fails at runtime. Pre-empt: request early; verify approval before submission (parallel to Family Controls process in `review-notes.md`).
3. Background NFC launch performing action without user-facing confirmation → 2.5.4/2.5.19 (hidden functionality). Pre-empt: foreground scan + explicit confirmation in v1; document in review notes.
4. Play: marking NFC UID as "collected" inconsistently, or failing to explain local processing → Data Safety rejection. Pre-empt: align with existing `docs/store/android/data-safety.md` pattern.
5. Play: expanding Accessibility declaration scope for NFC → sensitive-permissions rejection. Pre-empt: keep NFC on standard APIs; update declaration only if data access changes.
6. Private/undocumented APIs → 2.5.1. Pre-empt: CoreNFC public APIs only.

---

## Summary (≤500 words)

**Six highest-impact compliance requirements:**

1. **Apple entitlement approval** for `com.apple.developer.nfc.readersession.formats` (`TAG`/`NDEF`) must be requested and confirmed before submission; CoreNFC fails without it.
2. **`NFCReaderUsageDescription`** Info.plist string (localized) is mandatory and must accurately describe why NFC is read; missing it crashes on first scan and triggers 5.1.1(ii)/2.1 rejection.
3. **Privacy policy must be published at a public URL** and updated to disclose NFC tag identifiers (UID/NDEF) as locally processed data, with deletion path; required by Apple 5.1.1(i) and Play listing.
4. **Google Play Data Safety** must treat NFC data as not "collected" (on-device only) but explained in policy/declaration, consistent with `docs/store/android/data-safety.md`.
5. **Accessibility declaration stays scoped** — NFC uses standard `android.nfc` APIs; do not expand the AccessibilityService disclosure; handle Android 16 allowlist (`isTagIntentAllowed`) and disallowed state gracefully.
6. **Accessibility/UX** — VoiceOver/TalkBack labels, haptic + spoken confirmation of tap, Dynamic Type; extend Flint's existing R8 accessibility acceptance to the NFC flow.

**Genuine blocker:** Apple's NFC entitlement approval is an external, uncontrolled gate (same class as Family Controls). Until approved, iOS NFC cannot ship. Also, no production privacy policy URL exists yet — blocks both stores.

**What must be written down before submission:**
- Entitlement approval evidence (Apple) and Play Console declaration text.
- Localized `NFCReaderUsageDescription` strings.
- Privacy policy NFC subsection + published URL.
- Data Safety form answers (no collection; local processing) and manifest `uses-feature` optional.
- Review notes describing NFC flow, foreground-scan-first approach, and non-visual confirmation (extend `docs/store/ios/review-notes.md` and `docs/store/android/accessibility.md`).
- Native-API decision (no new dependency) recorded; no license/attribution changes needed.

[DOCUMENTED] vs [ANALYSIS] markers indicate source-backed facts vs. author inferences; verify inferences before submission.