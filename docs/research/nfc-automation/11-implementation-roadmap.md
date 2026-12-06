# 11 — Implementation roadmap

Research-only. Nothing here is implemented or approved. Phases are ordered so that the
**riskiest and least reversible unknowns are resolved first**, before UI work begins.

Governing constraints: two primary developers; no new dependencies; foreground/in-app scan only
(see `13-D10`); no second automation engine; physical-device evidence required before any
compatibility claim.

---

## Phase 0 — De-risk the unknowns (before writing feature code)

| # | Task | Why first | Exit criterion |
| --- | --- | --- | --- |
| 0.1 | **Confirm the iOS NFC entitlement in Xcode** (`com.apple.developer.nfc.readersession.formats`: `NDEF`, `TAG`, or both) and whether the App ID capability can be enabled for `com.flint.peakfocus` | Agent 2 flagged the current entitlement page as documenting only `TAG`; `04` records App Store rejection issue #805 over this exact entitlement. An approval problem invalidates the iOS plan. | Capability visible + provisioned in a dev profile |
| 0.2 | **Spike: read one real NTAG215 from a foreground Core NFC session** on a physical iPhone | Proves NTAG215 → `NFCTag.miFare` / `mifareFamily == .ultralight`, UID retrieval, NDEF read, and one-session-only behavior on real hardware | UID + NDEF payload read back correctly |
| 0.3 | **Spike: `enableReaderMode` read of the same sticker** on a physical Android device | Proves reader-mode path, `FLAG_READER_SKIP_NDEF_CHECK`, `ignore()` debounce, `Tag.getId()` shape | Callback delivers NDEF + UID |
| 0.4 | **Confirm `GET_VERSION` on one sticker from the batch** (expect storage byte `0x11`) | `05` requires lab-verification of batch authenticity/antenna before rollout | `00 04 04 02 01 00 11 03` (or documented deviation) |
| 0.5 | **Decide the read-only lock question** | Locking is **irreversible** on NTAG215 (`05`) | Written product decision |

**Do not start Phase 1 until 0.1–0.3 pass on hardware.** If 0.1 fails, revisit the entitlement
strategy (this is the only genuine blocker identified in the research).

---

## Phase 1 — Platform-neutral core (no UI, no NFC radio)

Unit-testable on JVM/XCTest with no hardware — the bulk of the logic lives here.

- **NDEF codec** (encode/decode the `13-D5` payload; strict length/version bounds; fail closed on
  anything unexpected; **never** handle URI/absolute-URL/smart-poster/vCard/AAR records).
- **Registry** (iOS App Group `flint.nfc.tags`; Android `core-datastore`): CRUD, schema version,
  `token → descriptor` lookup, `enabled` flag, alias, re-registration hint.
- **Resolution policy**: unknown token → silent no-op; disabled/deleted target rule → honest refusal;
  debounce window; idempotent transition (no double-start on repeated taps).
- **Authorization funnel hook**: NFC dispatch must enter the *same* confirmation path as Shortcuts
  (`confirmFlintStart` / protection-policy `confirmation_required`), never a bypass.

*Exit:* codec + registry + resolver green in `make verify-ios` / `make verify-android`.

---

## Phase 2 — iOS wiring

- Add `FlintSessionSource.nfc`; route through `FlintShortcutsRunner.prepare/start` →
  `FlintSessionController.startBlockNow(...)` with `FlintSessionOrigin.automation`.
- Foreground session lifecycle: start/stop, `didBecomeInvalid` recovery, single-session enforcement,
  re-prompt instead of hang.
- Entitlement + `NFCReaderUsageDescription` in `project.yml` → `make ios-gen` (never hand-edit
  `.xcodeproj`).
- Tests under `ios-app/Tests/`.

*Exit:* `make verify-ios` green; simulated-tap unit tests green.

## Phase 3 — Android wiring

