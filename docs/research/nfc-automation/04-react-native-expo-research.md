# 04 — React Native / Expo as an NFC Path for Flint

**Research date:** 2026-11-14
**Scope:** Does React Native (RN) or Expo offer a first-party or well-supported NFC path that would let Flint implement NFC automation without writing native Swift/Kotlin? This is an evaluation of a *competing architecture*, not a proposal.
**Method:** repository inspection (`git status` first; read-only) + live HTTP retrieval of upstream sources (GitHub REST API, npm registry, Expo API, docs.expo.dev). No application source, dependency, or config was modified.

**Evidence markers:** `[DOCUMENTED]` = stated by an upstream official source (quoted/paraphrased from the cited URL). `[OBSERVED]` = directly measured from the live API/repo/npm response during this research. `[UNCERTAIN]` = plausible but not confirmed by a cited primary source.

---

## 0. Premise check — the project brief's "React Native + Expo" premise is REFUTED

The brief states Flint is React Native + Expo. **It is not.** Flint is two independent native apps in one monorepo. This is not an inference; it is directly observable.

| Claim | Finding | Marker | Evidence |
| --- | --- | --- | --- |
| Root `package.json` exists | **No.** The only `package.json` in the repo is `connected-services/package.json` — a Node/ESM Firebase-admin service (`firebase-admin` 14.5.0, `firebase-tools` 15.33.0), not a mobile app. No `package-lock.json` for any app, no `yarn.lock`, no `pnpm-lock.yaml`. | `[OBSERVED]` | repo root listing; `connected-services/package.json` |
| `app.json` / `app.config.js` / `eas.json` exist | **No.** Zero matches anywhere in the repo. | `[OBSERVED]` | recursive file search |
| `expo` or `react-native` dependency | **No.** Zero matches in any manifest, lockfile, or Gradle/Xcode build file. | `[OBSERVED]` | recursive grep for `\bexpo\b|react-native|@expo` across the repo |
| `Podfile` | **No.** No CocoaPods at all; iOS uses Swift Package Manager (`ios-app/Packages/FlintCore`) + XcodeGen. | `[OBSERVED]` | recursive file search |
| iOS build system | **Native Swift + SwiftUI**, XcodeGen spec `ios-app/project.yml`, host app `Flint` + 4 Screen Time extensions (`DeviceActivityMonitorExtension`, `DeviceActivityReportExtension`, `ShieldConfigurationExtension`, `ShieldActionExtension`) + `FlintWidgetsExtension`. 243 `.swift` files. | `[OBSERVED]` | `ios-app/project.yml`, `ios-app/Flint/Flint.entitlements` |
| Android build system | **Native Kotlin + Jetpack Compose**, Gradle Kotlin DSL (`android-app/settings.gradle.kts`, 26 `build.gradle.kts` files), multi-module (`core/*`, `feature/*`, `blocking/*`). 508 `.kt` files. | `[OBSERVED]` | `android-app/` tree |
| Architecture decision | **ADR-001** — "Build **native iOS (Swift + SwiftUI)** and **native Android (Kotlin + Jetpack Compose)** as two independent apps in one monorepo. Do **not** use React Native, Flutter, or Compose/KMP-shared UI for the core product." | `[DOCUMENTED]` | `docs/architecture/00-architecture-decisions.md` |
| ADR-001's own verdict on RN wrappers | RN screen-time wrappers (`react-native-device-activity`, `expo-app-blocker`) were *"rejected: they wrap the same native API we'd write anyway, add a bridge, and reduce control over the extension model. Useful as **references**, not a dependency."* | `[DOCUMENTED]` | `docs/architecture/00-architecture-decisions.md` (ADR-001) |

**Conclusion:** the brief's premise is wrong, and the repo already made (and recorded) the architectural decision that the rest of this document evaluates. This document therefore answers a counterfactual: *if* the team wanted RN/Expo for the NFC feature specifically, what would it cost and would it work?

---

## 1. Does Expo have first-party NFC support? — **No.** `[DOCUMENTED]` + `[OBSERVED]`

Checked the current SDK (58) explicitly rather than assuming:

