# Phase 1 — Implementation plan (Flint NFC)

**Status: PLAN ONLY — not approved for execution.**
**Date:** 2026-11-14
**Architecture:** C1 — native Core NFC (iOS) + native Android NFC APIs, behind a thin internal
contract, reusing the existing rules engine. No third-party NFC dependency.
**Baseline:** branch `feat/streaks-experience` @ `491afca` (44 pre-existing working-tree entries preserved).

---

## 1. Purpose and scope

Phase 1 implements the **foreground, start-only** NFC trigger described in
`../13-architecture-decision-record.md`.

**In scope**
- Runtime capability detection and honest no-NFC behaviour.
- Foreground reader mode (Android) / foreground Core NFC session (iOS).
- NTAG215 NDEF read; optional `GET_VERSION` diagnostic.
- Token-authoritative tag registration and a local tag→rule mapping.
- Debounce, idempotency, fail-safe resolution.
- Dispatch into the **existing** session-start path on each platform.
- Tests, documentation, release-readiness review.

**Explicit non-goals (do not appear in any stage)**
- Background / terminated / locked-screen triggering.
- Stop / disable / downgrade actions from a tag (v1 is **start-only**).
- Cryptographic tag authentication (HMAC), NTAG password auth, NTAG 424 DNA.
- A second rules engine, any new automation model, any backend/network call.
- React Native / Flutter / Kotlin Multiplatform, or any third-party NFC library.
- User-facing "routines" vocabulary — Flint says **rules / sessions / schedules / limits / Sleep**.

---

## 2. Load-bearing constraints carried from research

| # | Constraint | Source |
| --- | --- | --- |
| K-1 | Android: reader mode requires **no exported component and no intent filter** — this is what removes the forged-intent/MIME-competition/task-injection surface | `06`, `03`, `phase-0/android-reader-validation` |
| K-2 | Android: `android.permission.NFC` is a **normal, install-time** permission — no runtime prompt | `03` (SDK-verified) |
| K-3 | Android: `NfcAdapter.ignore()` is **API 24**; `minSdk` is 23 → guard required | `phase-0/android-reader-validation` (`api-versions.xml`) |
| K-4 | Android: stock AOSP returns `DISPATCH_FAIL` when locked; OEMs vary | `03` |
| K-5 | iOS: foreground session only; **one session system-wide**; backgrounding invalidates it | `02` |
| K-6 | iOS: background tag reading never delivers a UID and needs a universal link → not used | `02` |
| K-7 | iOS: entitlement `com.apple.developer.nfc.readersession.formats` **not yet confirmed** | `phase-0/ios-entitlement-*` (BLOCKED) |
| K-8 | Payload is **identity only**: `version(1) + token(16) + flags(1)` = 19 B; config stays local | `13-D5` |
| K-9 | UID is **never** a credential; stored only as a non-secret re-registration hint | `13-D4` |
| K-10 | Unknown/unmapped/disabled/deleted → **silent no-op** or honest refusal; never partial execution | `06`, `13-D6` |
| K-11 | Non-interactive origins cannot confirm a weakening change (`FlintRuleArbiter.swift:172`) | `phase-0/android-emulator-results` §6.1 |
| K-12 | Android has **no** confirmation gate equivalent to iOS → start-only is mandatory there | same |
| K-13 | No production NFC code exists yet; nothing physical has been verified | `phase-0/*` |

---

## 3. Corrections applied from Phase 0

| # | Correction | Effect on this plan |
| --- | --- | --- |
| C-1 | **B-8 was overstated:** JDK 17 does **not** block isolated NFC module development. `Gradle 9.8.2 + AGP 9.5.0` built offline on JDK 17 (`BUILD SUCCESSFUL`). JDK 17 affects **Flint's own `verify-android` gate**, not module authoring. | Android stages do not require JDK 21 to write/compile modules; the *gate* still needs the repo's expected toolchain. |
| C-2 | **AGP 9.5.0 provides built-in Kotlin.** Applying `org.jetbrains.kotlin.android` on top fails: *"Cannot add extension with name 'kotlin'"*. | New modules follow the existing modules' plugin block; **do not** add a Kotlin Android plugin. |

Both corrections are recorded in `../phase-0-validation/android-emulator-results.md` §1.1 and are
carried into `risks-and-open-decisions.md`.

---

## 4. Stage overview

Seven stages, each independently reviewable and revertible. Stages S1–S3 (Android) and S4–S5 (iOS)
are largely independent; S6–S7 gate release.

| Stage | Name | Platform | Needs hardware? | Needs Apple entitlement? | Primary risk |
| --- | --- | --- | --- | --- | --- |
| **S1** | Android NFC foundation and capability handling | Android | No (emulator OK) | No | Low |
| **S2** | Tag payload and registration contract | Both (shared spec) | No | No | Low–Medium (wire format) |
| **S3** | Android integration with the existing session engine | Android | **Yes** for acceptance | No | **Medium–High** (engine safety) |
| **S4** | iOS NFC foundation and entitlement setup | iOS | **Yes** to prove | **YES — blocker** | **High** (entitlement) |
| **S5** | iOS integration with the existing session engine | iOS | **Yes** | **YES** | Medium |
| **S6** | Cross-platform compatibility and regression | Both | **Yes** | **YES** | Medium (device matrix) |
| **S7** | Documentation and release-readiness review | Both | No | No | Low |