- Reader-mode controller: `onResume`/`onPause` lifecycle, `FLAG_READER_NFC_A |
  FLAG_READER_SKIP_NDEF_CHECK`, `ignore()` debounce, `FEATURE_NFC` + `isEnabled()` unavailable state.
- Route to `BlockRulesStore.startSessionIfIdle` → `ActiveRulesBridge` → `BlockDecisionEngine.decide`.
- `android.permission.NFC` (normal) in the app manifest. **No intent filters, no exported
  component.**
- Tests in `core-model` / `blocking-engine` / `core-datastore` / `app` test source sets.

*Exit:* `make verify-android` green; Robolectric dispatch tests green.

---

## Phase 4 — UX (must inherit the existing design system)

Preserve typography, colours (`design/tokens.json` — Ember & Mist), spacing, components and
navigation patterns; **no new visual language**.

Screens: **Add NFC Tag** (explain → scan → read-back verify → name/alias → pick existing rule →
save → success), **Tag list** (alias, mapped rule, enabled, reassign, remove), **Scan-to-trigger**
sheet, **error states** (NFC off, unsupported device, unregistered tag, tag points to a deleted
rule, scan cancelled, read failed).

Accessibility is not optional: VoiceOver/TalkBack labels for every state, non-visual confirmation
(haptic + speech) of a successful scan, large-text support, reduced-motion compliance — the repo's
own UX audit already flags X1–X7 gaps, so do not add new ones.

*Exit:* `make ios-ui` fixtures + Android UI tests; strings externalized for localization.

---

## Phase 5 — Test & evidence campaign

Follow `09` exactly: tiers T0–T4, acceptance sequence **N-D01…N-D14** with the P0 stop rule
(a tag tap can never weaken an existing commitment), all 21 lifecycle edge cases and 9 security
cases, **against our actual NTAG215 stickers**.

Every row starts `NOT RUN` and only earns `DEVICE-VERIFIED` from a physical run.

*Exit:* evidence bundle in `docs/verification/`, ledger rows updated honestly.

---

## Phase 6 — Release preparation

- iOS: entitlement approval, usage description, privacy-manifest review, TestFlight → App Review.
- Android: manifest permission, Data Safety (no collection — on-device processing), AAB.
- Docs: `docs/privacy-policy.md`, `docs/store/android/permissions.md`, `data-safety.md`.
- Human-owned signing/submission per `docs/store/README.md` — external actions requiring explicit
  authorization.

---

## Suggested sequencing for two developers

| | Developer A (iOS-heavy) | Developer B (Android-heavy) |
| --- | --- | --- |
| **Week 1** | Phase 0.1–0.2 entitlement + iOS spike | Phase 0.3–0.4 Android + sticker spike |
| **Week 2** | Phase 1 codec/registry (shared spec agreed first) | Phase 1 codec/registry (same spec, parity tests) |
| **Week 3** | Phase 2 iOS wiring | Phase 3 Android wiring |
| **Week 4** | Phase 4 UX (both, shared design) | Phase 4 UX |
| **Week 5+** | Phase 5 device campaign (both) | Phase 5 |

**Shared contract first:** agree the byte-level payload (`13-D5`) and registry schema in week 1 and
write parity tests on both platforms against the same fixtures — this is the only place where the
two codebases must agree, so treat it as a published protocol.

## Effort estimate (rough, for planning only)

| Phase | Size | Risk |
| --- | --- | --- |
| 0 De-risk | S (spikes) | **High** — entitlement approval is the one true blocker |
| 1 Core | **M** | Low — pure logic, fully unit-testable |
| 2 iOS | M | Medium — session lifecycle + entitlement |
| 3 Android | S–M | Low — reader mode is well-documented |
| 4 UX | M | Low — follows existing patterns |
| 5 Evidence | **M–L** | **High** — physical-device matrix, OEM variance |
| 6 Release | S | Medium — store review of the NFC entitlement |

Total: roughly **4–6 focused weeks** for two developers, dominated by Phase 5 evidence work.
