# Architecture Proposal A — NFC Trigger Adapter for Existing Flint Rules
*Research proposal (Agent 1). Companion: `01-current-flint-architecture-audit.md`. Status: proposal only; nothing implemented.*

## 1. Objective/scope
Attach physical NFC stickers to **existing** Flint rules as a **trigger adapter only** — never a second automation engine.

## 2. Design principles
1. NFC is a **source/trigger**, never a new enforcement surface.
2. Tag → existing cause (start session `MANUAL_SESSION`/`DEEP_FOCUS`, or arm scheduled rule/Sleep window).

## 3. Integration points (exact files)
- **iOS:** CoreNFC (host app; monitor-extension NFC unverified); tag → `FlintSessionController.startBlockNow` (`FlintSessionController.swift:565`) with source `.nfc` / origin `.automation`; cause-kind mapping (`FlintSessionController.swift:612`); `FlintSessionSource` (`FlintSessionLifecycle.swift:5`), `FlintSessionOrigin` (`FlintSessionController.swift:98`); policy via `FlintProtectionPolicy.decideStart` (`FlintProtectionPolicy.swift:273`); shield via `FlintMonitor`/`ManagedSettings`. Tag registry: App Group UserDefaults (`flint.nfc.*`) via `FlintGroupStore`.
- **Android:** NfcAdapter → start session via `BlockRulesStore.startSessionIfIdle` (`BlockRulesStore.kt:46`), `EditorCommitmentStore.startTimer` (`EditorCommitments.kt:107`), or `BlocklistViewModel.saveSleep/saveRule` (`BlocklistViewModel.kt:250,298`); publish via `ActiveRulesBridge`/`EditorRulePublication` → `ActiveRulesHolder` → `BlockDecisionEngine.decide`.

## 4. Tag registration data model (local)
Record: `{ tagUID, action: start|stop, ruleID?, session?: {durationMinutes, breakLevel, allowList/appGroupID, name}, enabled }`. iOS: App Group UserDefaults key `flint.nfc.*` (Codable). Android: DataStore via core-datastore surfaces (local-only, ADR-002).

## 5. Offline behavior
Local-only registry + NFC; no network dependency; enforcement continues via monitor-extension/FGS once armed.

## 6. Duplicate-trigger prevention
Reuse idempotency: `startRequestID` (PC-03/PC-10), deterministic tag-derived request IDs, `startSessionIfIdle` atomicity, arbiter fences/queued reconciliation.

## 7. Lifecycle handling
Tag start → session start → auto-clear (`FlintSessionAutoClearPlan`, <15 min `intervalWillEndWarning`, bounded rearm; Android one-shot expiry/Timer) → end routes; stop tags → stop actions.

## 8. Reuse vs new
- **Reuse unchanged:** `BlockDecisionEngine`, `RuleClockProjection`, `EvaluationTimer`, `NextEvaluationBoundary`, `CommitmentPolicy`, `HarderWaitPolicy`, `ClockChangeGuard`, `SafetyFloor`; `FlintProtectionPolicy`, `FlintArbiter`, `FlintSessionController`, `FlintMonitor`, `FlintShield`, ledger.
- **New (proposed):** platform NFC glue, source/origin enum cases, tag registry storage, mapping, NFC tests, optional tag-management UI.

## 9. Open unknowns/risks (summary)
Background NFC delivery & CoreNFC feasibility; monitor-extension NFC; Android NfcAdapter foreground dispatch/FGS; `flint://open` handling gap; pool/token caps; contract gates.

## 10. Bottom line
NFC routes exclusively through existing session-start/arm authority paths; no second engine.
