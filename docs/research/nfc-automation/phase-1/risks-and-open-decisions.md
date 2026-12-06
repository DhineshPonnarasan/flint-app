# Phase 1 — Risks and open decisions

**Status: awaiting developer approval. Nothing has been implemented.**
**Date:** 2026-11-14

---

## 1. Repository preservation record (verified before writing this plan)

| Item | Value |
| --- | --- |
| Branch | `feat/streaks-experience` |
| HEAD | `491afca3d4121f48eda0c94f1992b89264a8daa0` (`491afca Merge pull request #244 …`) |
| Commits / pushes made by this phase | **none** |
| Resets / cleans / stashes / amends | **none** |
| Staged modifications | **9** (all pre-existing streaks/focus work) |
| Unstaged tracked modifications | **15** (all pre-existing) |
| Pre-existing entries outside `docs/research/nfc-automation/` | **44** — including **28** inside `android-app` |
| Files changed by this plan | **5 new documents** under `docs/research/nfc-automation/phase-1/` only |
| Production source / manifests / Gradle / Xcode / dependencies | **untouched** |

**All pre-existing work is preserved exactly as found.** The 44 entries were recorded before and
after this planning pass and are identical.

---

## 2. Decisions requiring your approval

| ID | Decision | Recommended | Why it needs you |
| --- | --- | --- | --- |
| **D-01** | **How to isolate Phase 1 from the 44 uncommitted entries on `feat/streaks-experience`** — commit/PR the streaks work first, or create a linked worktree, or branch from `491afca` and keep the working tree untouched | **Linked worktree** (zero risk to the streaks tree) | This is the only decision that can destroy existing work if handled casually. **Blocking.** |
| **D-02** | Approve C1 and the Phase 1 scope: **start-only, foreground-only** | Yes | Sets the product envelope; users will ask for "tap anywhere" |
| **D-03** | Freeze the **19-byte identity-only payload** in a custom MIME record (`application/x-flint-nfc`), never a URL | Yes | Forecloses iOS background reading; changing later means re-writing every tag |
| **D-04** | Android module layout: new `:core:core-nfc` + `:feature:feature-nfc`, and whether the session-rule factory is **duplicated** in `NfcSessionFactory` or **promoted** out of `feature-blocklist` | New modules; promote the factory **only if** duplication is judged worse | Touching `feature-blocklist` risks the streaks work; duplication risks drift |
| **D-05** | iOS `FlintSessionSource`: add `case nfc` **plus** a tolerant decoder falling back to `.unknown` | Yes | Wire-format change; affects durable authority state |
| **D-06** | Does `originRoute` gain an `nfc` value, or stay `automation`? | Stay `automation` in v1 (already legal; no doc churn) | Small but user-visible in history filtering later |
| **D-07** | Does the **tag alias** become the session name in focus history? | Yes — "Bedroom Sleep" is far more meaningful than "Focus" | Affects history UX and privacy wording |
| **D-08** | Debounce window: **2 s** or **3 s** | 2 s (validated in the simulation), revisit after H-10 repeat-scan data | Too long delays a legitimate second tap |
| **D-09** | Rollout control: ship behind an in-app preference/flag first, or enable immediately | Flag first (one-line rollback) | Risk containment for a 2-dev team |
| **D-10** | Read-only tag locking | **Do not lock** (irreversible) | Permanent, cannot be undone |
| **D-11** | Registration writes NDEF on first scan — confirm we never pre-provision blank tags | Write on registration only | Affects packaging/support |
| **D-12** | If Apple **refuses** the entitlement: adopt the **Shortcuts NFC fallback** (no per-tag mapping) or drop iOS NFC | Shortcuts fallback, clearly documented | Product-level downgrade |
| **D-13** | Request the Apple entitlement **now**, in parallel with planning | Yes — lead time is the biggest schedule risk | Only the Account Holder can do it |
| **D-14** | Who owns the Play Data Safety + privacy-policy updates | Assign an owner | Required before submission |

### Still-open Phase 0 sign-offs (must close before S3/S5)

- **MVE-6** — wire-format Option A (D-05 above is the same decision).
- **MVE-7** — decisions B1–B11 in `../12-open-questions-and-technical-risks.md`.

---

## 3. Blockers

| ID | Blocker | Blocks | Owner |
| --- | --- | --- | --- |
| **BL-1** | **Apple NFC entitlement not approved/verified** — `Flint.entitlements` has no NFC key; capability never checked in Xcode; no request ever submitted | **S4, S5, S6 (iOS)** | Account Holder (Developer A) |
| **BL-2** | **No physical Android phone with NFC** — only an emulator without NFC hardware/service | **S3, S6 (Android)** | Either developer |
| **BL-3** | **No physical iPhone XS+** | S4, S5, S6 (iOS) | Developer A |
| **BL-4** | **Stickers unverified** — `GET_VERSION` never executed; `0x11` is datasheet-derived only | Payload freeze, S3 | Either developer |
| **BL-5** | `make` and JDK 21 absent on the Windows host → Flint's own `verify-android` gate cannot run there | S1/S3 gate | Environment owner |
| **BL-6** | D-01 unresolved → no safe branch to implement on | All stages | Both developers |

---