| Check | Result | Source |
| --- | --- | --- |
| Expo SDK package list in the `expo/expo` monorepo | 125 packages under `packages/` (`expo-camera`, `expo-sensors`, `expo-device`, `expo-local-authentication`, `expo-secure-store`, …). **No NFC package of any kind.** | `[OBSERVED]` `https://api.github.com/repos/expo/expo/contents/packages` |
| Expo native-modules API for SDK 58.0.0 | 25 KB payload; the substring `nfc` **does not occur**. | `[OBSERVED]` `https://api.expo.dev/v2/sdks/58.0.0/native-modules` |
| Expo SDK docs index (latest = SDK 58) | The string `nfc` **does not occur** in `https://docs.expo.dev/versions/latest/`. | `[OBSERVED]` `https://docs.expo.dev/versions/latest/` |
| Expo SDK 58 changelog | The string `nfc` **does not occur** in the SDK 58 changelog. | `[OBSERVED]` `https://expo.dev/changelog/sdk-58` |
| Expo changelog index | The string `nfc` **does not occur**. | `[OBSERVED]` `https://expo.dev/changelog` |
| `docs.expo.dev` NFC doc pages | `https://docs.expo.dev/versions/latest/sdk/nfc/`, `/sdk/nfc-reader/`, `https://docs.expo.dev/sdk/nfc/` all return **HTTP 404**. | `[OBSERVED]` |
| npm `expo-nfc` | Exists but is a **name placeholder, not a module**: version `0.0.0`, created 2021-08-13, last modified 2022-05-01, single maintainer `tsapeta`, **no README, no repository field, no code**. It is not referenced by any Expo SDK. | `[OBSERVED]` `https://registry.npmjs.org/expo-nfc` |
| GitHub issues in `expo/expo` titled "NFC" | Only 2 ever, both unrelated/closed (POCO X3 NFC + Expo Go; `expo-barcode-scanner` disabling NFC). **Zero open `expo/expo` issues matching `nfc`.** | `[OBSERVED]` GitHub search API |
| Latest SDK | SDK **58** (`expoVersion ~58.0.25`, React Native 0.88.1, React 19.3.0), `expoGoSdkVersion 58.0.0`. | `[OBSERVED]` `https://api.expo.dev/v2/versions/latest` |

**Answer:** There is no `expo-nfc` and no equivalent in any current Expo SDK, and there is no signal of one on the roadmap. Any NFC in an Expo app is necessarily a **third-party native module** (or a custom local module).

---

## 2. `react-native-nfc-manager` — current status

**Repository note:** the project now lives at **`revtel/react-native-nfc-manager`**. The historically-cited `vinchinm/react-native-nfc-manager` path returns **HTTP 404** `[OBSERVED]`.

