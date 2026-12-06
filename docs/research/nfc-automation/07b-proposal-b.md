# Flint — Independent Architecture Proposal B (Agent 9)

**Agent:** Flint 40B Free (`flint-40b-free`) — Independent Principal Architect and Critical Reviewer
**Date:** Saturday, November 14, 2026
**Scope:** Research-only deliverable for the Flint NFC-sticker automation effort. Target path: `docs/research/nfc-automation/07b-proposal-b.md` (this document). No application source was modified, no git action was taken, no secret was read, and no other file was written. This agent did not read other agents' findings.

## Evidence basis

Web verification was **unavailable** in this session. Direct retrieval attempts against official documentation sources (`developer.apple.com`, `developer.android.com`, `nfc-forum.org`, `nxp.com`) failed (web fetch permission denied; in-app browser not connected; no usable web-search results returned). Consequently, **no source URL could be relied upon**, and no version-specific API or guideline number was confirmed online.

All repo-internal claims below come from direct source reads of this repository (with real file names and types). Where a statement about platform behavior is not directly evidenced in the repository, it is marked **[ANALYSIS]** (derived by reasoning from cited code) or **[UNCERTAIN]** (platform limit not verifiable in-session and requiring re-check against Apple Developer Documentation / Android developer documentation before implementation).

## PART 1 — Independent Architecture Proposal B

### 1.1 Framing correction: the brief's React Native + Expo premise is false

The submitted brief claims Flint is React Native + Expo. **This is false**, and I treat it as one of the brief's most important errors.

Direct evidence: `docs/architecture/00-architecture-decisions.md` (ADR-001, "Two native apps; no cross-platform framework for the core") records the decision to build **native iOS (Swift + SwiftUI)** and **native Android (Kotlin + Jetpack Compose)** as two independent apps, and explicitly rejects React Native, Flutter, and Compose/KMP for the core. The brief's own framing ("cross-platform library", "shared JS interface") is therefore misaligned with the repository from the start.

**Consequence for architecture:** any design built on a shared JavaScript/TypeScript layer, Expo module, or cross-platform NFC library is disqualified by the project's own ADR. The NFC trigger must be designed natively on both platforms and must enter the existing native rules pipeline.

### 1.2 Option evaluation (A / B / C) and choice

- **(A) Third-party library integration — rejected.** CoreNFC (Apple) and Android's first-party `NdefMessage` / `NfcAdapter` APIs are sufficient to read an NTAG215 NDEF message over ISO 14443-3A. A third-party NFC stack (NXP SDK, libnfc, nfcapade, etc.) would add native build weight, license friction and maintenance surface for a two-person OSS team. Not justified for v1.
- **(B) In-house shared interface with native Swift/Kotlin implementations — viable but heavyweight.** The required shared surface is small (a trigger descriptor + source/origin enums), and ADR-001 already prefers idiomatic native per platform. The abstraction cost exceeds the integration benefit at this stage.
- **(C) per-OS optimized native implementations behind a thin common contract — CHOSEN.** Minimal shared contract (small internal trigger type; reuse of existing source/origin enums), native readers on each OS, single existing enforcement path. Recommended.

### 1.3 Full end-to-end design

#### 1.3.1 Tag identification strategy (UID vs NDEF opaque ID vs hybrid)

**Chosen: hybrid — immutable UID as authoritative identity, writable NDEF as mutable configuration.**

First-principles argument: a physical NFC focus sticker must have a *stable physical identity* so the user can bind a rule once and re-bind later without re-scanning; meanwhile, user-intent customization (which saved group, duration, tier) is naturally *mutable data* that lives in writable tag memory.

