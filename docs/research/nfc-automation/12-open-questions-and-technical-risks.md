# 12 — Open questions and technical risks

Research-only. Items are separated into (A) facts still unverified, (B) decisions needing developer
approval, and (C) risks to the plan. **Nothing in this document has been invented to fill a gap** —
where evidence was unavailable it is marked as such.

---

## A. Unverified facts (must be resolved by hardware, docs, or a human)

| # | Question | Why it matters | How to resolve |
| --- | --- | --- | --- |
| A1 | Does the `com.flint.peakfocus` App ID support `com.apple.developer.nfc.readersession.formats`, and which values (`NDEF` / `TAG`) are currently offered? | **Hard blocker.** Agent 2 found the entitlement page documents only `TAG`; `react-native-nfc-manager` issue #805 records an App Store rejection over exactly this entitlement. | Phase 0.1 — Xcode + developer portal |
| A2 | Exact iOS lock-state behavior of the **Shortcuts NFC trigger** and how it coexists with a claimed universal link | Agent 2's single biggest unresolved uncertainty; affects any future background design | Physical-device test on iPhone XS+ |
| A3 | Does iOS background tag reading work with a **custom MIME record**, or only well-known URIs? | Determines whether v1's "never write URLs" rule permanently forecloses background reading | Apple docs + device test; currently assumed **yes, URIs only** |
| A4 | Android **OEM** lock-screen/off-screen dispatch variance (Samsung/Xiaomi/Oppo/Vivo) | Stock AOSP returns `DISPATCH_FAIL` when locked; OEMs reportedly differ but this is undocumented | Physical-device matrix (Phase 5) |
| A5 | Is Android 16's `http(s)` → `ACTION_VIEW` reroute `targetSdk`-gated? | Affects future URI-payload designs | Device test on API 36 |
| A6 | Protection level/behavior of the new `DISPATCH_NFC_MESSAGE` permission (Android 17) | Forward-compatibility | Watch platform release notes |
| A7 | Does the iOS DeviceActivity **monitor extension** have any NFC role? | Agent 1 flagged it as unverified; assumed **no** | Read extension capabilities |
| A8 | Are the batch's stickers genuine NTAG215? (`BQ-215QBK` unverifiable from packaging alone) | Wrong chip → wrong memory map | Phase 0.4 `GET_VERSION`, expect storage `0x11` |
| A9 | iOS raw T2T `READ_SIG` access (originality signature) | Only relevant if we ever want chip-originality checks | Spike; currently **not planned** |
| A10 | Does `flint://open` deep-link handling actually exist in-app? | Agent 1 could not locate in-app handling — pre-existing gap, not NFC-specific | Source audit |
| A11 | Web-search access was unavailable (HTTP 402) for several agents; some citations are canonical-but-not-re-fetched | Evidence confidence | Spot-check cited URLs before implementation |

**Known-unverifiable in this environment:** no physical NFC device was available to any agent, and
the iOS simulator / Android emulator expose **no NFC radio**. Every radio-level claim in this research
is therefore `NOT RUN`.

---

## B. Decisions requiring developer approval

