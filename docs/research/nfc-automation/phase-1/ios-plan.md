# Phase 1 — iOS plan

**Status: PLAN ONLY.** No production file has been modified.
**Platform:** Swift 5 / SwiftUI · deployment target **iOS 16.0** · XcodeGen from `project.yml`
(never hand-edit the generated `.xcodeproj`).

> **Blocker up front:** the NFC entitlement is **not approved and not verified**. Everything in this
> document that depends on it is marked **GATED**. See §2.

---

## 1. Design summary

```
NFCNDEFReaderSession (or NFCTagReaderSession — see U3)
   → didDetectNDEFs / didDetect tags
   → FlintNfcPayload.decode(record)        (19 bytes: version + token + flags)
   → FlintNfcRegistry.lookup(token)        (App Group, allowlist-before-action)
   → FlintNfcResolver.decide(...)          (state, debounce, idempotency)
   → FlintShortcutsRunner.prepare/start    (EXISTING path, same as Shortcuts)
   → FlintSessionController.startBlockNow(source: .nfc, origin: .automation)
   → FlintProtectionPolicy.decideStart → FlintArbiter → FlintMonitor → ManagedSettings
```

**No App Intents bypass, no parallel session authority, no second engine.**

---

## 2. Entitlement and provisioning (GATED — confirm with the Apple Developer Account Holder)

### 2.1 What is currently true

| Item | State | Evidence |
| --- | --- | --- |
| `com.apple.developer.nfc.readersession.formats` in `Flint.entitlements` | **absent** | file contains only `family-controls` + app-groups |
| `NFCReaderUsageDescription` anywhere in `ios-app` | **absent** | repo-wide search |
| Signing team in repo | **absent by design** | `Config/Signing.xcconfig` has no team; `Signing.local.xcconfig` is untracked |
| Capability verified in Xcode | **no** | no macOS/Xcode available in Phase 0 |
| App Store distribution approval | **no** | `docs/store/ios/review-notes.md` records no entitlement request ever submitted |

### 2.2 Exact questions the Account Holder must answer (blocking)

1. On a macOS host with Xcode signed into the Apple Developer account: run `make ios-gen`, open the
   **Flint** target → **Signing & Capabilities** → is **Near Field Communication Tag Reading**
   selectable for App ID `com.flint.peakfocus`?
