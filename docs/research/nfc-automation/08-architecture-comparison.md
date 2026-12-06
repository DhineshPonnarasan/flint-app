# 08 — Architecture comparison

Research-only. Scores are the coordinator's synthesis of agents 1–9; evidence lives in the
companion documents. Nothing here is implemented.

## 8.1 The three candidate architectures, honestly framed

The brief proposed three starting points. Two of them are **disqualified by the repository itself**
before any scoring is done:

| Brief's architecture | What it actually means for Flint | Verdict |
| --- | --- | --- |
| **A.** Cross-platform React Native/Expo integration using an established NFC library | Requires *adopting* React Native + Expo for an app that is Swift/SwiftUI + Kotlin/Compose, with no root `package.json`, no `app.json`, no `Podfile`, and an ADR that explicitly forbids it. | **Eliminated** — see §8.3 |
| **B.** Shared React Native NFC interface with native Swift/Kotlin implementations | Same RN adoption cost as A, plus a bridge layer, to abstract a surface that is *smaller* than the abstraction itself. | **Eliminated** — see §8.3 |
| **C.** Hybrid approach optimized for each OS, using native platform capabilities where necessary | CoreNFC on iOS, `NfcAdapter`/`NdefMessage` on Android, behind one thin internal contract. Matches ADR-001. | **Selected** |

Because the repository is native, the *real* decision space inside C is which native mechanism each
platform uses, and whether any third-party code is pulled in:

- **C1 — pure first-party platform APIs, no new dependency.** (Chosen.)
- **C2 — third-party native/JS NFC library.** Evaluated below and rejected.
- **C3 — heavy shared abstraction (own cross-platform NFC layer with duplicated native engines).**
  Rejected as over-engineering for a two-person team.

## 8.2 Weighted comparison matrix

Weights reflect a two-developer, local-first, worldwide-distribution product where *reliability and
low maintenance* dominate. Scale 1–5 (5 = best).

| Criterion | Weight | A: RN/Expo + library | B: RN shared interface + native | C1: per-OS native, first-party APIs | C2: native + 3rd-party lib |
| --- | --- | --- | --- | --- | --- |
| Reliability (tap actually fires the rule) | **15%** | 2 | 3 | **5** | 4 |
| iOS compatibility | 8% | 3 | 3 | **5** | 4 |
| Android compatibility | 8% | 3 | 3 | **5** | 4 |
| Background / lifecycle honesty | 8% | 2 | 2 | **4** | 4 |
| Development complexity | 10% | 1 | 2 | **4** | 4 |
| Maintainability (2-dev, 5-yr horizon) | **12%** | 1 | 2 | **5** | 3 |
| Dependency risk | **10%** | 1 | 2 | **5** | 2 |
| Security | 8% | 3 | 3 | **4** | 3 |
| Offline support | 5% | 4 | 4 | **5** | 5 |
| Performance / battery | 5% | 3 | 3 | **5** | 4 |
| App Store compatibility | 4% | 2 | 2 | **4** | 3 |
| Google Play compatibility | 3% | 4 | 4 | **5** | 4 |
| Open-source sustainability / license | 3% | 3 | 3 | **5** | 3 |
| **Weighted total (out of 5)** | 100% | **2.15** | **2.65** | **4.75** | **3.55** |

Expo compatibility is not scored separately for A/B because it is a *precondition* they cannot meet
in this repository (§8.3); it is folded into development complexity and dependency risk.

### Why the winners win

- **C1 (4.75)** adds zero dependencies, is the only option where the hard OS problems are addressed
  directly instead of through a bridge, and its "complexity" is a single small module per platform
  plus one enum case each side. It is also the only option that is *testable with the tools the repo
  already has* (JVM unit tests on Android, XCTest on iOS) without standing up a JS toolchain.
- **C2 (3.55)** is functionally fine but inherits a maintenance surface for a feature whose real
  difficulty is *platform behavior*, not code volume — the library cannot remove iOS's
  notification-gated background reading or Android's locked-screen `DISPATCH_FAIL`.
- **A (2.15) / B (2.65)** score worst on the two criteria that matter most for a 2-person team
  (maintainability, dependency risk) because they require creating an entire second toolchain,
  CI path, and build system that the project does not have today.

## 8.3 Evidence for eliminating A and B

Verified by Agent 4 (`04-react-native-expo-research.md`) and independently by Agent 9:

1. **No RN/Expo exists.** No root `package.json`; the only one is `connected-services/` (a Node
   service); no `app.json`/`app.config`/`eas.json`; no `Podfile`; zero `expo`/`react-native`
   matches in any manifest or build file. `docs/architecture/00-architecture-decisions.md` ADR-001:
   *"Do not use React Native, Flutter, or Compose/KMP-shared UI for the core product."*
2. **Expo has no first-party NFC module.** 125 Expo packages, none NFC; the Expo SDK native-modules
   list contains no `nfc`; `docs.expo.dev/.../sdk/nfc/` → 404; npm `expo-nfc` is a `0.0.0`
   placeholder. **Expo Go cannot load NFC code at all.**
3. **`react-native-nfc-manager`** (revtel, MIT, v4.2.0 published 2026-10-27, 1 open issue — healthy)
   would still require RN 0.76+ New Architecture, a development build, and `prebuild` regenerating
   `ios/`/`android/`. Maintainers state hosted EAS Build and App Store submission are **unverified**,
   and issue #805 records an **App Store rejection over the `NDEF` reader-session entitlement**.
4. **A bridge cannot fix the real problems.** The library itself exposes different fields per OS
   (Android always returns a UID; iOS sets `id` only for Mifare/ISO7816/ISO15693, so plain iOS NDEF
   tags have **no** `id`). These are OS facts identical under any framework.
5. **Cost/benefit:** standing up a JS runtime, toolchain, and CI to gain an abstraction over ~1 small
   native module per platform. Cost ≈ 100%, benefit ≈ 0%.

**Conclusion:** `react-native-nfc-manager`'s source and docs are useful as a *reference*; the code is
not a dependency. Share the **protocol** (payload schema, session semantics), not a runtime.

## 8.4 Why C1 is better for actual Flint users

1. **Fewer ways for a tap to silently fail.** No JS bridge, no bridge-thread hop, no dev-client
   mismatch between what was tested and what shipped.
2. **Works within the existing mental model.** The user already has rules, sessions and Sleep; NFC
   just becomes another way to start them — the same code path as the Shortcuts intents, so behavior,
   confirmations, and history are identical and familiar.
3. **Battery and background honesty.** Direct control over reader-mode flags and foreground dispatch
   lets us keep polling narrow, and lets us tell users the truth about when a tap works.
4. **Sustainable for two developers.** No second build system, no EAS dependency, no JS/ObjC++
   interop in the iOS build, no RN version upgrades cascading into a focus-blocking app.
5. **Store-safe.** Only the platform-declared NFC capability/permission is added — nothing for a
   reviewer to question about a third-party SDK.

## 8.5 Residual risk common to all architectures

None of the architectures can change platform reality, and all must be designed around it:

- **iOS:** background tag reading is real but **notification-gated** and delivers **no UID**; it
  requires an https universal link the app claims, and iPhone XS or later (`02`).
- **Android:** stock AOSP returns `DISPATCH_FAIL` for locked-screen dispatch; OEMs vary and this is
  undocumented (`03`).
- Therefore **v1 must be designed as a foreground/in-app scan on both platforms**, with any
  background path treated as a separately reviewed enhancement.