| # | Decision | Recommendation | Alternatives considered |
| --- | --- | --- | --- |
| B1 | **Adopt architecture C1** (per-OS native, first-party APIs, foreground-only v1) | **Yes** — weighted 4.75/5 vs 2.15 (A) / 2.65 (B) | A, B (eliminated by ADR-001), C2 (third-party lib) |
| B2 | **Keep the NTAG215 stickers** | **Yes** — capacity ample, no cheap anti-cloning exists that would justify a switch | NTAG 424 DNA (only pays off with a *server*-side verifier — incompatible with local-first) |
| B3 | **Token-authoritative identity; UID as non-secret hint only** | **Yes** | UID-hash keying (rejected: clonable, non-rotatable, less private, absent from iOS background path) |
| B4 | **Payload = identity only; all config stays local** | **Yes** | Config-on-tag (Proposal B): rejected — drift risk, requires rewrite on reassign, clone carries config |
| B5 | **Custom MIME record, never a URL** | **Yes** | Well-known https URI: enables iOS background reading but adds a web domain, AASA file, and an OS auto-launch surface — conflicts with local-first posture |
| B6 | **Android: reader mode, no intent filters, no exported component** | **Yes** | Foreground dispatch: needs an exported component + `FLAG_MUTABLE` PendingIntent → reintroduces T1/T2/T13 |
| B7 | **HMAC-signed payload** | **Defer to v1.x** | Rejected for v1: a clone copies the MAC; key is device-bound; narrow benefit vs key-management cost |
| B8 | **Read-only lock on stickers** | **Leave unlocked for now** | Locking is **irreversible**; revisit once registration flow is final |
| B9 | **Is foreground-only UX acceptable?** | Needs product sign-off | Users must unlock + open Flint. This is the biggest UX constraint and it is imposed by the platforms |
| B10 | **Scope of "routine" trigger**: start a session, or arm an existing scheduled rule? | Start-session first (simplest, matches `startBlockNow`/`startSessionIfIdle`); arming a schedule is a possible v1.1 | Full rule mutation via tag (more surface, more risk) |
| B11 | **Should an unregistered tap be silently ignored or surfaced?** | Silent no-op by default (security), with an opt-in "tell me about unknown tags" hint | Always-surface (noisy, and reveals Flint tags to anyone who taps) |

---

## C. Risks to the plan

| # | Risk | Severity | Mitigation |
| --- | --- | --- | --- |
| R1 | **iOS NFC entitlement not approved / App Review rejection** (issue #805 precedent) | **High — blocker** | Phase 0.1 first; prepare justification text; Shortcuts-NFC fallback exists (`02`) as a no-entitlement alternative path |
| R2 | **Foreground-only UX disappoints users** expecting "tap anywhere" automation | **High (product)** | Set expectations in copy; ship background reading only as a later, separately-reviewed feature |
| R3 | **OEM Android variance** makes behavior unpredictable on real devices | Medium | Phase 5 device matrix; honest unavailable states; never claim untested compatibility |
| R4 | **Single-session Core NFC** + background invalidation causes confusing failures | Medium | Explicit recovery UI on `didBecomeInvalid`; never hang on a dead session |
| R5 | **Scope creep toward a second engine** ("just let the tag hold the whole routine") | Medium | Enforce `13-D7`: NFC is a *source* only; config lives in the registry |
| R6 | **Security regression via a future background feature** (exported component, URL payload) | Medium | Record in `13-D8`/`D10` that background dispatch is a separate reviewed feature with its own threat review |
| R7 | **Evidence gap**: `DEVICE-VERIFIED = 0` today; no physical device available to research | Medium | Phase 5; keep `NOT RUN` honesty; do not market on simulator captures |
| R8 | **Two developers, dual codebase** — parity drift between iOS and Android codecs | Medium | Shared fixture-based parity tests (the payload is the only cross-platform contract) |
| R9 | **Reinstall / second device** loses the registry (per-device mapping) | Low | Document clearly; re-registration flow is cheap |
| R10 | **Irreversible tag lock** applied prematurely | Low (but permanent) | Decision B8 — defer |
| R11 | **Free-tier model quota exhaustion** interrupted research (Agent 7 failed once and was relaunched) | Low (process) | Evidence gaps listed in A11 rather than papered over |

---

## D. Explicitly *not* problems (so nobody re-investigates them)

- **"Backend unavailable"** — moot: ADR-002, no production backend, Android release has no
  `INTERNET` permission.
- **"User logged out" / "user deletes account"** — moot: no accounts in release.
- **NFC runtime permission prompt on Android** — does not exist; `android.permission.NFC` is
  **normal** (install-time).
- **Offline execution** — the design is offline by construction.
- **Cross-device sync of tags** — out of scope, no sync exists for anything else either.
