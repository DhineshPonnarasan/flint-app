# 07 — Competing architecture proposals

Two independent proposals were produced. Agent 1 built **Proposal A** from a full audit of the
existing rules engine; Agent 9 built **Proposal B** independently, without reading Proposal A or
any other agent's findings.

| Proposal | Author | Model | File | Core idea |
| --- | --- | --- | --- | --- |
| **A** | Agent 1 — Principal Mobile Architect | `opencode/flint-40b-free#max` | [`07a-proposal-a.md`](07a-proposal-a.md) | NFC as a *trigger adapter* into existing session-start / rule-arm authority paths; registry keyed by tag UID; reuse `startBlockNow` / `startSessionIfIdle` + ledger idempotency. |
| **B** | Agent 9 — Independent Principal Architect | `opencode/flint-40b-free#max` | [`07b-proposal-b.md`](07b-proposal-b.md) | Per-OS native implementations behind a thin contract, **no third-party library**; hybrid UID-hash + NDEF override; binary NDEF application record; explicit "not built in v1" list. |

Both proposals independently agree on the load-bearing conclusions:

1. **The brief's React Native + Expo premise is false** (ADR-001: two native apps, no RN/Flutter/KMP).
   Both agents refuted it from repository evidence independently.
2. **No second automation engine.** NFC is a source/trigger that must enter the existing rules
   pipeline — iOS via `FlintSessionController.startBlockNow` (new `FlintSessionSource.nfc`, existing
   `FlintSessionOrigin.automation`), Android via `BlockRulesStore.startSessionIfIdle` →
   `BlockDecisionEngine.decide`.
3. **Reuse, don't rebuild:** `FlintProtectionPolicy` / `FlintArbiter` / `FlintSessionController`
   (iOS) and `BlockDecisionEngine` / `RuleClockProjection` / `ActiveRulesHolder` (Android) are
   unchanged. New work is NFC glue, a source/origin enum case, tag registry storage, mapping and tests.
4. **Fully offline.** The registry is local (App Group UserDefaults on iOS, DataStore on Android);
   no network in the trigger path.
5. **Idempotency is reused, not reinvented:** iOS `startRequestID` / ledger operation-ID replay
   (PC-03, PC-10), Android `startSessionIfIdle` atomicity.

**Divergences** (resolved in [`13-architecture-decision-record.md`](13-architecture-decision-record.md)
and compared in [`08-architecture-comparison.md`](08-architecture-comparison.md)):

- **Identification strategy.** B proposes UID-hash as the authoritative registry key with an NDEF
  override; A also keys on `tagUID`. The Security Architect (06) and Hardware Specialist (05) both
  reject UID-based mapping as the *authoritative* key (UID is clonable, non-rotatable, and less
  private than a random token), and Agent 2's documented iOS finding states background taps carry
  **no UID at all**. Reconciliation: [`13-architecture-decision-record.md`](13-architecture-decision-record.md).
- **NDEF payload contents.** B puts *configuration* (duration, break level) on the tag; A and 06 put
  only an *opaque identifier* on the tag and keep all configuration in the local registry. The final
  decision follows 06 — see the ADR.
- **Background/terminated execution.** B is skeptical; A leaves it open; 02 documents Apple's
  background tag reading as real but notification-gated. Resolved with evidence in `02` and `12`.

**Bottom line:** the two proposals converge on the same architecture. Proposal B's *strictest*
reading (foreground-only, no third-party dependency, token-authoritative identity) is the one
adopted, because it is simultaneously the simplest and the one most consistent with the security
findings in `06`.
