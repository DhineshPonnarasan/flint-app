# 09 — QA & Compatibility: NFC Test Strategy and Device Testing Plan

**Agent:** 7 — QA and Compatibility Engineer
**Date compiled:** 2026-11-14
**Scope:** research/design deliverable only. No application source was modified, no test was
executed, no git action was taken. Every runnable row below starts `NOT RUN`; this document
designs where NFC tests plug in and what physical evidence is required — it records no run.
**Method:** direct repository reads (test tree, Makefile, workflows, scripts) plus the in-repo
NFC research docs, which carry their own fetched-source URLs. Live web fetch was denied in this
session (`webfetch: permission denied`), so every platform-behavior claim that Agent 2/5/10 did
not already fetch is labeled `[UNCERTAIN]` or `[OBSERVED/COMMUNITY]` and must be re-verified
against the cited source before a release claim depends on it.

**Repo checkpoint assumed:** merged `integration/v1` as indexed by
[docs/acceptance/v1-capability-ledger.md](../../acceptance/v1-capability-ledger.md)
(evidence checkpoint 2026-10-30, `6f1170b`), with `DEVICE-VERIFIED = 0` platform-wide.

---

## 0. Reading a status

Vocabulary is identical to the [capability ledger](../../acceptance/v1-capability-ledger.md) and
the [device acceptance plan](../../acceptance/device-acceptance-plan.md). A status applies only to
the evidenced slice of one row; expectation text is never a recorded observation.

- `NOT RUN` — designed but not executed (the state of every row in this document).
- `UNIT-TESTED` — cited JVM/XCTest logic tests pass; no OS/hardware behavior proven.
- `SIM-VERIFIED` — cited iOS simulator fixture presentation observed; no real NFC proven.
- `CI-EMULATOR-VERIFIED` — cited hosted Android emulator run exercised the stated **synthetic**
  flow; no real NFC radio proven.
- `DEVICE-PENDING` — implementation checks done; physical hardware acceptance remains.
- `DEVICE-VERIFIED` — physical hardware run with exact build/device/evidence.
- `BLOCKED` — cannot run until an open finding/feature is fixed; issue/PR linked.

**Hard rule, unchanged:** fixtures, unit suites, Robolectric, the iOS simulator and the Android
emulator can never upgrade an NFC row past `SIM-VERIFIED` / `CI-EMULATOR-VERIFIED`. Only a
physical run on the real sticker earns `DEVICE-VERIFIED`. No compatibility claim (device, OEM or
OS-version) may appear in any doc/store material without a `DEVICE-VERIFIED` row behind it.

## 1. What is being tested

The NFC trigger feature (per [07b Proposal B](07b-proposal-b.md), the selected Option-C native
design): register an NTAG215 sticker locally (hybrid identity = immutable 7-byte UID hash +
optional writable NDEF payload), then a tap resolves the registry → payload → a start/stop
descriptor that enters the **existing** rules pipeline:

- iOS: new `FlintSessionSource` case through `FlintShortcutsRunner.prepare/start` →
  `FlintSessionController.startBlockNow(...)` (see 07b §1.3.5).
- Android: one-shot `BlockRule` via `BlockRulesStore.startSessionIfIdle` /
  `ActiveRulesBridge` → `BlockDecisionEngine.decide` → Accessibility/overlay enforcement
  (see 07b §1.3.6).

New capabilities will require an ADR-012 amendment with corresponding PC cases and fixtures
(per `docs/architecture/protection-contract.md`: a change to one side requires an ADR amendment
plus corresponding fixtures). Until those PC IDs exist, rows below cite the nearest existing
PCs (PC-01/03 session start, PC-04–16 strict tiers, PC-59–60 recovery reachability, PC-61/73
truthful arming/health, PC-77 anti-bypass, PC-84 truthful history) as provisional mappings.

## 2. Where NFC tests plug into the existing infrastructure

### 2.1 iOS

