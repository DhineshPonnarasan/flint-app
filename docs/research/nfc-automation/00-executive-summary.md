# 00 — Executive summary: NFC automation for Flint

**Phase:** Research only — no application source was modified, no dependency installed, no config
changed, no commit or push performed.
**Date:** 2026-11-14 · **Status:** Proposed, awaiting developer approval
**Evidence posture:** 9 independent research agents; all radio-level claims are `NOT RUN` (no
physical NFC device was available to any agent).

---

## 1. What we discovered

### The brief's central premise was wrong

Flint is **not** React Native / Expo. It is **two native apps** — Swift/SwiftUI (iOS 16+) and
Kotlin/Jetpack Compose (Android API 23+) — and `docs/architecture/00-architecture-decisions.md`
**ADR-001** explicitly forbids RN, Flutter and KMP for the core. Verified independently by three
agents: no root `package.json`, no `app.json`/`eas.json`, no `Podfile`, zero `expo`/`react-native`
matches in any manifest.

**Consequence:** brief architectures **A** (cross-platform RN/Expo library) and **B** (shared RN
interface) are eliminated *before scoring*. The real decision is which **native** mechanism each
platform uses.

### The rest of the brief's assumptions, checked

| Brief assumption | Finding |
| --- | --- |
| Existing rules engine to integrate with | ✅ Exists and is mature — `FlintRuleArbiter`/`FlintSessionController` (iOS), `BlockDecisionEngine`/`ActiveRulesHolder` (Android) |
| "Routines/automations" | ⚠️ Repo vocabulary is **rules / sessions / schedules / limits / Sleep**; there is **no external trigger-source field** in the cause model today |
| Backend, accounts, logout, backend-unavailable | ❌ **Moot** — ADR-002, local-first, no accounts, Android release has no `INTERNET` permission |
| React Native + Expo stack | ❌ False (see above) |
| NTAG215 specs (540 B / ~504 B, 7-byte UID) | ✅ Confirmed by NXP datasheet; **but** the CC page declares a 496 B NDEF area → max single message ≈ **491–493 B**; our payload needs **19 B** |
| Different hardware needed? | ❌ **No** — keep the stickers we bought |

### Platform reality (the constraints that shape everything)

- **iOS:** background tag reading is real and documented but **notification-gated** — the payload is
  delivered only *after the user taps the system notification*, it requires an **https universal
  link** the app claims, and it works only on **iPhone XS or later**. **It never delivers a UID.**
  Raw UID requires an app-initiated foreground `NFCTagReaderSession`; only one session exists
  system-wide and backgrounding invalidates it.
- **Android:** stock AOSP returns **`DISPATCH_FAIL` when the screen is locked** (verified in AOSP
  `NfcService` source); OEMs reportedly vary but this is undocumented. `android.permission.NFC` is a
  **normal, install-time** permission — no runtime prompt, no Play declaration. Reader mode
  (`enableReaderMode`) auto-disables when the app leaves the foreground.
- **Neither simulator nor emulator exposes an NFC radio.** All radio behavior requires physical
  devices.

---

## 2. What existing Flint components can be reused

**Everything that matters.** NFC is a *source*, not an engine.

- **iOS:** `FlintShortcutsRunner.prepare/start` → `FlintSessionController.startBlockNow(...)` with a
  new `FlintSessionSource.nfc` and the **existing** `FlintSessionOrigin.automation`; policy via
  `FlintProtectionPolicy.decideStart`; shield via `FlintMonitor`/`ManagedSettings`; idempotency via
  `startRequestID` / ledger operation IDs (PC-03, PC-10).
- **Android:** one-shot `BlockRule` (`session-` prefix + `expiresAtEpochMs`) →
  `BlockRulesStore.startSessionIfIdle` → `ActiveRulesBridge`/`EditorRulePublication` →
  `ActiveRulesHolder` → `BlockDecisionEngine.decide` — the exact path the manual Block Now button uses.
- **Storage:** App Group `UserDefaults` (iOS) / `core-datastore` (Android), alongside existing rule
  stores.