## 4. Corrections carried from Phase 0 (do not repeat these assumptions)

| ID | Old (wrong) position | Corrected position |
| --- | --- | --- |
| **COR-1** | "JDK 17 blocks NFC module development" (Phase 0 blocker B-8) | **JDK 17 does not block it.** `Gradle 9.8.2 + AGP 9.5.0` built an NFC-API app **offline on JDK 17**. It affects **Flint's own `verify-android` gate**. |
| **COR-2** | "Add `org.jetbrains.kotlin.android` to new modules" | **Do not.** AGP 9.5.0 has **built-in Kotlin**; adding the plugin fails with *"Cannot add extension with name 'kotlin'"*. |
| **COR-3** | "45 pages" for NTAG215 | 135 pages — 45 belongs to NTAG213. |
| **COR-4** | `Tag.ignore()` | It is **`NfcAdapter.ignore()`**, API 24. |

---

## 5. Risk register

| ID | Risk | Likelihood | Impact | Mitigation | Rollback |
| --- | --- | --- | --- | --- | --- |
| **R-01** | Apple refuses/never answers the entitlement | Medium | **High** — iOS NFC impossible | Start D-13 now; keep Shortcuts fallback documented; design already works with `NDEF` only | Ship Android-only; document iOS limitation honestly |
| **R-02** | A tag-originated start uses `.interactive` and can **confirm a tier raise** (bypasses K-11) | Low | **Critical** — protection weakened | Explicit test on `FlintRuleArbiter.swift:172`; code-review checklist; origin is a constant, not a parameter | Revert the origin constant; hide entry point |
| **R-03** | Android NFC path accidentally allows stop/disable | Low | **Critical** | `NfcSessionStarter` exposes one method; static test R-07; review gate | Remove method; flag off |
| **R-04** | An exported NFC component or intent filter is added later | Low | **High** — reintroduces forged-intent surface | Static test R-08 on merged manifest; CI assertion | Delete component/filter |
| **R-05** | Wire-format change breaks reading of existing history/authority state | Low | High | Token-authoritative design; tolerant decoder; T-1…T-10 incl. downgrade test | Ship the decoder before the enum case |
| **R-06** | Debounce/idempotency gap → duplicate sessions | Medium | Medium | C-08/C-09 + `startSessionIfIdle` atomicity; simulation already models ordering | Lower window; add server-side… *(no server — use store atomicity)* |
| **R-07** | New modules perturb `verify-android` (dependency graph, lint, baseline) | Medium | Medium | Add modules incrementally; run the gate in S1 before any UI | Remove `include(...)` lines; modules unused |
| **R-08** | iOS/Android payload drift | Medium | Medium | Shared fixture vectors checked into both test suites; V-09 cross-platform gate | Fix codec on the deviating side |
| **R-09** | OEM locked-screen variance misrepresented as "supported" | Medium | Medium | Never promise background/locked; A-06…A-08 record reality | Copy change only |
| **R-10** | Store review questions the NFC usage/entitlement | Medium | Medium | Accurate localized `NFCReaderUsageDescription`; entitlement approval before submission; privacy text update | Delay release of the feature |
| **R-11** | Hardware unavailable stalls S3/S6 indefinitely | **High** | Medium | Parallelise: S1/S2/S4-entitlement need no phone | Ship S1/S2 only; defer integration |
| **R-12** | Users expect "tap anywhere" and are disappointed | **High** | Medium | Explicit copy: "Open Flint and tap your sticker"; roadmap note for background research | Copy change |
| **R-13** | Design quietly depends on UID, which may not be granted (`NDEF`-only) | Low | Medium | UID is optional by design (K-9); tests must pass with UID absent | Remove UID usage |
| **R-14** | Accessibility regression in the scan flow | Medium | Medium | VoiceOver/TalkBack rows in S4/S3 acceptance | Fix before release |

---

## 6. Explicitly deferred (not Phase 1)

Background/terminated/locked triggering · stop-tag · HMAC-signed payload · NTAG password protection ·
NTAG 424 DNA · cross-device registry sync · multi-tag groups · Android app-lock · per-tag analytics.

---

## 7. Approval block

| Item | Decision | Owner | Date |
| --- | --- | --- | --- |
| D-01 branch/worktree isolation | ☐ approved ☐ rejected | | |
| D-02 scope (start-only, foreground-only) | ☐ approved ☐ rejected | | |
| D-03 payload format frozen | ☐ approved ☐ rejected | | |
| D-04 module layout | ☐ approved ☐ rejected | | |
| D-05 wire-format Option A | ☐ approved ☐ rejected | | |
| D-06/D-07 history semantics | ☐ approved ☐ rejected | | |
| D-08 debounce window | ☐ approved ☐ rejected | | |
| D-09 rollout flag | ☐ approved ☐ rejected | | |
| D-10/D-11 tag locking & provisioning | ☐ approved ☐ rejected | | |
| D-12 iOS fallback policy | ☐ approved ☐ rejected | | |
| D-13 request entitlement now | ☐ approved ☐ rejected | | |
| D-14 privacy/Data Safety owner | ☐ approved ☐ rejected | | |
| **Phase 1 authorised to begin** | ☐ **YES** ☐ NO | | |

**Until this block is signed, no implementation work starts.**
