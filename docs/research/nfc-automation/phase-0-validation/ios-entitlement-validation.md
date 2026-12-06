# iOS NFC entitlement validation — Phase 0

**Status: BLOCKED**
**Environment:** Windows 10/11 host (`win32`). **No Xcode, no `xcodebuild`, no `xcrun`, no `swift`, no macOS.**
**Method:** static repository inspection only. No file was modified.
**Date:** 2026-11-14

---

## 1. Environment capability

| Check | Result | Evidence |
| --- | --- | --- |
| `xcodebuild` available | **FAIL** | `Get-Command xcodebuild` → not found |
| `xcrun` available | **FAIL** | not found |
| `swift` available | **FAIL** | not found |
| `make` available | **FAIL** | not found (`Makefile` targets `ios-gen`, `ios-build`, `ios-test` therefore not runnable) |
| macOS / Xcode | **FAIL** | `Platform: win32`; `DEVELOPER_DIR` unset |
| Connected iPhone / iOS device | **FAIL** | `Get-PnpDevice` → no Apple/iPhone device present |
| iOS simulator | N/A | simulators cannot exercise NFC anyway (no radio) |

**Consequence:** every provisioning, capability and signing question below is **BLOCKED** on a
macOS + Xcode + Apple Developer account host. Nothing in this document claims entitlement approval.

---

## 2. Current iOS project configuration (verified from source)

### 2.1 Entitlements — `ios-app/Flint/Flint.entitlements`

The file contains **exactly two** entries:

```xml
<key>com.apple.developer.family-controls</key>   <true/>
<key>com.apple.security.application-groups</key> <array><string>group.com.flint.peakfocus</string></array>
```

| Required for the feature | Present? |
| --- | --- |
| `com.apple.developer.nfc.readersession.formats` | **FAIL — absent** |
| `com.apple.developer.nfc.readersession.iso7816.select-identifiers` | absent (not needed for NTAG215) |
| `com.apple.developer.nfc.readersession.felica.systemcodes` | absent (not needed) |
| `com.apple.developer.nfc.hce` | absent (not needed — card emulation is out of scope) |

**No NFC entitlement exists anywhere in the repository.** A repo-wide search for
`com.apple.developer.nfc` returns matches **only** inside `docs/research/nfc-automation/*` — i.e.
only in our own research prose, never in build configuration.

### 2.2 Info.plist / usage description

| Key | Present? | Evidence |
| --- | --- | --- |
| `NFCReaderUsageDescription` | **FAIL — absent** | repo-wide search returns matches only in research docs |

The host target uses `GENERATE_INFOPLIST_FILE: "YES"` with `info.properties` in
`ios-app/project.yml` (lines 60–73), so the string would be added either as
`INFOPLIST_KEY_NFCReaderUsageDescription` or under `info.properties`. **Neither is present today.**

> Per Apple's `NFCReaderUsageDescription` documentation (cited in `02-ios-nfc-research.md`),
> an app that reads a tag without this key **exits**. Missing it is both a runtime crash and an
> App Review risk under guidelines 5.1.1(ii) / 2.1.

### 2.3 Signing and provisioning

| Item | Finding | Status |
| --- | --- | --- |
| `ios-app/project.yml` | `CODE_SIGN_STYLE: Automatic`; `CODE_SIGN_ENTITLEMENTS: Flint/Flint.entitlements` (line 59) | PASS (wiring is correct) |
| `ios-app/Config/Signing.xcconfig` | Contains **no team and no identity** — comment states *"This file contains no team or identity"*, plus `#include? "Signing.local.xcconfig"` | **BLOCKED** — team lives in an untracked, owner-local override |
| `Config/Signing.local.xcconfig.example` | Template only | BLOCKED |
| `DEVELOPMENT_TEAM` | Not in the repository | BLOCKED — owner-only |
| Bundle ID | `com.flint.peakfocus` (`project.yml` line 55) | PASS — known; this is the App ID whose capability set must be checked |
| Deployment target | `deploymentTarget: iOS: "16.0"` (`project.yml` lines 18–19) | PASS — see §3 |

**The repository intentionally carries no signing identity.** Whether the App ID
`com.flint.peakfocus` has *any* capability other than Family Controls is therefore
**not determinable from this repository or this host.**

---

## 3. Core NFC availability vs. our deployment target