- **Unchanged:** `BlockDecisionEngine`, `RuleClockProjection`, `EvaluationTimer`, `CommitmentPolicy`,
  `HarderWaitPolicy`, `ClockChangeGuard`, `SafetyFloor`, `FlintArbiter`, `FlintSessionController`,
  the ledger, and every protection guarantee in ADR-012.

---

## 3. What needs to be built

1. **NDEF codec** (19-byte payload; strict bounds; fail closed; never touch URL/smart-poster/vCard
   records).
2. **Tag registry** (`token → { alias, action, targetRule, enabled, schemaVersion }`) in existing
   local stores.
3. **Resolution policy** — unknown token = silent no-op; debounce; idempotent transitions;
   deleted/disabled rule = honest refusal.
4. **Platform NFC glue** — foreground Core NFC session (iOS), `enableReaderMode` controller
   (Android), with proper unavailable states.
5. **One enum case** (`FlintSessionSource.nfc`) + authorization-funnel hook.
6. **Tag-management UX** in the existing Ember & Mist design system (add / list / reassign / remove /
   errors), fully VoiceOver/TalkBack accessible.
7. **Tests + physical-device evidence campaign.**

**No new dependency on either platform. No second automation engine.**

---

## 4. Recommended architecture

> **C1 — per-OS native NFC behind a thin internal contract, first-party platform APIs only,
> foreground/in-app scan as the sole v1 trigger path.**

Weighted comparison (`08`): **C1 = 4.75/5** · third-party native lib 3.55 · RN shared interface 2.65
· RN/Expo + library **2.15**.

**Why it is optimal:**
1. **Fewest silent failures** — no JS bridge, no dev-client drift, no unverified submission path.
2. **Identical behavior to existing triggers** — a tap runs the same tested code path as Shortcuts /
   Block Now, so confirmations and history are already correct.
3. **Secure by construction** — Android reader mode means **no exported component and no intent
   filters**, eliminating the forged-intent, MIME-competition and task-injection threats (T1/T2/T13)
   without any validation code.
4. **Zero new dependencies** — best possible score on maintenance and license risk for a 2-dev, MIT,
   worldwide project.
5. **Honest** — it ships exactly the states iOS and Android permit, which is Flint's brand.

---

## 5. Key decisions (full detail in `13-architecture-decision-record.md`)

| Area | Decision |
| --- | --- |
| **iOS** | Foreground Core NFC; `startBlockNow` + new `.nfc` source; entitlement + usage description |
| **Android** | `enableReaderMode` (no exported component, no intent filters); `startSessionIfIdle` → `BlockDecisionEngine`; normal NFC permission |
| **Expo** | **None** — no JS runtime; RN library used as reference only |
| **Registration** | **Random 128-bit opaque token** authoritative; **UID is never a credential**, stored only as a non-secret re-registration hint |
| **NDEF payload** | Custom MIME, **identity only**: `version(1) + token(16) + flags(1)` = **19 bytes**; all configuration stays local |
| **Mapping** | Local `token → rule`; reassign/remove in-app; unknown token = silent no-op |
| **Rules engine** | Pure trigger adapter; **no second engine** |
| **Security** | Allowlist-before-action · never open NDEF URLs · foreground-only · debounce · **NFC mutations share the Shortcuts authorization funnel (iOS PIN)** · never log token/UID |
| **Offline** | Fully local, no network in the trigger path |
| **Background** | **Not in v1.** iOS: notification-gated, needs a universal link, no UID. Android: `DISPATCH_FAIL` when locked |

**Rejected as security theater:** HMAC-signed payloads, NTAG password protection, UID-based mapping,
anti-clone heuristics, NTAG 424 DNA upgrade.

---

## 6. Major risks

1. **🔴 iOS NFC entitlement approval** — the one true blocker. `react-native-nfc-manager` issue #805
   records an App Store rejection over this entitlement. **Resolve in Phase 0.1, before feature work.**
2. **🟠 Foreground-only UX** — users must unlock and open Flint. Imposed by the platforms, but it
   will disappoint anyone expecting "tap anywhere" automation. Needs product sign-off (B9).