| Attribute | Value | Marker | Source |
| --- | --- | --- | --- |
| Latest release | **v4.2.0**, GitHub release published **2026-10-27T11:47:16Z**; npm `latest` = `4.2.0`, published **2026-10-27T11:47:11Z** | `[OBSERVED]` | GitHub releases API; `https://registry.npmjs.org/react-native-nfc-manager` |
| Release cadence | Very active in 2026: `4.0.0` (2026-10-09), `4.1.0` (2026-10-23), `4.2.0` (2026-10-27), plus `4.0.0-beta.0…11`. 140 npm versions total since 2017-07-20. | `[OBSERVED]` | npm registry `time` map |
| Last commit on `main` | `c44f7110` — **2026-10-27T12:38:09Z** ("Merge pull request #861 … docs-v4.2-entrypoints"). Repo `pushed_at` = 2026-11-13T16:52:55Z (PR #863 branch). | `[OBSERVED]` | GitHub commits API |
| Open issues | **1** (`#840 react-native-web-nfc-api`, opened 2026-09-07). Open PRs: **2** (`#862 feat(ios): add Swift Package Manager support`, 2026-11-04; `#863` dependency bump, 2026-11-13). `open_issues_count` on the repo = 3 (issues + PRs). | `[OBSERVED]` | GitHub search API |
| Stars / forks | 1,645 ★ / 349 forks | `[OBSERVED]` | GitHub repo API |
| License | **MIT** | `[OBSERVED]` | `package.json`, repo API |
| npm downloads | **223,413 / week** (2026-11-06 → 2026-11-12), vs `expo` at 16,452,421/week. | `[OBSERVED]` | `https://api.npmjs.org/downloads/point/last-week/...` |
| Peer dependencies | `react >=18.2`, `react-native >=0.76`, `@expo/config-plugins: *` (**optional** peer, meta-optional) | `[OBSERVED]` | `package.json` |
| New Architecture | v4 **requires RN 0.76+ with the New Architecture**. "React Native **0.82 and newer are New Architecture only**." Verified compiler baseline **RN 0.84**; RN 0.76.9 is the "codegen-and-native-build verified support floor". | `[DOCUMENTED]` | `docs/SUPPORT_POLICY.md` |
| New-arch / bridgeless known issues | `#833` "iOS: `getTag()` invokes its callback twice when no session is active, **fatal under the New Architecture**" — **closed 2026-10-03** (fixed). `#847` duplicate callbacks for mismatched iOS tag handlers — closed 2026-10-02. `#842` Android `getNdefMessage()` returned cached instead of live read — closed 2026-10-09. `#820` `MIFARE_BLOCK_SIZE` undefined crash — closed. | `[OBSERVED]` | GitHub issue search API |
| Expo support | Ships an **Expo config plugin** (`app.plugin.js`, included in the npm `files` list). Verified against **Expo SDK 57.0.31 / RN 0.86.3**, New Architecture, prebuild + custom Development Build. "Expo Go is unsupported because it cannot load this package's custom native module." | `[DOCUMENTED]` | `docs/SUPPORT_POLICY.md`, `docs/guide/expo.md` |
| Hosted EAS / App Store | **"Hosted EAS Build and App Store submission remain unverified by maintainers. Local builds do not establish those outcomes."** | `[DOCUMENTED]` | `docs/EXPO_TROUBLESHOOTING.md`, `docs/SUPPORT_POLICY.md` |
| Known Expo config hazards | `#753` plugin writing `buildscript.ext.compileSdkVersion` broke newer Expo layouts (fixed in v4 beta.10). `#778`/`#782` incompatible `@expo/config-plugins` versions (v4 uses an optional peer supplied by the host). `#782` React Native Directory metadata still does not mark the package New-Architecture-tested → `expo-doctor` warning. | `[DOCUMENTED]` | `docs/EXPO_TROUBLESHOOTING.md` |
| Known iOS submission hazard | `#805` — **App Store validation error about the NDEF reader-session entitlement**; workaround `includeNdefEntitlement: false` (TAG only), explicitly "not a guarantee of App Store acceptance". | `[DOCUMENTED]` | `docs/EXPO_TROUBLESHOOTING.md` |

### 2a. Config plugin: what it actually writes `[OBSERVED]` (`app.plugin.js`)

- **iOS Info.plist**: `NFCReaderUsageDescription` (default `"Interact with nearby NFC devices"`); optional `com.apple.developer.nfc.readersession.iso7816.select-identifiers` and `com.apple.developer.nfc.readersession.felica.systemcodes`.
- **iOS entitlements** (`withEntitlementsPlist`): adds **`NDEF`** and **`TAG`** to `com.apple.developer.nfc.readersession.formats` (dedupes; `includeNdefEntitlement: false` → `TAG` only). This is exactly the entitlement the brief names.
- **Android**: `AndroidConfig.Permissions.withPermissions` adds `android.permission.NFC`; `nfcPermission: false` uses `withBlockedPermissions` to strip the library-contributed permission.
- The plugin **does not** add Android intent filters or a foreground-service entry; the library's own `AndroidManifest.xml` contributes the permission and declares `<uses-feature android:name="android.hardware.nfc" android:required="false" />` `[DOCUMENTED]` `docs/guide/android.md`.

### 2b. Platform/technology matrix `[DOCUMENTED]` (`docs/reference/compatibility.md`)

| Technology | Android | iOS |
| --- | --- | --- |
| `Ndef`, `NfcA`, `IsoDep` | yes | yes |
| `NfcB`, `NfcF`, `NfcV`, `MifareClassic`, `MifareUltralight`, `NdefFormatable` | yes | **no** |
| `MifareIOS`, `Iso15693IOS`, `FelicaIOS` | **no** | yes |

The matrix is deliberately asymmetric: MIFARE tooling exists only on Android; ISO 7816 / ISO 15693 / FeliCa tooling only on iOS.

---

## 3. Other options

**(a) In-house Swift/Kotlin modules consumed via RN native modules.** Technically sound but strictly *more* work than the native path for a leaf feature: you would write the CoreNFC `NFCTagReaderSession` wrapper and the `NfcAdapter`/reader-mode wrapper **by hand**, then wrap them in a TurboModule spec, then bridge to JS. `react-native-nfc-manager` already is exactly this artifact, MIT-licensed and maintained — so writing it in-house buys nothing but a dependency swap. Writing the *native* half in-house (no RN at all) is strictly cheaper.

**(b) Expo dev-client / prebuild workflow.** `[DOCUMENTED]` `docs/guide/expo.md`: install the package, add the plugin to `app.json`, `npx expo install expo-dev-client`, `npx expo prebuild`, `npx expo run:ios --device` / `run:android --device`, `npx expo start --dev-client`. The docs are explicit that a **native rebuild is required** after any native dependency or plugin change; a Metro refresh cannot update the native bridge. `npx expo prebuild --clean` **regenerates** `ios/` and `android/` — i.e. any hand-written native file is destroyed on the next prebuild unless expressed as a config plugin. `[DOCUMENTED]` `docs/EXPO_TROUBLESHOOTING.md`.

**(c) EAS Build.** `[DOCUMENTED]` `https://docs.expo.dev/workflow/continuous-native-generation/`: *"If your project does not contain `android` and `ios` directories, Expo Build will run Prebuild to generate these native directories before compilation"* — so the config plugin (and therefore the NFC entitlement + Info.plist key) **is** applied in the cloud build. `[DOCUMENTED]` `https://docs.expo.dev/versions/latest/config/app/`: Expo app config supports `ios.entitlements` (arbitrary dictionary added to the app's native `*.entitlements` plist). Expo Build can also manage iOS provisioning profiles / distribution certificates `[DOCUMENTED]` `https://docs.expo.dev/build/introduction/`. **However**, the library's own maintainers state hosted EAS Build and App Store submission are *unverified* for this package `[DOCUMENTED]` `docs/EXPO_TROUBLESHOOTING.md`, and the `NDEF` entitlement has already produced an App Store validation error once (`#805`). Also note the CNG rule that EAS Build **skips** Prebuild if `ios/`/`android/` exist — i.e. adopting Expo does not remove the native directories, it adds a second owner of them.

---

## 4. Is one cross-platform library sufficient for foreground NDEF read + UID + write + lifecycle?

**Partly.** A shared JS API can hide the *scan lifecycle*; it cannot hide the *platform capability asymmetries*. Measured from the library's own source (`src/`, `ios/RNNfcManager.swift`, `android/.../Util.java`) `[OBSERVED]`:

**A shared JS interface would abstract:**
- Session lifecycle: `start()` → `requestTechnology(NfcTech.Ndef)` → `getTag()` → `cancelTechnologyRequest()`, with the library's own "await cleanup before the next request" contract (`docs/guide/reading-ndef.md`).
- NDEF record decoding into a common `{tnf, type, payload}` shape, plus `ndef-lib` helpers (`uriRecord`, `wifiSimpleRecord`, text/URI parsing).
- Technology selection, the `isSupported()` / `isEnabled()` preflight, and a partial error taxonomy (`src/NfcError.ts`).

**It would NOT abstract (these leak straight through):**
1. **Tag UID.** Android sets `json.put("id", bytesToHex(tag.getId()))` for *every* tag (`android/.../Util.java:199`). iOS sets `tagInfo["id"]` **only** for `MifareIOS`, `NFCISO7816Tag` and `NFCISO15693Tag` (`ios/RNNfcManager.swift:204/206/215`) — CoreNFC's `NFCNDEFTag` exposes **no identifier**. **A plain NDEF scan on iOS therefore has no UID**, while Android does. `[OBSERVED]` (source) / `[UNCERTAIN]` (Apple's platform contract was not separately re-verified against Apple's docs in this pass).
2. **Discovery metadata is mutually exclusive.** Android-only: `atqa`, `sak`, `dsfid`, `responseFlags`, `historicalBytes`, `hiLayerResponse`, `maxSize`, `isWritable`, `canMakeReadOnly`. iOS-only: `idm`, `systemCode`, `initialSelectedAID`, `applicationData`, `icManufacturerCode`, `icSerialNumber`. `[OBSERVED]` (`index.d.ts`, `docs/reference/api.md`).
3. **NDEF record `id` encoding differs**: Android = hex string, iOS = byte array (`index.d.ts:67`).
4. **Write semantics differ.** `ndefHandler.writeNdefMessage(bytes, {reconnectAfterWrite})` exists, but on Android a post-write read must happen in the **same connected session** (`ndefHandler.getNdefMessage()`), while `getTag()`/`getCachedNdefMessageAndroid()` return **discovery-time cached** data; on iOS the write is `NFCNDEFTag.writeNDEFMessage`. `[DOCUMENTED]` `docs/reference/api.md`.
5. **Adapter/lifecycle state.** Android exposes `isEnabled()`, `goToNfcSetting()`, `getLaunchTagEvent()`, and an `NfcAdapterStateChangedReceiver` (NFC-toggle events); **iOS `isEnabled()` returns `true` unconditionally** (`src/NfcManagerIOS.ts`). `[OBSERVED]`
6. **Antenna location** (`getNfcAntennaInfo()`) is **Android 14 / API 34+ only**; iOS has no equivalent. `[DOCUMENTED]` `docs/guide/android.md`.
7. **Technology set** is disjoint for MIFARE/ISO-15693/FeliCa (see §2b).

**Conclusion:** one library is sufficient to *call* NFC from one JS codebase, but it does **not** make NFC uniform. Any product requirement phrased as "scan a tag and learn its UID, then write to it" behaves differently on the two platforms — and **that difference is a property of the OS, not of RN, Expo, or the library.** An RN wrapper relocates the asymmetry; it does not remove it.

---

## 5. Honest cost of adopting RN/Expo for NFC **in this repository**

Flint today: an iOS app of 5+ native targets (host + 4 Screen Time extensions + WidgetKit) driven by XcodeGen, and an Android app of ~26 Gradle modules with an `AccessibilityService` + overlay + foreground-service enforcement stack. `[OBSERVED]`

To use `react-native-nfc-manager` in Flint you would have to:

1. **Stand up a JS runtime that does not exist.** Either convert a host app to RN (displacing SwiftUI/Compose UI that ADR-001 justifies on Screen-Time-extension grounds), or embed an RN island. `[DOCUMENTED]` ADR-001.
2. **Break the Screen Time architecture.** ADR-001 rejects RN precisely because the blocking engines have *"zero surface in common"* and the iOS `DeviceActivityReport` **must** be a SwiftUI extension. Adopting RN for NFC does not change that; it adds a runtime alongside it.
3. **Add a second toolchain + CI surface**: Node/Yarn, Metro, `expo prebuild`, `expo-doctor`, EAS CLI, an `eas.json`, and an app-config file — none of which exist today. Flint's gates are `make verify-ios` / `make verify-android` / `make selftest` over XcodeGen + Gradle + `scripts/`. `[OBSERVED]` `AGENTS.md`
4. **Hand native ownership to Expo prebuild.** `npx expo prebuild --clean` regenerates `ios/` and `android/`; every hand-edited native file must become a config plugin. `[DOCUMENTED]` CNG docs.
5. **Accept an unverified hosted path.** The library's own maintainers do not claim hosted EAS Build or App Store submission for it, and the `NDEF` reader-session entitlement has already produced an App Store validation error (`#805`). `[DOCUMENTED]`
6. **Lose direct control over capabilities.** Today Flint writes `ios-app/Flint/Flint.entitlements` and `ios-app/project.yml` by hand, reviewable in code review. Under CNG the entitlement becomes an app-config/plugin output, and the library's plugin writes **both `NDEF` and `TAG`** unless explicitly told otherwise.
7. **App size / startup.** RN + Hermes + Metro-linked JS adds a JS runtime to both binaries for a feature that needs no JS.
8. **ADR-001 divergence.** This must be re-litigated in the ADR log, against a decision that was already made on the strongest possible grounds.

**And what it buys: one leaf feature.** Foreground NDEF read + UID + write needs, natively:
- **iOS:** `NFCTagReaderSession` / `NFCNDEFReaderSession` + `NFCReaderUsageDescription` in Info.plist + `com.apple.developer.nfc.readersession.formats = [NDEF, TAG]` in the entitlements file + the Near Field Communication Tag Reading capability on the App ID/provisioning profile.
- **Android:** `NfcAdapter` + reader-mode/`NfcAdapter.enableReaderMode` (or `Ndef`/`NfcA` tech), `android.permission.NFC`, `<uses-feature android:name="android.hardware.nfc" android:required="false" />`, and (for tag-UID-only flows) no intent filter at all.

That is roughly 150–300 lines of Swift and 200–400 lines of Kotlin, entirely inside the existing build systems, entirely reviewable in the existing diff, with zero new toolchains, zero new build hosts, zero App-ID/App-Store-uncertainty beyond Apple's normal NFC entitlement (which every native NFC app already handles).

**Asymmetry:** 100% of the cost, ~0% of the benefit.

---

## 6. Expo Go limitations for NFC

- `[DOCUMENTED]` `react-native-nfc-manager` README: *"Expo Go cannot load this native module."* `docs/guide/installation.md`: *"Expo Go cannot load this native module. A native rebuild is required after installing the package or changing native configuration; refreshing Metro does not replace the binary."*
- `[DOCUMENTED]` `docs/guide/expo.md`: *"`react-native-nfc-manager` contains native code, so it **does not** work in Expo Go."*
- `[DOCUMENTED]` `docs/EXPO_TROUBLESHOOTING.md`: a missing native module (`NativeNfcManager` null) *"commonly means the app is Expo Go or a native binary built before installing/configuring the library."*
- `[DOCUMENTED]` Expo docs, `https://docs.expo.dev/get-started/set-up-your-environment/`: Expo Go is *"a playground app, so it's limited and not useful for building production-grade projects"*, whereas a development build *"Supports custom native modules."*
- `[DOCUMENTED]` Expo docs, `https://docs.expo.dev/develop/development-builds/introduction/`: a development build is *"essentially your own version of Expo Go where you are free to use any native libraries and change any native configuration."*
- `[OBSERVED]` The only Expo issue ever filed in `expo/expo` titled with "NFC" is `#23953 "POCO X3 NFC cannot run Expo Go"` (closed) — historical, device-specific.

**So: Expo Go is a hard no for NFC.** Any Expo-based NFC path requires a **development build** (local `expo run:*` or EAS), i.e. the native binaries that Expo was supposed to let you avoid. From that point on, Expo is only supplying config plugins, `expo-dev-client`, and Metro — while the NFC entitlement/manifest work still happens in native config.

---

## 7. Verdict

**REJECT React Native / Expo as an NFC implementation path for Flint.** Confidence: high.

1. **No first-party option.** Expo has no NFC module in SDK 58 or on the roadmap; `expo-nfc` on npm is an empty 2021 placeholder. Any Expo NFC path is a third-party native module.
2. **The third-party module is good but irrelevant here.** `react-native-nfc-manager` v4.2.0 is genuinely healthy (MIT, 1.6k★, 223k weekly downloads, 1 open issue, active Oct–Nov 2026 release train, New-Architecture-first, Expo config plugin shipped). It is a fine **reference implementation** — the same role ADR-001 assigned to `react-native-device-activity`. It is not a reason to adopt RN.
3. **Adoption cost >> feature cost.** Flint has no JS runtime, no JS build, no JS CI. Standing one up for a leaf feature means: new toolchain, new native-ownership model (prebuild), hosted-build dependency with explicitly unverified EAS/App-Store paths, an unresolved `NDEF`-entitlement submission hazard, extra binary size, and a direct contradiction of ADR-001.
4. **The hard parts are OS facts, not framework facts.** Tag UID availability on iOS NDEF tags, Android-only cached metadata, Android-only adapter-toggle state, disjoint MIFARE/ISO-15693/FeliCa technology sets, and iOS-vs-Android NDEF write/read timing are **identical under RN, Expo, or no framework at all**. Wrapping them in JS relocates the asymmetry; it does not remove it.
5. **The right sharing boundary is the protocol, not the runtime.** If the two native apps need to agree, share the *contract* — NDEF payload schema, session state-machine semantics, error taxonomy — as a written spec and mirrored native types (mirroring the existing `FlintCore` Swift package / shared Kotlin model approach), not a shared JS runtime.

**Recommendation for the actual feature:** implement NFC natively on each platform — iOS `NFCTagReaderSession` + `NFCReaderUsageDescription` + `com.apple.developer.nfc.readersession.formats` in `ios-app/Flint/Flint.entitlements` (XcodeGen already owns that file); Android `NfcAdapter` reader mode + `android.permission.NFC` + `<uses-feature … android:required="false"/>` in `android-app/app/src/main/AndroidManifest.xml`. Use `react-native-nfc-manager`'s iOS/Android source and docs as a **reference for API sequencing and cleanup discipline**, and reuse its documented lifecycle contract (await cancellation before the next request) in the native design.

---

## Sources

**Flint repository (local, read-only)**
- `docs/architecture/00-architecture-decisions.md` — ADR-001 (two native apps; RN/Flutter/KMP rejected; RN wrappers rejected as references-not-dependencies)
- `ios-app/project.yml`, `ios-app/Flint/Flint.entitlements`, `ios-app/Extensions/*/` — XcodeGen spec, host app + 4 Screen Time extensions + WidgetKit extension, current entitlements
- `android-app/settings.gradle.kts`, `android-app/app/build.gradle.kts`, `android-app/app/src/main/AndroidManifest.xml` — Gradle Kotlin DSL multi-module app
- `connected-services/package.json` — the repo's only `package.json` (Node/Firebase service)
- `docs/research/04-oss-landscape.md` — prior RN/expo-app-blocker/react-native-device-activity survey
- `docs/research/nfc-automation/10-app-store-play-store-compliance.md` — sibling research file in this directory (existence observed; its contents were not audited in this pass)
- `AGENTS.md` — current verification gates (`make verify-ios`, `make verify-android`, `make selftest`)

**Expo (first-party)**
- `https://api.expo.dev/v2/versions/latest` — SDK 58 = latest; RN 0.88.1
- `https://api.expo.dev/v2/sdks/58.0.0/native-modules` — no `nfc` in SDK 58 native modules
- `https://github.com/expo/expo/tree/main/packages` — 125 packages, no NFC package
- `https://docs.expo.dev/versions/latest/` — no `nfc` in the SDK API index
- `https://expo.dev/changelog/sdk-58`, `https://expo.dev/changelog` — no `nfc`
- `https://docs.expo.dev/versions/latest/config/app/` — `ios.entitlements` app-config key
- `https://docs.expo.dev/workflow/continuous-native-generation/` — Prebuild runs in EAS Build when `ios/`/`android/` are absent
- `https://docs.expo.dev/build/introduction/` — EAS Build credentials/provisioning
- `https://docs.expo.dev/develop/development-builds/introduction/` — development build vs Expo Go
- `https://docs.expo.dev/get-started/set-up-your-environment/` — "Expo Go … limited and not useful for building production-grade projects"; dev build "Supports custom native modules"
- `https://registry.npmjs.org/expo-nfc` — 0.0.0 placeholder, modified 2022-05-01
- GitHub issue search `repo:expo/expo NFC in:title` — 2 closed, 0 open

**react-native-nfc-manager (now `revtel/react-native-nfc-manager`)**
- `https://github.com/revtel/react-native-nfc-manager` — repo API (stars, forks, MIT, pushed_at)
- `https://github.com/revtel/react-native-nfc-manager/releases/latest` — v4.2.0, 2026-10-27
- `https://github.com/revtel/react-native-nfc-manager/commits?per_page=5` — last main commit 2026-10-27
- GitHub search API — 1 open issue, 2 open PRs; closed issues `#805`, `#815`, `#829`, `#833`, `#842`, `#847`, `#849`, `#851`, `#753`, `#782`
- `https://registry.npmjs.org/react-native-nfc-manager` — 4.2.0, publish dates, peer deps
- `https://api.npmjs.org/downloads/point/last-week/react-native-nfc-manager` — 223,413/week
- `https://raw.githubusercontent.com/revtel/react-native-nfc-manager/main/app.plugin.js` — Expo config plugin (iOS Info.plist, entitlements, Android permission)
- `.../main/package.json` — peer deps, `codegenConfig` (TurboModule), `files` incl. `app.plugin.js`
- `.../main/index.d.ts` — public API surface, platform-specific fields
- `.../main/docs/SUPPORT_POLICY.md` — RN 0.76+ New Architecture, RN 0.84 baseline, Expo 57.0.31 consumer, "Hosted EAS and App Store validation remain deferred"
- `.../main/docs/guide/expo.md`, `installation.md`, `android.md`, `ios.md`, `reading-ndef.md` — setup and lifecycle contracts
- `.../main/docs/reference/api.md`, `.../main/docs/reference/compatibility.md` — platform capability matrix
- `.../main/docs/EXPO_TROUBLESHOOTING.md` — Expo Go limitation, config-plugin conflicts, `#805` NDEF entitlement App Store error
- `.../main/ios/RNNfcManager.swift` (lines 204/206/215), `.../main/android/src/main/java/community/revteltech/nfc/Util.java` (line 199), `.../main/src/NfcManagerIOS.ts`, `.../main/src/NfcManagerAndroid.ts` — platform-specific `id`, metadata, and adapter-state behaviour