| Requirement | Value | Our value | Status |
| --- | --- | --- | --- |
| `NFCNDEFReaderSession` (NDEF read/write) | iOS 11.0+ | iOS 16.0 | **PASS** |
| `NFCTagReaderSession` (tag + UID access) | iOS 13.0+ | iOS 16.0 | **PASS** |
| `NFCNDEFReaderSessionDelegate` / `NFCReaderSessionDelegate` | iOS 11.0+ / 13.0+ | iOS 16.0 | **PASS** |
| Background tag reading | iOS 14.0+, iPhone XS+ | — | Not used in v1 (see `13-D10`) |
| App Clip / HCE (`com.apple.developer.nfc.hce`) | iOS 17+, restricted | — | Not required |

API levels are `[DOCUMENTED]` in `02-ios-nfc-research.md` with Apple source URLs; the deployment
target is `[VERIFIED]` from `project.yml`. **Core NFC is fully available at our iOS 16.0 floor.**

Note: `TARGETED_DEVICE_FAMILY: "1,2"` (iPhone + iPad). Core NFC is **iPhone-only**; iPad has no NFC
radio. The feature must therefore gate on hardware availability rather than OS version alone —
iPad is a supported *app* target that can never satisfy the *feature* precondition.

---

## 4. Entitlement assessment

| # | Question | Status | Evidence / reason |
| --- | --- | --- | --- |
| E1 | Is Core NFC API-compatible with our deployment target? | **PASS** | §3 — iOS 16.0 ≥ iOS 13.0 |
| E2 | Is the NFC capability declared in source entitlements? | **FAIL** | §2.1 — `Flint.entitlements` has only Family Controls + App Group |
| E3 | Is `NFCReaderUsageDescription` configured? | **FAIL** | §2.2 — absent; would terminate the app on first scan |
| E4 | Is `project.yml` able to carry both without hand-editing the `.xcodeproj`? | **PASS** | XcodeGen spec owns `Flint.entitlements` and `info.properties`; `make ios-gen` regenerates |
| E5 | Is a signing team configured in the repository? | **BLOCKED** | §2.3 — owner-local, untracked by design |
| E6 | Does App ID `com.flint.peakfocus` support `com.apple.developer.nfc.readersession.formats`? | **BLOCKED** | Requires Apple Developer portal / Xcode on macOS; not reachable from this host |
| E7 | Which values are offered — `NDEF`, `TAG`, or both? | **BLOCKED** | Research (`02`, open question U3) found current Apple docs list **`TAG`**; `NDEF`'s status must be confirmed in Xcode's capability UI |
| E8 | Will a provisioning profile include the capability? | **BLOCKED** | Follows E6/E7; profiles are regenerated by Xcode after the capability is enabled |
| E9 | Is App Store distribution approval obtainable? | **BLOCKED** | Approval is per-app and not automatic; precedent: `docs/store/ios/review-notes.md` records that **no entitlement request has ever been submitted** and that *"declaring the entitlement in source does not demonstrate distribution approval"* |
| E10 | Known rejection risk for this entitlement? | **FAIL (risk confirmed)** | `react-native-nfc-manager` issue #805 records an App Store rejection over `com.apple.developer.nfc.readersession.formats` (cited in `04-react-native-expo-research.md`) |

### Overall: **BLOCKED**

We **cannot** state that the Apple developer configuration supports the proposed implementation.
We also **cannot** state that it does not. Two independent blockers:

1. **Environmental** — no macOS/Xcode/portal access from this host.
2. **Configuration** — the entitlement and usage description are not present in the repository at all
   (expected: the feature has not been started), so there is nothing to approve yet.

**What would change this to PASS:** on a macOS host with the owner's Apple Account Holder access —
open the *Flint* target → Signing & Capabilities → confirm **Near Field Communication Tag Reading**
is selectable for App ID `com.flint.peakfocus` → record the generated
`com.apple.developer.nfc.readersession.formats` array → regenerate provisioning profile → run a
foreground read on a physical iPhone. That is Developer Action **A1** in `phase-0-blockers.md`.

---

## 5. What is *not* claimed

- No entitlement approval is claimed or implied.
- No provisioning profile was inspected (none exists in the repo; profiles are not committed).
- No iOS build, test or simulator run was performed (impossible on this host).
- No Apple account was accessed.