3. **🟠 OEM Android variance** on lock-screen dispatch — undocumented; needs a real-device matrix.
4. **🟠 Zero physical-device evidence today** (`DEVICE-VERIFIED = 0`) — no compatibility claim may be
   made until Phase 5.
5. **🟡 Single-session Core NFC** + background invalidation → confusing failures if not handled.
6. **🟡 Scope creep** toward letting the tag hold the whole routine — must stay a source.

---

## 7. What must be tested on physical devices

Everything radio-level. Simulator/emulator **cannot** test NFC at all.

- **Our actual NTAG215 stickers**, with a per-sticker `GET_VERSION` identity check (expect storage
  byte `0x11`) — the batch is otherwise unverifiable from packaging.
- Foreground read (both platforms) → registry hit → **the mapped rule actually executes end to end**.
- Locked screen / background / terminated / NFC-off / unsupported device on both platforms.
- Rapid double-taps, two tags in sequence, same tag on multiple devices, unregistered and
  re-registered tags, malformed/oversized/fuzzed NDEF, cloned tag with the same payload.
- **iPhone XS or later** (background reading floor) plus a representative Android set (Pixel,
  Samsung, Xiaomi/Oppo, low-end API 23–25).
- VoiceOver/TalkBack and large-text on the whole scan flow.

Acceptance sequence **N-D01…N-D14** with a **P0 stop rule: a tag tap can never weaken an existing
commitment** (`09`).

---

## 8. Implement first

1. **Phase 0 de-risking** — entitlement confirmation (0.1), then physical iOS and Android read
   spikes (0.2–0.3), then sticker `GET_VERSION` (0.4). **Do not build feature code until 0.1–0.3
   pass on hardware.**
2. **Phase 1 platform-neutral core** — codec, registry, resolver, debounce (fully unit-testable, no
   hardware).
3. **Phase 2/3 wiring** (iOS, then Android) → **Phase 4 UX** → **Phase 5 device evidence** →
   **Phase 6 release**.

Rough estimate: **4–6 focused weeks** for two developers, dominated by evidence collection.

---

## 9. Decisions requiring developer approval

1. **Adopt architecture C1** and eliminate RN/Expo (B1) — the whole direction.
2. **Foreground-only v1 is acceptable** (B9) — biggest UX constraint, platform-imposed.
3. **Keep the NTAG215 stickers** (B2); do not upgrade to NTAG 424 DNA.
4. **Token-authoritative identity; UID demoted to a hint** (B3) — supersedes Proposal B's original
   UID-hash key.
5. **Payload carries identity only; configuration stays local** (B4) — supersedes Proposal B's
   config-on-tag layout.
6. **Custom MIME record, never a URL** (B5) — this *forecloses* iOS background reading in v1; a
   deliberate trade.
7. **Scope**: does a tag *start a session* or *arm an existing scheduled rule*? (B10)
8. **HMAC signing deferred** (B7) and **read-only tag locking deferred** (B8 — irreversible).

---

## 10. Evidence and honesty notes

- Agents 2, 3, 4, 5, 7, 8 and 10 fetched live primary sources where network access allowed; Agents 6
  and 9 had **no web access** and their platform claims are marked `[ANALYSIS]`/`[UNCERTAIN]`
  accordingly. **Web search returned HTTP 402 for subagents** — cited-but-not-re-fetched URLs are
  flagged in `12-A11`.
- Agents 1, 6 and 9 had **no file-write tool**; their documents were persisted verbatim by the
  coordinator.
- One agent (QA) hit a **free-model usage limit** and was relaunched on a different free model; no
  content was lost.
- **No claim in this research is backed by a physical NFC run.** Every such row is `NOT RUN`.

---

*Deliverables: `01` architecture audit · `02` iOS · `03` Android · `04` React Native/Expo ·
`05` NTAG215 · `06` security threat model · `07`/`07a`/`07b` proposals · `08` comparison ·
`09` QA plan · `10` store compliance · `11` roadmap · `12` open questions · `13` ADR.*