| Surface | Today | NFC plug-in point |
| --- | --- | --- |
| Unit tests | `ios-app/Tests/` — 85 XCTest files, convention `Flint<Feature>*Tests.swift`, run by `make ios-test` (mirrors `.github/workflows/ios.yml`), collected in `make verify-ios` | New files: `FlintNfcPayloadTests.swift`, `FlintNfcRegistryTests.swift`, `FlintNfcTriggerAdapterTests.swift`, `FlintNfcDebounceTests.swift`. Pure-model code lives in the `FlintCore` package (`ios-app/Packages/FlintCore/Sources/FlintCore/`) so it is unit-testable without FamilyControls |
| Conditional compile | The strict rule engine is gated behind `#if canImport(FamilyControls) && canImport(DeviceActivity) && canImport(ManagedSettings)` (iOS-18-era API, per [01 audit](01-current-flint-architecture-audit.md) §2). App floor is iOS 16.0 | Core NFC APIs are iOS 11+/13+ and do **not** need that gate; the NFC payload/registry layer should stay unconditional so `make ios-test` compiles it on every CI runner. Only the trigger adapter that calls into the gated session authority may need the same `#if`; its injectable seam must be testable either way |
| Simulator fixtures | `scripts/ios-ui.sh` + `make ios-ui`, hosted in `.github/workflows/ios-ui.yml` (workflow_dispatch, disposable simulator, default/AX5 screenshots, a11y hierarchies, xcresult) | Payload-injection fixtures for post-scan presentation: register flow UI, "tag recognized" confirmation, unregistered/rejected/error states at default and AX5. These may earn `SIM-VERIFIED` only, exactly like the F03 PIN and SLEEP precedents |
| Debug seams | No NFC code exists today (verified: no CoreNFC/NDEF matches in app sources) | Any debug-only payload-injection seam must be compiled out of release builds, same boundary discipline as ADR-010/011 |
### 2.2 Android

| Surface | Today | NFC plug-in point |
| --- | --- | --- |
| JVM unit tests | Per-module `src/test` (`gradlew test` via `make android-test`; pure-Kotlin modules `blocking-engine` and `core-model` run the `test` task per the Makefile comment) | Payload codec → `core-model/src/test`; mapping/debounce → `blocking-engine/src/test` |
| Persistence tests | `core-datastore/src/test` (`EditorCommitmentStoreTest`, `ProtectionTransactionStoreTest`, real DataStore reopen patterns) | NFC registry store → `core-datastore/src/test`, including corrupt/unreadable reopen and versioned-migration tests |
| Robolectric | `src/testDebug` trees in `app`, `feature-*`, `blocking-overlay`, etc. | Dispatch glue in `app/src/test` with a synthetic `NdefMessage` intent (Robolectric ships an NfcAdapter shadow `[OBSERVED/COMMUNITY]` – verify at implementation) |
| Instrumented / E2E | `android-app/e2e` module (`-PflintE2E=true`), `scripts/android-e2e.sh`, hosted in `.github/workflows/android-e2e.yml` (API 36 emulator); release smoke in `android-release-smoke.yml`; `scripts/verify_instrumentation_result.py` for result parsing | Synthetic-dispatch E2E cases: forged/synthetic `ACTION_NDEF_DISCOVERED`/`ACTION_VIEW` intent → registry → session start → shield, reusing the existing E2E harness conventions |
| Scripts | `scripts/android-patha-verify.sh`, `android-pathb-verify.sh`, `android-boot-rearm-verify.sh`, `android-timechange-verify.sh`, etc. | A `scripts/android-nfc-dispatch-verify.sh` following the same provenance/selftest conventions for local synthetic-dispatch verification |

### 2.3 Testability classification (no hardware vs hardware)

| Component | Unit-testable with no hardware? | Harness | Notes |
| --- | --- | --- | --- |
| NDEF payload encode/parse (codec, version byte, bounds) | **Yes** | T0 JVM/XCTest | Pure functions; include fuzz corpus (§6) |
| Tag registry persistence (UID-hash → descriptor) | **Yes** | T0 + real-store reopen tests | DataStore / App-Group UserDefaults; corrupt/legacy/migration cases included |
| Mapping resolution (registry hit/miss/conflict → descriptor) | **Yes** | T0 | Injected registry |
| Debounce / idempotent replay of repeated taps | **Yes** | T0 | Reuses ledger operation-ID conventions (07b §1.3.9); N taps in window → one start |
| Rule-trigger adapter (descriptor → `startBlockNow` / `startSessionIfIdle`) | **Yes, with injected fakes** | T0 | Same discipline as existing session/arbiter adapter tests; proves wiring, not OS delivery |
| Disabled/deleted-rule gating before trigger | **Yes** | T0 | Negative tests |
| Core NFC session delegate glue (`NFCNDEFReaderSession`, `NFCTagReaderSession`) | **No** | T4 device only | Abstract behind an injectable session protocol; unit tests cover the protocol consumer, device covers the real delegate |
| iOS background tag reading (system → universal link → `ndefMessagePayload`) | **No** | T4 device only | System behavior; cannot be simulated |
| Android `NfcAdapter` / foreground dispatch / tech discovery | **No** | T4 device (synthetic intents possible on T1/T3) | Emulator has no radio (§3.2) |
| Android dispatch component with real system extras | Partial | T1 Robolectric synthetic; T4 real | Synthetic path must be distinguishable from a real read and absent from release |
| OEM NFC behaviors | **No** | T4 per-device rows | §5 case 20, §9 N-D10 |