- NTAG215: ISO 14443-3A, writable user memory (~504 bytes per task framing; exact NDEF capacity [UNCERTAIN] without device docs), 7-byte factory UID. UID is factory-programmed and treated as immutable physical identity; NDEF content is user-writable.
- **Hybrid design:** registry key = opaque hash of the 7-byte UID bytes (privacy-friendly, stable); per-tag override = optional NDEF custom application record.
- **Rejected alternatives:** UID-only (cannot express per-tag mutable customization cleanly) and NDEF-only (mutable data cannot serve as durable physical identity). Hybrid keeps identity authoritative and configuration mutable.

#### 1.3.2 NDEF payload format (byte-level)

Proposed custom MIME type: `application/x-flint-focus` with an NDEF **application record**.

Byte layout (proposal):
- byte 0: format version, `0x01`
- bytes 1–2: duration in minutes, unsigned big-endian; `0` = open-ended (Easy only)
- byte 3: break level enum; `0` = Easy, `1` = Harder (Hardcore excluded from tag-originated starts because it requires explicit user confirmation per ADR-012 §2)
- byte 4: flags / reserved

Alternative considered: NDEF text record (UTF-8) carrying a small JSON descriptor. The binary layout was preferred for deterministic parsing, but either is acceptable; the decision is an implementation detail.

#### 1.3.3 Registration flow

1. User action in app UI ("Register NFC tag").
2. App starts NFC read session (CoreNFC foreground scan on iOS; NDEF read via `NfcAdapter`/`NdefMessage` on Android).
3. Capture current tag UID + NDEF payload.
4. Write registry entry (UID hash → start descriptor) to local store.
5. Optionally write NDEF payload onto tag writable memory (NXP write capability; deferred to a follow-up milestone).
6. No backend; fully local.

#### 1.3.4 Local storage schema

- **iOS:** App Group container `group.com.flint.peakfocus` (`FlintGroupStore.appGroupID`), using `UserDefaults(suiteName:)` with keys such as `flint.selection`, `flint.sessions`, `flint.activeSession`, `flint.appGroups` (see `FlintGroupStore.swift`). Proposed new key: `flint.nfcTags` (JSON dictionary keyed by UID hash → descriptor).
- **Android:** local persistence in the `core/core-datastore` module (where `BlockRulesStore` lives), alongside Room/DataStore per ADR-002.

#### 1.3.5 Exact iOS integration point (where the NFC event enters the rules pipeline)

- Read: CoreNFC (`NFCReadingSession` / NDEF reader), App Group state.
- Start path: `FlintShortcutsRunner.prepare(_:source:requestID:controller:selectionResolver:)` → `FlintShortcutsRunner.start` → `FlintSessionController.startBlockNow(selection:duration:breakLevel:name:source:origin:ownerID:requestID:expectedRevision:replacing:confirmed:)`.
- Source: new `FlintSessionSource` case (e.g. `.nfc`); origin: existing `FlintSessionOrigin.automation` (already declared; currently exercised mainly through tests).
- Routing: route string e.g. `nfc.<uid>`; operation ID e.g. `nfc.<uid>.<duration>.<tier>` for idempotent replay.

#### 1.3.6 Exact Android integration point

- Read: Android `NdefMessage` (android.nfc) for NTAG215 NDEF.
- Start path: synthesize/lookup one-shot `BlockRule` using `BlockRule.SESSION_ID_PREFIX` (`"session-"`) with `expiresAtEpochMs` set → `BlockRulesStore.startSessionIfIdle(rule, nowEpochMs)` (core-datastore) → existing `BlockDecisionEngine.decide(foregroundPackage:foregroundUrl:activeRules:selfPackage:nowMinutesOfDay:weekday:nowEpochMs:)` (blocking-engine) → AccessibilityService / overlay enforcement (`FlintAccessibilityService`, `BlockScreenCoordinator`, `OrdinaryProtectionPolicy`, `GlobalRecoveryController`, `TimeLimitForegroundSession`, `blocking-resilience`).
- Alternative/adjacent bridge: `ActiveRulesBridge` (`android-app/app/src/main/.../ActiveRulesBridge.kt`) — NFC start should reuse the same "start Block Now" path used by the manual UI start.

