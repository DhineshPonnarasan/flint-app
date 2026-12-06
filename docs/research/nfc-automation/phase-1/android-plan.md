# Phase 1 — Android plan

**Status: PLAN ONLY.** No production file has been modified.
**Platform:** Kotlin / Jetpack Compose · `minSdk 23` · `targetSdk 36` · AGP 9.5.0 (built-in Kotlin — **do not** add `org.jetbrains.kotlin.android`).

---

## 1. Design summary

```
NfcAdapter.enableReaderMode(activity, callback, FLAG_READER_NFC_A, null)
   → onTagDiscovered(Tag)
   → Ndef.get(tag).ndefMessage            (NDEF only; no URI/AAR handling)
   → NfcPayload.decode(record)            (version + 16-byte token + flags)
   → NfcTagRegistry.lookup(token)         (local, allowlist-before-action)
   → NfcResolver.decide(...)              (state, debounce, idempotency)
   → SessionStarter.start(rule)           (EXISTING engine path)
        → EditorCommitmentStore.commitTimer(...)   [reuses Harder-wait / safety]
        → BlockRulesStore.startSessionIfIdle(...)
        → ActiveRulesBridge / EditorRulePublication
        → ActiveRulesHolder → BlockDecisionEngine.decide(...)
```

**No exported component. No manifest intent filter. No new engine.**

---

## 2. Exact files

### 2.1 New module `:core:core-nfc` (pure Kotlin, JVM-testable)

| File | Purpose |
| --- | --- |
| `android-app/core/core-nfc/build.gradle.kts` | Module build (mirror `core-model`) |
| `.../core/nfc/NfcPayload.kt` | 19-byte codec: `version`, 16-byte `token`, `flags`; strict bounds; rejects URLs/AAR/text by record type |
| `.../core/nfc/NfcTagRegistration.kt` | `tokenHex`, `alias`, `targetRuleId`/session params, `enabled`, `schemaVersion`, `uidHint` |
| `.../core/nfc/NfcTagRegistry.kt` | Registry interface (get/put/remove/list) — implementation-agnostic |
| `.../core/nfc/NfcResolution.kt` | `sealed` decision: `Execute`, `NoOpUnknown`, `NoOpDisabled`, `NoOpDeleted`, `NoOpDebounced`, `NoOpSessionActive`, `RefusedMalformed` |
| `.../core/nfc/NfcDebounce.kt` | 2–3 s per-token window; pure, clock-injected |
| `.../core/nfc/NfcSessionFactory.kt` | Builds a `BlockRule` with `BlockRule.SESSION_ID_PREFIX` + `expiresAtEpochMs` (mirrors `timerRule(...)` invariants) |
| `.../core/nfc/NfcCapability.kt` | Pure predicate over `hasFeature`/`adapterPresent`/`enabled` → `Available` / `NfcOff` / `Unsupported` |

### 2.2 `:core:core-datastore` (modified)

| File | Change |
| --- | --- |
| `android-app/core/core-datastore/src/main/kotlin/com/flint/peakfocus/core/datastore/NfcTagStore.kt` **(new)** | DataStore-backed `NfcTagRegistry`; JSON per tag keyed by token hash; schema version field |
| `.../core/datastore/DataStoreStores.kt` **(modify)** | Wire the store instance alongside existing stores |
| `.../core/datastore/InMemoryStores.kt` **(modify)** | In-memory twin for tests |

### 2.3 New module `:feature:feature-nfc` (Compose + Android APIs)

| File | Purpose |
| --- | --- |
| `android-app/feature/feature-nfc/build.gradle.kts` | Module build (mirror `feature-blocklist`) |
| `.../feature/nfc/NfcReaderModeController.kt` | `enableReaderMode` in `onResume`, `disableReaderMode` in `onPause`; API-24 `ignore()` guard; `TagLostException` handling |
| `.../feature/nfc/NfcViewModel.kt` | Orchestrates capability → scan → resolve → start; exposes UI state |
| `.../feature/nfc/NfcTagListScreen.kt` | List / enable / reassign / remove |
| `.../feature/nfc/NfcAddTagScreen.kt` | Explain → scan → verify write → alias → pick rule → confirm |
| `.../feature/nfc/NfcUnavailableScreen.kt` | Honest states: `Unsupported` vs `NfcOff` (distinct copy) |
| `.../feature/nfc/NfcStrings.kt` / `res/values/strings.xml` | All user-facing copy, localizable |
| `.../feature/nfc/NfcSessionStarter.kt` | The **only** place that calls the engine; calls `EditorCommitmentStore.commitTimer(...)` |