### Dependency graph

```
S2 (payload + registry contract) ──┬──► S1 ──► S3 ──┐
                                   └──► S4 ──► S5 ──┴──► S6 ──► S7
```

S2 is deliberately first in *content*: both platforms must agree on the 19-byte payload and the
registry schema before either side writes code. S1 and S4 can then proceed in parallel.

---

## 5. Definition of done (Phase 1)

- [ ] Tag taps start an existing session on **both** platforms, in the foreground, with the same
      confirmations and history as the existing Shortcut / Block Now path.
- [ ] No tag can stop, disable, or weaken a commitment (proven by tests, not by inspection).
- [ ] Unknown / malformed / unmapped / disabled / deleted tags fail safely with honest UI.
- [ ] No-NFC devices show a truthful unavailable state and never crash.
- [ ] `C-01…C-10` green; `V-*` and `AR-*` physical rows executed or explicitly waived.
- [ ] Store metadata and privacy docs updated (`10-app-store-play-store-compliance.md`).
- [ ] No new dependency on either platform; no second engine; no network.

---

## 6. Sequencing and review gates

| Gate | Requirement before proceeding |
| --- | --- |
| **G0** | Developer approves this plan (`risks-and-open-decisions.md` §2 decisions). |
| **G1** | S2 payload/registry contract reviewed and frozen; wire-format Option A approved. |
| **G2** | S1+S3 Android green on `verify-android` **and** at least one physical Android tap proven. |
| **G3** | S4: Apple entitlement confirmed by the Account Holder **and** one physical iPhone read. |
| **G4** | S6 matrix evidence recorded with real device models; no unverified claims. |
| **G5** | S7 release-readiness review signed. |

**Do not start S3 before S1's capability gate is tested; do not start S4 before the Account Holder
answers the entitlement question.**

---

## 7. Branching and delivery strategy (recommendation)

1. **Do not modify `feat/streaks-experience`.** It carries 44 uncommitted entries that are not ours.
2. After G0, create a dedicated branch from the current HEAD (`491afca`), e.g.
   `feat/nfc-automation-phase1`, **without** touching the streaks working tree:
   - Either commit/PR the streaks work first (owner decision), or
   - Create a linked worktree so the two never share a working tree.
3. One PR per stage (S1…S7), each with its own evidence block.
4. No commits or pushes are made by this planning phase.

> **Blocking question for the owner:** how should the uncommitted streaks work be handled before an
> NFC branch starts? (See `risks-and-open-decisions.md` D-01.)

---

## 8. Module layout (proposed)

### Android (mirrors existing `core/*` and `feature/*` conventions)

| Module | Type | Contents |
| --- | --- | --- |
| `:core:core-nfc` **(new)** | Pure Kotlin (JVM-testable) | 19-byte payload codec, registration model, resolver policy, debounce policy, session-rule factory |
| `:core:core-datastore` (modified) | Existing | `NfcTagStore` persistence + preference key |
| `:feature:feature-nfc` **(new)** | Compose + Android APIs | Reader-mode controller, capability gate, tag list / add / reassign / remove screens |
| `:app` (modified) | App shell | Manifest permissions, dependency, navigation entry |

### iOS (mirrors `Flint/Features/*` + `FlintCore`)

| Location | Contents |
| --- | --- |
| `ios-app/Packages/FlintCore/Sources/FlintCore/` | `FlintNfcPayload.swift`, `FlintNfcRegistry.swift`, `FlintNfcResolver.swift` |
| `ios-app/Flint/Features/NFC/` (new) | Scan flow, tag management, session bridge |
| `ios-app/Flint/Flint.entitlements` | NFC entitlement (**only after approval**) |
| `ios-app/project.yml` | `NFCReaderUsageDescription`, entitlement wiring, new sources |

---

## 9. What Phase 1 deliberately does not decide

- Whether tags are pre-written at manufacture (blank-tag provisioning) — out of scope; users write on
  first registration.
- Whether the tag alias appears in focus history as the session name — see D-07.
- Whether `originRoute` should gain an `nfc` value in addition to `automation` — see D-06.

---

## 10. Relationship to Phase 0 evidence

| Phase 0 result | How Phase 1 uses it |
| --- | --- |
| E-01…E-07 (no-NFC emulator evidence) | Directly becomes S1's capability-gate acceptance test |
| S-01…S-14 (SIMULATED policy model) | Becomes the specification that `C-01…C-10` must prove against real types |
| C-01…C-10 (BLOCKED) | S2/S3/S5 acceptance tests |
| V-01…V-12, AR-01…AR-16, I-01…I-12, X-01…X-10 (BLOCKED) | S3/S4/S6 physical acceptance |

**Nothing in Phase 0 constitutes physical NFC validation, and Phase 1 does not inherit any such claim.**