#### 1.3.7 Lifecycle / background behavior handling

- iOS: background-capable start via App Intents with `openAppWhenRun = false` (`StartSessionIntent`), feeding the same `FlintSessionController` path that registers the `DeviceActivity` with the monitor extension. Stop route reuses the existing stop seam.
- Android: foreground service context for NFC read; session enforcement already runs through foreground services (existing patterns).

#### 1.3.8 Offline behavior

Fully local design; no network dependency. Offline tap → same local path; failures degrade to "open Flint".

#### 1.3.9 Dedup / debounce

Reuse the ledger operation-ID idempotency mechanism (`FlintSessionAuthority`: shortcuts within two minutes intentionally share one attempt; explicit IDs avoid ambiguity). NFC should use an explicit, deterministic operation ID so duplicate taps replay rather than double-start.

#### 1.3.10 Explicitly not built in v1

- NDEF write to tags (deferred).
- Cross-device tag registry sync / cloud backup.
- Multi-tag group mapping / advanced sharing.
- Android App Actions / Tasker / third-party assistant integration.
- Siri phrase authoring UI.
- Unlock / anti-removal behavior.
- Host Card Emulation, read-while-write.
- Multiple simultaneous sessions per tag.

## PART 2 — Critical Review

### 2.1 Registration approach

A local registry is **sufficient for v1 personal, single-device use** and consistent with Flint's local-first posture (ADR-002: no backend). What breaks: app uninstall/reinstall clears registry; per-device scoping means a tag registered on one device won't trigger another. Acceptable for personal v1, not for gifting/multi-device.

### 2.2 Platform implementation decisions (incl. background/terminated assumptions)

Background/terminated assumptions are the weakest part of the design. iOS background tag reading for third-party apps is **[UNCERTAIN]** here; Android requires an active foreground context. Even background starts cannot automatically complete Harder waits — the protection contract states background routes report `confirmation_required` and never complete automatically (`FlintProtectionPolicy.swift`).

### 2.3 Security assumptions

UID and writable NDEF must **never** be treated as authentication. They are trigger identifiers/config. Real authorization flows through the protection contract (Hardcore confirmation, Emergency Pass, break levels).

### 2.4 Third-party library choices / maintenance / license risk

Recommendation: none. First-party CoreNFC / Android SDK APIs. NXP SDK is proprietary; libnfc is GPL; nfcapade is Apache — all undesirable for a permissive OSS, no-paywall project. Avoiding third-party entirely minimizes risk.

### 2.5 Complexity and maintenance cost

Argument for simplest correct design: no new engine, thin adapter, reuse `FlintShortcutsRunner` + `BlockDecisionEngine` + ledger idempotency; no duplication of the rules engine.

### 2.6 Claims in the brief believed wrong

1. RN/Expo premise — false (ADR-001).
2. "Backend unavailable" edge case — moot for v1 (local-first, no backend, ADR-002).
3. Terminated-app NFC execution on each OS — likely not permitted/uncertain; iOS background tag reading uncertain, Android foreground context required.

## Conflicts with other research, to be reconciled

I have not read other agents' findings. My own flagged uncertainties that others should check:
- My belief that a **terminated app cannot be woken by an NFC tap on iOS** vs. Apple's documented **"background tag reading"** feature. To reconcile, each side needs confirmation: (a) whether Apple supports background CoreNFC reading for third-party apps (background session API / entitlements); (b) whether App Intents with `openAppWhenRun = false` can fire from background without a live app host; (c) the exact Android foreground-service-type and kill-behavior requirements for NFC.

## Sources

No URL could be successfully fetched in this session; none are relied on as verified. Candidate primary sources to re-check: Apple Developer Documentation (CoreNFC, App Intents, FamilyControls/DeviceActivity), Android developer documentation (NfcManager/NdefMessage, foreground service types), NXP NTAG documentation, nfc-forum.org.