### 2.4 `:app` (modified)

| File | Change |
| --- | --- |
| `android-app/settings.gradle.kts` | `include(":core:core-nfc")`, `include(":feature:feature-nfc")` |
| `android-app/app/build.gradle.kts` | `implementation(project(":feature:feature-nfc"))` |
| `android-app/app/src/main/AndroidManifest.xml` | `<uses-permission android:name="android.permission.NFC"/>` and `<uses-feature android:name="android.hardware.nfc" android:required="false"/>`. **No NFC intent filter.** |
| `android-app/app/src/main/kotlin/com/flint/peakfocus/MainActivity.kt` | Navigation entry (hidden when capability != Available) |
| `android-app/feature/feature-blocklist/src/main/kotlin/com/flint/peakfocus/feature/blocklist/TimerModels.kt` | **Possibly none.** If `timerRule(...)` must be reused rather than re-implemented, promote the minimum shared factory to `core-model`; prefer `NfcSessionFactory` to avoid touching `feature-blocklist`. |

> **Preference:** do **not** modify `feature-blocklist`. Re-express the session-rule invariants in
> `NfcSessionFactory` and add a parity test against `timerRule(...)` expectations. If duplication
> becomes the greater risk, promote the factory instead — that is a review decision (D-04).

---

## 3. Stage detail

### S1 — Android NFC foundation and capability handling

**Goal:** the feature exists, is discoverable only when it can work, and never crashes.

| Item | Detail |
| --- | --- |
| Files | `settings.gradle.kts`, `core-nfc/{build.gradle.kts,NfcCapability.kt}`, `feature-nfc/{build.gradle.kts,NfcReaderModeController.kt,NfcUnavailableScreen.kt}`, `app/build.gradle.kts`, `app/src/main/AndroidManifest.xml`, `MainActivity.kt` |
| Dependencies | None new. Requires SDK platform 36 (present), AGP 9.5.0 (present). **No Kotlin Android plugin.** |
| Prerequisites | S2 contract not required for S1 (capability only) |
| Tests | `NfcCapabilityTest` (JVM): `Unsupported` when feature absent; `NfcOff` when adapter non-null + `isEnabled=false`; `Available` otherwise. Emulator: E-01…E-07 rerun against the real app. Robolectric for the Compose gate. |
| Physical hardware | **Not required** |
| Risks | Adding a module changes Gradle graph → `verify-android` drift; manifest merge conflicts with existing `<uses-feature>`; forgetting `required="false"` would hide Flint from Play on NFC-less devices |
| Rollback | Remove the nav entry (one line) or gate behind a `FlintPreferences` flag; modules can remain unused. No data migration involved. |
| Acceptance | App installs on emulator; entry point hidden; **no crash**; `getDefaultAdapter` never dereferenced unguarded (E-07 negative control still throws if the guard is removed, proving the test bites). |

### S2 — Tag payload and registration contract (shared with iOS)

| Item | Detail |
| --- | --- |
| Files | `core-nfc/{NfcPayload.kt,NfcTagRegistration.kt,NfcTagRegistry.kt,NfcResolution.kt,NfcDebounce.kt}`, `core-datastore/{NfcTagStore.kt,DataStoreStores.kt,InMemoryStores.kt}` |
| Dependencies | None |
| Prerequisites | Developer approval of the wire format (D-03) and the iOS-side `FlintSessionSource` change (D-05) |
| Tests | `C-01…C-09` equivalent JVM tests: token length, version rejection, registry round trip, mapping, unregistered, duplicate, malformed/fuzz, debounce, idempotent. Fixture vectors shared verbatim with iOS. |
| Physical hardware | **Not required** |
| Risks | Silent schema drift between platforms; storing a UID as if it were a secret |
| Rollback | Payload/registry are additive and unused until S3; delete module state. Registry stores its own `schemaVersion` so a future change can migrate. |
| Acceptance | `C-01…C-09` green; the same 19-byte fixture produces identical bytes on both platforms; unknown version fails closed. |