2. If selectable, which values does Xcode write into
   `com.apple.developer.nfc.readersession.formats` — **`TAG`**, **`NDEF`**, or both?
   *(Apple's current entitlement page documents only `TAG`; this resolves open question U3.)*
3. Does the App ID's capability list in the portal show it after enabling, and does the provisioning
   profile regenerate with the entitlement?
4. If **not** selectable: submit an entitlement request (same pattern as the Family Controls request
   already documented in `review-notes.md`) and record the reference. **No turnaround is predicted.**

### 2.3 Why the answer changes the implementation

| Granted | Foreground read | Raw UID | NDEF write | Impact |
| --- | --- | --- | --- | --- |
| `TAG` | ✅ `NFCTagReaderSession` | ✅ | ✅ via `NFCNDEFTag` | Full plan works |
| `NDEF` | ✅ `NFCNDEFReaderSession` | ❌ | ✅ | Registration still works (token is authoritative; UID is optional) |
| Both | ✅ | ✅ | ✅ | Full plan works |
| Neither | ❌ | ❌ | ❌ | **iOS ships nothing** → fall back to Shortcuts NFC automation (see §7) |

Because the design is **token-authoritative**, `NDEF` alone is sufficient. UID is only a
re-registration hint (K-9), so its absence is not a blocker — this is a direct benefit of the
Phase 0 decision to demote UID.

---

## 3. Exact files

### 3.1 FlintCore (shared, testable)

| File | Purpose |
| --- | --- |
| `ios-app/Packages/FlintCore/Sources/FlintCore/FlintNfcPayload.swift` **(new)** | 19-byte encode/decode; strict bounds; rejects unknown versions |
| `.../FlintNfcRegistry.swift` **(new)** | `token → descriptor` store over App Group `UserDefaults` key `flint.nfc.tags` |
| `.../FlintNfcResolver.swift` **(new)** | `sealed`-style decision enum: execute / no-op variants / refused |
| `.../FlintNfcDebounce.swift` **(new)** | 2–3 s per-token window, clock-injected |
| `.../FlintSessionLifecycle.swift` **(modify)** | Add `case nfc` to `FlintSessionSource` (additive; see §4) |
| `.../FlintSessionAuthority.swift` **(modify)** | Tolerant `init(from:)` for `FlintSessionSource` (see §4) |

### 3.2 Host app

| File | Purpose |
| --- | --- |
| `ios-app/Flint/Features/NFC/NfcScanView.swift` **(new)** | Foreground scan sheet; session lifecycle + recovery on `didBecomeInvalid` |
| `.../NfcScanModel.swift` **(new)** | Orchestrates scan → resolve → start; owns session state |
| `.../NfcTagListView.swift` **(new)** | List / enable / reassign / remove |
| `.../NfcAddTagView.swift` **(new)** | Explain → scan → verify → alias → pick rule → confirm |
| `.../NfcUnavailableView.swift` **(new)** | `NFCNDEFReaderSession.readingAvailable == false` → honest state |
| `ios-app/Flint/Features/Settings/` **(modify, one line)** | Entry point in Settings, hidden when unavailable |

### 3.3 Configuration

| File | Change |
| --- | --- |
| `ios-app/Flint/Flint.entitlements` | Add `com.apple.developer.nfc.readersession.formats` — **only after G3 approval** |
| `ios-app/project.yml` | Add `INFOPLIST_KEY_NFCReaderUsageDescription` (or `info.properties.NFCReaderUsageDescription`); sources are globbed from `Flint/`, so new files need no target list edit |
| `ios-app/Tests/*` | New test files (§5) |

> `project.yml` uses `GENERATE_INFOPLIST_FILE: "YES"` with an `info.properties` block — the usage
> string belongs there, not in a hand-edited plist.

---

## 4. The `FlintSessionSource` wire-format change (agreed approach)

Per `../phase-0-validation/session-source-wire-format-compatibility.md`:

1. **Add `case nfc = "nfc"`** — additive; no existing raw value changes.
2. **Tolerant decoder** on `FlintSessionSource`:
   ```swift
   public init(from decoder: Decoder) throws {
       let raw = try decoder.singleValueContainer().decode(String.self)
       self = FlintSessionSource(rawValue: raw) ?? .unknown
   }
   ```
   Rationale: focus history stores `source` as `String?` (`FlintHistoryEvent.swift:59`) so it is
   already tolerant; the **only** strict decode is `FlintSessionAuthority.Generation.source`
   (`:35`) / `PreviousApplication.source` (`:53`). Without the fallback, an **older** build reading
   newer authority state would throw and lose protection state. `.unknown` is already a documented
   value, so the degradation is defined by the existing contract.
3. Persist `originRoute: "automation"` (already a legal value, `focus-history.md:45`).
4. Update `docs/architecture/focus-history.md:39` to list `nfc`.
5. Tests T-1…T-10 from the wire-format document land in this stage.

**Never rename or remove an existing raw value** — that is the breaking change the doc warning guards.

---

## 5. Stage detail

### S4 — iOS NFC foundation and entitlement setup

| Item | Detail |
| --- | --- |
| Files | `Flint.entitlements`, `project.yml`, `Features/NFC/{NfcScanView,NfcScanModel,NfcUnavailableView}.swift`, `FlintCore/{FlintNfcPayload,FlintNfcDebounce}.swift`, `Tests/FlintNfcPayloadTests.swift` |
| Dependencies | None new (no SPM package) |
| Prerequisites | **G3: entitlement confirmed.** Entitlement work (A1–A4) can start immediately and in parallel with Android. |
| Tests | Payload codec unit tests; `readingAvailable == false` path; `didBecomeInvalid` recovery; `NFCReaderUsageDescription` present in the built Info.plist (build-time assertion) |
| Physical hardware | **Required** (`A3.3`, `A3.4`) |
| Risks | **Entitlement denial = feature cannot ship on iOS.** Also: single-session system-wide, session invalidation on backgrounding, missing usage string terminating the app |
| Rollback | Feature entry point hidden behind a capability check; no schema or engine change. Removing the entitlement is a config-only revert **before** submission. |
| Acceptance | On a physical iPhone XS+ with the entitlement: app scans a tag, decodes the 19-byte payload, and shows the tag's token in a debug-only row; with the usage string removed the app terminates (proving the string is mandatory); no crash when NFC is unavailable. |

### S5 — iOS integration with the existing session engine

| Item | Detail |
| --- | --- |
| Files | `Features/NFC/{NfcTagListView,NfcAddTagView}.swift`, `FlintCore/{FlintNfcRegistry,FlintNfcResolver}.swift`, `FlintSessionLifecycle.swift`, `FlintSessionAuthority.swift`, `Tests/*` |
| Dependencies | Existing `FlintShortcutsRunner`, `FlintSessionController`, `FlintProtectionPolicy` |
| Prerequisites | S4 green; D-05 approved |
| Engine path | `FlintShortcutsRunner.prepare/start` (`Features/Shortcuts/FlintShortcutsRunner.swift:95,118`) → `FlintSessionController.startBlockNow(...)` (`:565`) with `source: .nfc`, `origin: .automation` |
| Tests | T-1…T-10 (wire format); resolver unit tests; idempotency; confirmation funnel test asserting a tag-originated start **cannot** confirm a weakening change (`FlintRuleArbiter.swift:172`) |
| Physical hardware | **Required** for acceptance |
| Risks | Using `.interactive` origin → **breaks K-11 and lets a tag confirm a tier raise**; bypassing `confirmFlintStart` for Hardcore; double-fire from repeated detection |
| Rollback | Hide entry point; registry is additive App Group data; no engine change to revert |
| Acceptance | Physical tap starts the mapped session with the same history entry and confirmations as a Shortcut; Hardcore still prompts; a tag cannot confirm anything; unknown tag is a silent no-op. |

---

## 6. iOS-specific safety rules

1. **Start-only.** No stop/disable/downgrade UI or code path.
2. **`origin: .automation`** — never `.interactive` (K-11).
3. **Route through `confirmFlintStart`** for Hardcore and for replacing a running session — the same
   calls Shortcuts already make (`FlintShortcutsRunner.swift:24,29`).
4. **One session at a time.** Handle `didBecomeInvalid` and re-prompt instead of hanging.
5. **Never open NDEF URLs.** Parse only our MIME record; reject everything else.
6. **Capability gate on hardware**, not OS version: `NFCNDEFReaderSession.readingAvailable` (iPad has
   no radio while `TARGETED_DEVICE_FAMILY: "1,2"`).

---

## 7. If the entitlement is refused — the documented fallback

`02-ios-nfc-research.md` records an entitlement-free path: **Apple Shortcuts personal automation with
an NFC trigger**, calling Flint's existing App Intents (`StartSessionIntent`, `StartPomodoroIntent`).

| Property | Full Core NFC | Shortcuts fallback |
| --- | --- | --- |
| Entitlement | Required | **None** |
| App-controlled UX | Yes | No — user configures per-shortcut in Shortcuts |
| Per-tag identity in Flint | Yes | **No** — the shortcut does not pass a tag identity |
| Background | No (v1) | Can run automatically per Shortcuts settings |

This is a genuine product downgrade (no per-tag mapping), but it is a viable, honest fallback and it
is why an entitlement refusal does **not** sink the feature entirely. Escalate to this only after a
**written** refusal.

---

## 8. iOS hardware requirement summary

| Work | Simulator | Physical iPhone XS+ |
| --- | --- | --- |
| Payload/registry/resolver unit tests | ✅ XCTest | not needed |
| Capability-unavailable UI | ✅ (no radio in simulator) | recommended |
| Foreground scan | ❌ impossible | **required** |
| Entitlement behaviour | ❌ impossible | **required** |
| Background/locked states | ❌ impossible | **required** (documented limitations only) |