## 3. Simulator and emulator limits for NFC (explicit)

### 3.1 iOS Simulator

- **Cannot:** run any Core NFC reader session; the simulator provides no NFC radio, so
  `NFCNDEFReaderSession.readingAvailable` is effectively false and any session invalidates
  immediately `[OBSERVED/COMMUNITY – Apple's simulator documentation does not state NFC
  support; re-verify on a current Xcode before implementation]`. Consequently: foreground scan,
  tag write, UID capture, real delegate callbacks and **all background tag reading** are
  device-only.
- **Can:** (a) unit-test all pure logic (§2.3); (b) present every post-scan state with an
  injected fixture payload via `make ios-ui` (`SIM-VERIFIED` at best); (c) partially exercise the
  universal-link route with `xcrun simctl openurl`, but the **NFC-delivered** `NSUserActivity`
  with a non-empty `ndefMessagePayload` cannot be synthesized in the simulator
  `[UNCERTAIN – verify; treat any simulator "background read" claim as invalid]`.
- Documented behavior being relied on (fetched by [02 iOS NFC research](02-ios-nfc-research.md),
  which preserves the Apple URLs): `readingAvailable` must be checked before every session
  (https://developer.apple.com/documentation/corenfc/nfcreadersession-swift.class/readingavailable);
  background tag reading is iPhone XS and later only, disabled in airplane mode, with a Core NFC
  session in progress, camera in use, Apple Pay in use, or before first unlock, and requires an
  unlock prompt on a locked phone
  (https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading);
  background delivery supports only http/https universal links (no custom schemes).
  Doc 02 records Core NFC listed for iOS/iPadOS/Mac Catalyst; **no shipping iPad is known to
  expose NFC reader hardware** `[UNCERTAIN – verify if an iPad is ever in scope]`.

### 3.2 Android emulator

- **Cannot:** the emulator provides no NFC hardware: the `android.hardware.nfc` feature is not
  present and `NfcAdapter.getDefaultAdapter()` returns null
  `[OBSERVED/COMMUNITY – Google's emulator feature matrix does not list NFC among emulated
  hardware; re-verify at https://developer.android.com/studio/run/emulator]`. Real system
  dispatch, foreground dispatch, tech discovery and tag writes are device-only.
- **Can (synthetic only, never a real-radio claim):**
  1. JVM/Robolectric construction of `NdefMessage`/`NdefRecord` and direct invocation of the
     dispatch handler with a synthetic intent (T1).
  2. Hosted emulator E2E delivering synthetic intents (`adb shell am start -a
     android.nfc.action.NDEF_DISCOVERED -d https://<flint-domain>/...`) — the activity
     resolves and the full registry→session→shield flow runs, but intent extras carry no
     genuine NDEF message; the harness needs an explicit debug-only seam or an
     instrumentation-only call path (T3). The synthetic path must never be reachable in release
     builds.
  3. **API-level dispatch behavior is still testable on the hosted API 36 emulator with synthetic
     intents**: Android 16 (API 36) dispatches NDEF tags holding web links as `ACTION_VIEW`
     instead of `ACTION_NDEF_DISCOVERED`, and Android 17 surfaces an "open link" notification
     requiring user interaction `[DOCUMENTED – captured with source URL in
     10-app-store-play-store-compliance.md, citing developer.android.com/about/versions/16/behavior-changes-16]`.
     Intent-filter design must cover `ACTION_VIEW` + custom deep link on API 36+ and
     `ACTION_NDEF_DISCOVERED`/`ACTION_TECH_DISCOVERED` below it.
- Consequence: every Android NFC row that mentions a real tag, real dispatch or OEM behavior is
  `DEVICE-PENDING` until §9 runs; the hosted E2E can only ever evidence the synthetic slice.
## 4. Test matrix

### 4.1 Tiers

| Tier | Where | What it can earn |
| --- | --- | --- |
| T0 — JVM/XCTest unit | `make ios-test`, `make android-test` (CI: `ios.yml`, `android.yml`) | `UNIT-TESTED` |
| T1 — Robolectric / `testDebug` / local instrumented synthetic-intent | `gradlew connectedDebugAndroidTest` locally; module `testDebug` trees | `UNIT-TESTED` / synthetic-only notes |
| T2 — iOS simulator payload fixtures | `make ios-ui`, `ios-ui.yml` | `SIM-VERIFIED` (presentation only) |
| T3 — hosted Android emulator E2E with synthetic intents | `scripts/android-e2e.sh`, `android-e2e.yml` (API 36) | `CI-EMULATOR-VERIFIED` (synthetic slice only) |
| T4 — physical device + real NTAG215 | §9 sequence, §10 stickers | `DEVICE-VERIFIED` (the only route) |

### 4.2 Representative device list (minimum for any compatibility claim)

Record the "Run once per exact build/device" provenance table from
[device-acceptance-plan.md](../../acceptance/device-acceptance-plan.md) for every device.

**iOS** (Core NFC reader: iPhone 7 and later; background tag reading: iPhone XS and later,
[DOCUMENTED per 02-ios-nfc-research.md §3.1](02-ios-nfc-research.md)):

| Device | Why | Must cover |
| --- | --- | --- |
| iPhone 8-class (oldest iOS 16.0-floor device) | floor OS + **no** background reading | foreground session path; graceful degradation when background reading is unsupported |
| iPhone XS-class | first background-reading generation | background delivery on an older OS build |
| Current flagship iPhone on current iOS | current-platform behavior | background reading, universal-link delivery, current OS quirks |
| (optional) one iPad | scope honesty | record NOT APPLICABLE/unsupported explicitly, do not infer |

**Android** (minSdk 23; "current major + a materially different OEM" per the acceptance plan):

| Device | Why | Must cover |
| --- | --- | --- |
| Stock Pixel, current Android (API 36) | stock baseline + Android 16 `ACTION_VIEW` dispatch change | full dispatch matrix |
| Samsung Galaxy, current One UI | largest OEM; NFC/quick-settings and battery skin differences | dispatch, OEM toggles, battery settings effect on cold dispatch |
| Xiaomi (HyperOS/MIUI) **or** Oppo (ColorOS) | materially different OEM per plan | same as above; OEM auto-start/battery-optimizer interference |
| Low-end API 23–25 device **with NFC hardware** | minSdk-23 floor | foreground dispatch on old APIs; many budget devices of this era lack NFC, so if none can be sourced, record the combination explicitly unavailable, never implied |
| One device per OEM with NFC toggled off in quick settings | negative path | §5 case 1 |

Repeat Android enforcement-adjacent rows on both dispatch contexts that exist for the feature
(the plan's Path A/Path B repetition rule applies only where NFC actually intersects them).

## 5. Lifecycle edge-case list

Every case lists the tier where it can first be evidenced honestly. "Required observation" is a
checklist, not a result. All rows start `NOT RUN`.

| # | Case | Required observation | First honest tier |
| --- | --- | --- | --- |
| 5.1 | NFC disabled (iOS Settings→NFC off / airplane mode; Android quick-settings NFC off) | feature shows a truthful unavailable state; no crash; no silent no-op; re-enable works | T0 gating logic + T4 |
| 5.2 | Unsupported device (no NFC: iPhone 7 and earlier, NFC-less Android) | `readingAvailable == false` / `getDefaultAdapter() == null` path hides or degrades the entry; no session attempt | T0 + T4 on listed devices |
| 5.3 | Unregistered tag tapped | no rule start; clear "tag not registered" affordance incl. registration prompt; no history event invented | T0 + T2 + T4 |
| 5.4 | Already-registered tag tapped while its rule/session is active | no duplicate start; idempotent replay (operation-ID conventions); no credit/pass/break charge | T0 + T4 |
| 5.5 | Duplicate registration (same UID re-registered; same payload on a second UID) | explicit re-bind/replace flow or refusal; registry never holds two live mappings for one UID | T0 + T4 |
| 5.6 | Invalid/malformed NDEF (wrong TNF, truncated record, wrong MIME type, zero-length) | reject with reason; nothing starts; no partial registry write | T0 + T4 |
| 5.7 | Malicious NDEF URL (non-Flint link, crafted deep link, open-redirect, percent-encoding games) | only the exact claimed Flint universal-link/URI pattern is honored; everything else treated as a foreign tag (5.3); custom schemes never execute in background `[DOCUMENTED: background reading ignores custom schemes]` | T0 + T4 |
| 5.8 | Partially written / corrupted tag (torn page write, bad CC, broken TLV) | parse/recover-or-reject per codec policy; hybrid UID identity still resolvable but an invalid payload never starts anything; the app does not hang | T0 + T4 |
| 5.9 | Rule deleted between registration and tap | no orphan session; truthful "rule no longer exists" path; registry entry not resurrected | T0 + T4 |
| 5.10 | Rule disabled at tap time | tap must not start it; no auto-enable; consistent with disabled-rule editor semantics | T0 + T4 |
| 5.11 | No network (airplane mode) | local-first: registration and tap→start fully work offline; iOS universal-link delivery itself must be verified offline on device `[UNCERTAIN – offline AASA/cold-delivery behavior; verify]` | T4 |
| 5.12 | App terminated / backgrounded | iOS: system notification → tap → unlock → delivery → session start (terminated is supported per Apple docs); Android: a real tag dispatch cold-starts the app; record cold-start latency | T4 |
| 5.13 | Device locked at tap | iOS: system prompts unlock before delivering data `[DOCUMENTED per 02 §3.2]`; Android: dispatch after unlock; nothing silently starts while locked | T4 |
| 5.14 | Rapid repeated taps (same tag, N taps in quick succession) | exactly one start within the debounce window; repeated taps do not extend/restart or double-charge; extra taps give idempotent feedback | T0 + T4 |
| 5.15 | Two tags in sequence | each resolves independently; the second tap never overwrites the first's in-flight start; session lifecycle ordering correct | T0 + T4 |
| 5.16 | Same tag bound on multiple devices | each device's local registry independently binds or ignores; no cross-device/sync claim; per-device behavior documented | T4 (two devices) |
| 5.17 | Tag reassigned (re-bound to a different rule) | old mapping replaced atomically; a stale NDEF override cannot resurrect the old rule; the next tap starts the new mapping only | T0 + T4 |
| 5.18 | App data cleared / reinstall | registry empty means the tag behaves as unregistered (5.3); no phantom session from stale OS state | T4 |
| 5.19 | App update / stored-registry migration | prior signed build updated: registry readable, idempotent migration, exact-version discipline per D14; corrupt/unreadable registry → repair/truthful state, no default start | T0 + T4 (aligned D14) |
| 5.20 | OEM-specific NFC behavior | OEM NFC toggles, dual-app cloning, aggressive battery managers killing cold dispatch; per-OEM rows in §9 N-D10 with exact model/OS/skin recorded | T4 |
| 5.21 | Rule execution failure (mapping resolves but the start refuses — e.g. no live detector per #173/#229, capacity refusal, authoring failure) | refusal surfaces truthfully; no partial start, no indefinite shield, no false success; draft retained | T0 (adapter) + T4 |

## 6. Security test plan

Aligned with the [threat model](06-security-threat-model.md). The ADR-012 posture applies: this
is a local-first convenience trigger, **not** an anti-tamper or cryptographic boundary; tests
must verify what is claimed and record what is not.

| # | Attack / case | Required observation | Tier |
| --- | --- | --- | --- |
| 6.1 | **Cloned tag: same payload, different UID** | UID binding rejects: two registry entries with identical payload bytes but different UID hashes resolve independently; the clone behaves as unregistered/foreign | T0 + T4 |
| 6.2 | **Cloned tag: same UID + same payload (full clone)** | indistinguishable from the genuine tag by design — must be documented as an accepted limitation, never claimed as detected | T0 (by construction) + T4 honestly documented |
| 6.3 | **UID match, payload mismatch** (a bound tag's NDEF rewritten by someone else) | payload-vs-registry conflict policy: no tier/duration escalation from a rewritten payload; Hardcore is excluded from tag-originated starts by design (07b §1.3.2) — verify a tag can never start Hardcore | T0 + T4 |
| 6.4 | **Oversized payload** (>491 B NDEF ceiling, >∼480 B safe target, >504 B user memory) | codec rejects with reason; the write path enforces a capacity check before writing; no truncation acceptance | T0 + T4 |
| 6.5 | **Fuzzed NDEF** | property-based/fuzz harness at the parser level: random TNF/type/length, 0xFF-length games, nested/truncated TLVs, reserved flag bits, record-count bombs; invariant: never crash, never start, never write the registry. A small sampled subset is additionally executed on physical stickers/device (T4) | T0 harness + T4 sample |
| 6.6 | **Trigger a disabled or deleted rule via a crafted tag** | refused; identical to 5.9/5.10 even with a validly-formatted payload | T0 + T4 |
| 6.7 | **Forged intent delivery, Android** | `adb shell am start -a android.nfc.action.NDEF_DISCOVERED -d https://<flint-domain>/...` (and the API-36 `ACTION_VIEW` variant) with spoofed/extraneous extras: the dispatch component must not trust intent-carried UID/payload without a real tag read; registry UID binding cannot be satisfied by an intent; the release build contains no synthetic-payload seam | T1/T3 + T4 |
| 6.8 | **Forged delivery, iOS** | universal link / `NSUserActivity` from a non-NFC source (pasted URL, Handoff): guard `typeNameFormat != .empty` before treating `ndefMessagePayload` as a tag `[DOCUMENTED per 02 §3.4]`; NFC-sourced and non-NFC-sourced activities are distinguished | T0 + T4 |
| 6.9 | **Payload/registry privacy** | NDEF payload contains no secrets/PII; the registry persists only a UID hash, never the raw UID (07b §1.3.1); no UID transmission (local-first) | T0 + source review |

## 7. Performance and battery

Targets are design targets; every number recorded must be a **measured** device observation
(the `Observed / latency` column), never an assertion.

| Aspect | Target | How measured | Tier |
| --- | --- | --- | --- |
| Tap → visible start confirmation (foreground reader session on iOS; foreground dispatch on Android) | ≤ ~3 s median, ~5 s worst, excluding OS-owned sheet-dismissal latency (Apple's system NFC sheet animation is not ours to gate) | manual stopwatch-class capture per run, N ≥ 10 samples per device; record median/worst | T4 |
| iOS background: notification tap → app delivery | measured and recorded, not gated (system-owned path) | per-device sample | T4 |
| Android cold dispatch (app terminated) → session start | measured; compare against the existing hosted first-visible bounds precedent | per-device sample | T4 |
| Debounce cost | the debounce window must not delay the first accepted start | unit-level timing assertion (T0) + device latency (T4) | T0/T4 |
| Reader-mode battery | v1 has **no** continuous reader mode and no NFC foreground service (07b: reader sessions exist only while user-initiated) — verify no new persistent consumer: no FGS, no always-on dispatch, dispatch disabled on pause | `adb shell dumpsys batterystats` / battery-historian delta and the iOS battery usage screen: ≥24 h app-idle with the NFC feature enabled vs baseline; record the delta percentage | T4 |
| Background reading impact (iOS) | system-managed; our obligation is to do nothing on delivery except the configured rule — verify no wake-lock/background work beyond the session start | per-device observation + source review | T4 |
| Write endurance sanity | registration writes are bounded (tag rewrite only on re-bind); no write loop on repeated taps | T0 logic + T4 observation on sacrificial stickers | T0/T4 |

OEM battery settings (default restrictions vs documented exemption) interact with cold dispatch;
that interaction is recorded under N-D10/N-D14 rather than promised.

## 8. Accessibility

Consistent with D20 in the device acceptance plan and the AX5 fixture precedents (#172 Android,
#223 iOS).

| # | Case | Required observation | Tier |
| --- | --- | --- | --- |
| 8.1 | VoiceOver through the iOS scan flow | the Apple-drawn system NFC sheet is OS-owned `[UNCERTAIN – verify on device; not our contract]`; everything **in-app** (register flow, confirmation, failure, unregistered prompts) is fully reachable and labeled; success/failure announced via `UIAccessibility.post(.announcement)`; no information conveyed by motion/visual-only cues | T2 fixtures + T4 |
| 8.2 | TalkBack through the Android registration and result screens | same expectations; success/failure announced via accessibility announcement APIs; system tag-discovery sound/vibration is not relied upon as the only cue | T1 + T4 |
| 8.3 | Non-visual confirmation on success/failure | explicit equivalent confirmation without any hold gesture (D20 rule); haptic feedback on success/failure respecting system haptics settings `[DEVICE-ONLY]` | T2 + T4 |
| 8.4 | Large text (AX5) and compact screens | register/confirmation/rejection states render correctly at AX5 — fixture evidence per `ios-ui` conventions; Android large-text emulator evidence per the #172 precedent | T2 + T3 |
| 8.5 | Reduced motion | scan success/failure animations honor reduced-motion settings | T2 + T4 |

## 9. Evidence conventions and ordered physical-device acceptance sequence

Status discipline (§0) plus the recording conventions from
[device-acceptance-plan.md](../../acceptance/device-acceptance-plan.md): sanitized run record,
exact build/device provenance, screenshots + accessibility trees for meaningful transitions,
actual latencies, evidence under `docs/verification/<platform>-device-<model>-<date>/`, and
ledger links required before any status upgrade.

**Stop rule:** stop the sequence on any P0 failure, restore commitments/OS access, retain
evidence, assign an owner. A `BLOCKED` row requires the blocking issue/PR and never a substitute
execution. The synthetic row (N-D11b) never upgrades to `DEVICE-VERIFIED`.

| Row | Priority | Case | Runnable action and required observation | Result | Observed/latency | Evidence | Failure/owner |
| --- | --- | --- | --- | --- | --- | --- | --- |
| N-D01 | P0 | **Safety first: a tag tap can never weaken a commitment** | With Hardcore active, a Harder wait pending, and a PIN/pass context active in turn: tap a registered sticker. No session start, no wait bypass, no pass/break/credit charge, and Hardcore never starts from a tag (6.3). Then tap a foreign/cloned tag. Same refusals. | NOT RUN | | | |
| N-D02 | P1 | Registration → tap round-trip (real sticker, both platforms) | Register one real NTAG215 per §10 identity checks; tap → the correct session starts; record tap→confirmation latency (N ≥ 10). Unregister; tap again → 5.3 behavior. | NOT RUN | | | |
| N-D03 | P1 | Unregistered / foreign tag | Tap a third-party or blank tag: no start, truthful prompt (5.3). | NOT RUN | | | |
| N-D04 | P1 | Disabled / deleted rule taps | Disable, then delete, a bound rule; tap each time; no start, truthful state (5.9/5.10). | NOT RUN | | | |
| N-D05 | P1 | App lifecycle delivery | App terminated, backgrounded and device locked in turn: iOS background notification → unlock → delivery; Android cold dispatch. Record delivery latencies (5.12/5.13). | NOT RUN | | | |
| N-D06 | P1 | Debounce and two-tag sequence | 5 rapid taps (one start, idempotent feedback); then two different tags in sequence (independent starts) (5.14/5.15). | NOT RUN | | | |
| N-D07 | P1 | Reassignment and duplicate registration | Re-bind a tag to another rule; a stale-payload tap starts the new mapping only; attempt duplicate registration → explicit replace/refusal (5.5/5.17). | NOT RUN | | | |
| N-D08 | P1 | Reinstall, data clear, update migration | Clear data/reinstall → tag unregistered. Update a prior signed release build with a populated registry (D14 conventions): registry survives; corrupt/unreadable → repair; no default start (5.18/5.19). | NOT RUN | | | |
| N-D09 | P1 | Offline | Airplane mode: registration and tap→start fully work; iOS universal-link offline delivery verified on device (5.11). | NOT RUN | | | |
| N-D10 | P2 | OEM/OS matrix | Repeat the N-D02/N-D05 core slice on every §4.2 device (Pixel / Samsung / Xiaomi-or-Oppo / low-end API 23–25 / iPhone floor + XS + current). Include the OEM NFC-off toggle and battery-optimizer effects on cold dispatch. Exact model/OS/skin recorded per device; unavailable combinations recorded explicitly. | NOT RUN | | | |
| N-D11 | P1 | Security on device | Cloned-UID-tag behavior (6.2, honestly documented), UID mismatch (6.1), rewritten payload (6.3), oversized payload (6.4) with real stickers/tags. | NOT RUN | | | |
| N-D11b | P1 | Synthetic dispatch security (Android) | 6.7 forged intents executed against device builds: the release build must refuse intent-only claims; the debug synthetic seam must be absent from release. Synthetic slice: `CI-EMULATOR-VERIFIED` at most. | NOT RUN | | | |
| N-D12 | P2 | Corrupted/fuzzed sample set on device | 6.5 sampled subset written to sacrificial stickers: torn-write/corrupt-CC cases; no hang, no crash, no start (5.6/5.8). | NOT RUN | | | |
| N-D13 | P2 | Accessibility | 8.1–8.5 with VoiceOver/TalkBack, AX5 and reduced motion; a11y trees captured for transitions. | NOT RUN | | | |
| N-D14 | P2 | Performance/battery | §7 targets: latency samples per device; ≥24 h battery delta with the feature enabled; no persistent consumer verified (no FGS, dispatch disabled on pause). | NOT RUN | | | |

Ordering rationale: N-D01 before everything because the trigger reaches the same enforcement
surface as the existing P0 cases; lifecycle and migration (N-D05–N-D09) before the OEM
matrix (N-D10) so a stock failure is found before OEM noise; security and accessibility after
the core flow is proven on at least one device per platform.
## 10. Must be tested with the actual NTAG215 stickers

The acceptance stock is the supplied sticker batch (NTAG215, ~504 B user memory, 135 pages
× 4 B = 540 B total, 7-byte factory UID; packaging "BQBIQT / BQ-215QBK... / 50" per
[05-ntag215-hardware-analysis.md](05-ntag215-hardware-analysis.md)). No NFC acceptance row may
run on development tags, keyfobs of other chips, or phone-emulated HCE targets; where a
sacrificial/development tag is used for a destructive case it is labeled as such and never
counts for a compatibility row.

**Identity verification (first use of every sticker, recorded per sticker ID):**

- Issue `GET_VERSION` over the tag and verify the chip is a genuine NTAG215: expected response
  `00 04 04 02 01 00 11 03`, where the product/storage byte `0x11` corresponds to the NTAG215's
  540 B / 135-page memory. `[OBSERVED/COMMUNITY – the GET_VERSION storage-byte mapping is
  the standard NTAG21x triplet (0x0F / 0x11 / 0x13 for 213 / 215 / 216); confirm against the NXP
  datasheet during device runs. Doc 05 flags the vendor authenticity of this batch as UNCERTAIN,
  and generic T2T-compatible clones are a real risk — GET_VERSION on the real batch is the
  decisive check.]`
- Verify the 7-byte UID is stable across repeated reads and sessions (identity binding depends
  on it; the UID bytes are factory-write-protected per the datasheet).

**Batch-specific cases to verify on the real stickers:**

| # | Case | Detail |
| --- | --- | --- |
| 10.1 | NDEF capacity round-trip | The CC declares a 496 B NDEF data area (8 B smaller than the 504 B user area); practical message ceiling ~491–493 B, safe target ≤ ~480 B `[CALCULATED per doc 05 §2.3]`. Write a maximal Flint payload, read it back, tap → correct start. |
| 10.2 | Factory-empty delivery state | A fresh sticker reads as valid empty NDEF (`03 00 FE 00` TLV at page 4); the registration write path handles the empty state without a format-dance failure. |
| 10.3 | Write-then-tap immediacy | A just-written sticker is immediately readable by both platforms (EEPROM write-to-read timing; some phones/platforms require re-presenting the tag). Record any re-present requirement as device behavior. |
| 10.4 | Torn write / partial page | Interrupt a write (remove mid-write) on sacrificial stickers: subsequent reads are rejected or repaired per codec policy; the registry UID remains resolvable but nothing starts from an invalid payload (5.8). |
| 10.5 | Locked / read-only sticker | `writeLock` (0→1, irreversible) or an AUTH0/password-protected sticker on a sacrificial unit: the rebind/write path reports failure truthfully and does not loop; a locked-but-registered tag still taps→start when its payload/UID are valid. **Lock tests consume irreversible bits — never run them on binding stock.** |
| 10.6 | Physical reliability | Sticker on metal / inside a wallet / through a case: read reliability and antenna detuning are real-world variables; record the observed success rate as UX evidence, not a gate. |
| 10.7 | Endurance spot-check | Bounded write-cycle sample on sacrificial stickers only; the 100,000-cycle datasheet rating is `[OBSERVED/COMMUNITY]` and is not verified by us — record that honestly. |
| 10.8 | Same-batch consistency | At minimum three stickers from the batch must pass N-D02 end-to-end before any "the stickers work" claim; one passing sticker is not a batch claim. |

**Payload budget rule for the codec (enforced in T0 tests):** the Flint payload must be designed
to fit within ~480 B total NDEF message size on NTAG215; oversized payloads are rejected before
any write attempt (6.4). If the codec is ever shared with smaller chips (NTAG213: 144 B user /
CC `E1 10 12 00`), capacity is checked against the CC value read from the tag, not a constant.

## 11. Status at this checkpoint

- All NFC rows in this plan: `NOT RUN`. `DEVICE-VERIFIED` NFC rows: **0** (platform-wide
  `DEVICE-VERIFIED` is likewise 0 per the ledger).
- Nothing in this document was executed; it contains no run results by construction.
- Open dependencies before any NFC row can run: the ADR-012 amendment with NFC PC cases; the
  design decisions in 07b (hybrid identity, payload format, integration points); NFC
  entitlement/Associated Domains provisioning tracked in the store-compliance doc.