### S3 — Android integration with the existing session engine

| Item | Detail |
| --- | --- |
| Files | `feature-nfc/{NfcViewModel.kt,NfcSessionStarter.kt,NfcAddTagScreen.kt,NfcTagListScreen.kt}` |
| Dependencies | `core-datastore` (`EditorCommitmentStore`, `BlockRulesStore`), `core-model` (`BlockRule`) |
| Prerequisites | S1 + S2 green; a decision on D-04 |
| Engine path | `EditorCommitmentStore.commitTimer(rule, stamp, safety)` → `BlockRulesStore.startSessionIfIdle(rule, now)` (`BlockRulesStore.kt:46`) → `ActiveRulesBridge` → `BlockDecisionEngine.decide` (`BlockDecisionEngine.kt:27`) |
| Tests | `C-10`; Robolectric: starting a tag session produces a `BlockRule` with `session-` prefix and a future `expiresAtEpochMs`; `BlockDecisionEngine` returns `Block` for targeted apps; starting while a session runs is a no-op (`startSessionIfIdle` returns `false`); a Harder/Hardcore rule still honours existing wait/tier gates |
| Physical hardware | **Required for acceptance** (AR-04, AR-05, AR-06, AR-14, AR-12, AR-13) |
| Risks | **Highest-risk stage.** Accidentally bypassing `EditorSafety`/Harder-wait; creating a second session while one runs; NFC path landing in an exported component; a tag being able to end a commitment |
| Rollback | Feature flag off → entry hidden; the engine is untouched, so rollback is UI-only. Sessions created by tags are ordinary `session-` rules and expire normally. |
| Acceptance | One physical tap starts the mapped session and the targeted apps block; a second tap inside the debounce window does nothing; tapping while a session is active does nothing; **no tag can stop or weaken anything**; history records the session normally. |

---

## 4. Android-specific safety rules (must be enforced in code review)

1. **Start-only.** `NfcSessionStarter` exposes exactly one operation: start. No delete, no
   `endTimerSession`, no tier change, no enable/disable.
2. **No exported surface.** Verify the merged manifest contains **zero** NFC intent filters and no
   NFC-related exported component.
3. **Null guard everywhere.** `getDefaultAdapter` result must be checked; E-07 proves the unguarded
   call throws.
4. **Never trust the tag.** Accept exactly one MIME record; reject everything else without opening
   it; cap payload length; never parse a URI.
5. **`ignore()` is API 24.** On API 23 use the app-side time gate only.
6. **Reader mode lifecycle bound.** `onResume`/`onPause`, always paired; never a background service.

---

## 5. Android tooling note (carried correction)

| Claim | Corrected position |
| --- | --- |
| "JDK 21 required to build NFC code" | **False.** An offline `Gradle 9.8.2 + AGP 9.5.0` build succeeded on **JDK 17**. JDK 21 matters for **Flint's own `verify-android` gate**. |
| "Add the Kotlin Android plugin to the new module" | **Do not.** AGP 9.5.0 has built-in Kotlin; adding `org.jetbrains.kotlin.android` fails with *"Cannot add extension with name 'kotlin'"*. |

---

## 6. Android hardware requirement summary

| Work | Emulator | Physical phone |
| --- | --- | --- |
| S1 capability/no-NFC behaviour | ✅ sufficient | recommended |
| S2 codec/registry/resolver | ✅ JVM only | not needed |
| S3 acceptance | ❌ insufficient | **required** |
| `GET_VERSION` / NDEF round trip | ❌ impossible | **required** |
| Locked/background/OEM behaviour | ❌ impossible | **required** |
