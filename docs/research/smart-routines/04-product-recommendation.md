# 04 — Product recommendation

**Status:** proposal for founder decision. No implementation.
**Related:** `01-problem-definition.md`, `05-ios-android-feasibility.md`, `06-architecture-and-repository-map.md`.

---

## 1. The recommendation in one paragraph

Build **one small primitive**: a *saved boundary definition* that owns an existing rule set and has **two entry paths** — a scheduled window and a manual start — with a state display derived from actual arming/session state. Do **not** build a general automation platform, a second scheduler, or a six-archetype taxonomy. Ship three seed templates (Focus, Wind-down, Connection), keep Sleep as the existing first-class feature it already is, and treat "Study", "Deep Work", "Gym", "Reading" as *content variants of Focus*, not separate mechanics.

**Why:** the repository already enforces windows, sessions, allow-lists, tiers, breaks and passes correctly. The only missing capability is a persisted definition that spans manual and scheduled entry and reports its own truth. Everything beyond that is packaging that increases surface area without adding capability.

---

## 2. Alternatives evaluated (do not skip this)

| Option | What it is | Cost | Solves | Fails | Verdict |
|---|---|---|---|---|---|
| **A0. Do nothing** | Existing schedules + Timer + presets | zero | Enforcement | Setup repetition remains; no cross-entry definition | Insufficient, but the correct baseline to beat |
| **A1. Improve presets only** | Templates prefill the *existing* editor (already 4 iOS / 5 Android) | very low | First-run setup | No persistence, no repeat use, no state | **Cheapest experiment; must be the control** |
| **A2. Saved configuration only** | Named (group, duration, tier) that prefills a session | low | Re-picking targets | No window; no scheduled entry | Good if A6 shows users only want reuse |
| **A3. Routine = owned compilation** (recommended) | Persisted definition → compiles to existing schedule rule(s) + can start a session | medium | Reuse + scheduling + legibility + no drift | Adds ownership/ID/reconciliation machinery | **Recommended** |
| **A4. General automation platform** | Trigger/action graph (time, NFC, location, app-open, Focus) | high | Theoretical flexibility | New scheduler, new failure surface, unsupportable on iOS; overlaps OS automations | **Reject** |
| **A5. Bundle with goals/streaks/challenges** | Routine + gamification | high | Perceived richness | No evidence; guilt risk; scope explosion | **Reject for v1** |

**Decision rule:** if A1 (prefill) achieves the same repeat-use as A3 in a 2-week test, do not build A3.

---

## 3. What a routine is (precise)

A routine is a **named owner of existing causes** with exactly two projections:

```
Routine
├── metadata: id, name, enabled, tier, timeZoneID, revision, schemaVersion
├── window:   Schedule? + windowTargets(mode, groupIDs)         ← projection 1: schedule rule
└── manual:   durationMinutes? + manualTargets(mode, groupIDs)  ← projection 2: session

Targets are stored PER PROJECTION, not once. A window may be an allow-list
(selection = permitted apps); a manual run is block-list (selection = blocked
apps). The same selection blob means opposite things in the two modes, so a
single shared `targets` field would silently invert protection on run-now.
v1 restricts `manualTargets.mode` to block-list on iOS (see 05 §7).
```

A routine **is not**:
- a rule store (it compiles into the existing one),
- a session (it starts one),
- a scheduler (the OS/engine schedules),
- a policy engine (the arbiter decides).

**Invariant:** a routine never contains a behaviour that the underlying platform cannot already perform. If a capability is missing (iOS run-now allow-list), the routine exposes the window path only and says so.

**Tier is chosen at creation, never escalated automatically.** On Android, raising an existing rule's tier returns `ALLOW_AFTER_DISCLOSURE`, and the source explicitly includes automation in that rule; a routine therefore cannot auto-raise strictness at a boundary. On iOS the arbiter likewise requires explicit confirmation for a tier increase. Routines pre-commit the tier at save time; later raises are ordinary user-confirmed edits.

---

## 4. Archetypes: collapse six into three (+ custom)

The blueprint proposes Study, Deep Work, Sleep, Morning, Reading, Gym, Family Time. Mechanically these are **three** distinct intents plus content:

| Archetype | Trigger | Window | Targets | Tier | Allow-list | Duration | Start/end semantics | Failure behaviour | Expected benefit | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|
| **Focus** (Study, Deep Work, Reading, Gym) | manual + optional window | e.g. weekdays 09:00–12:00 | user's distracting apps/sites | Harder default, Easy/Hardcore available | **No** (block list) | manual 25–120 min | window end, or session timer | degraded banner if unarmed; run-now falls back to session | fewer re-decisions; pre-committed tier | **P0** |
| **Wind-down** (Sleep, Morning) | window only | bedtime→wake, morning tail | everything except allowed apps | Harder default | **Yes** | window | existing Sleep semantics | existing Sleep health | already shipped | **Do not duplicate — link to existing Sleep** |
| **Connection** (Family Time, meals) | manual + optional window | e.g. daily 18:30–19:30 | everything except calls/maps/allowed | Easy/Harder | **Yes** | window or 60 min | window end | **iOS manual run cannot be allow-list** → hide run-now, explain | presence without phone | **P0 window; manual is P1/Android-only** |
| Custom | manual + optional window | user | user | user | optional | user | as above | as above | — | **P0 (this is the same primitive)** |

**Consequence:** shipping six named templates is *content*, not architecture. Start with three seeds and let users name their own. "Gym Time" is Focus with a different name; inventing separate mechanics for it would be overengineering.

**Sleep caution:** Flint already has Sleep/Morning as a first-class feature with its own controller, fixed rule IDs, tier adoption, and health. A routine must **reference** it (e.g. "this routine includes your Sleep window") or omit it. Re-implementing Sleep inside routines would create two owners for the same window — a direct violation of the protection contract.

---

## 5. Trigger evaluation (P0/P1/P2)

| Trigger | Value | Platform reality | Priority |
|---|---|---|---|
| **Manual (in-app)** | Highest; validates the primitive | Both platforms; existing session start | **P0** |
| **Recurring window** | High; the "automation" users actually get | iOS: OS-scheduled, host-independent. Android: enforced on foreground evaluation, no boundary event | **P0** |
| **Widget / home-screen shortcut** | Medium; reduces taps | iOS widget is read-only today; Android Glance is display-only. Needs a deep link, not new enforcement | **P1** |
| **Shortcuts / Siri (iOS)** | Medium | App Intents exist; add a "run routine" intent that resolves a routine ID to the same start path | **P1** |
| **Focus Filter (iOS)** | Medium for Apple users | Existing `SetFocusFilterIntent`; map Focus → routine ID. Not available on Android | **P1** |
| **NFC tag** | Low–medium; high demo value, unproven retention | **No NFC code exists on either platform**; iOS entitlement unapproved; no Android NFC hardware in the current test setup | **P2 (blocked)** |
| **Notification action** | Low | Adds a notification engine | **P2** |
| **Location / app-open / geofence** | Low | New permissions, new failure modes, Play/App Store risk | **Reject** |
| **Routine sharing** | Unknown | Needs export/import; no evidence of demand | **P2** |

The blueprint's own evidence (E11) shows physical tap-to-block already exists on campuses, so NFC is not a differentiator. It is a *trigger convenience* and must never be the only way to enter a routine.

---

## 6. The mechanism Flint is missing (and should consider separately)

The strongest evidence in the entire review is for **brief friction with an explicit option to dismiss** (E1). Smart Routines does not provide that. If the founders want the best-evidenced behaviour change, it is a separate, small feature:

- optional, per-app or per-routine,
- shows the user's own stated intention,
- offers "leave" (primary) and "continue anyway" (secondary),
- never blocks emergency/allow-listed apps,
- disabled by default, no guilt copy.

On iOS this is only possible within approved APIs (Shield configuration/action, or Shortcuts-driven flows), and must not claim universal launch interception. On Android it is possible via the existing overlay path.

**Recommendation:** keep it **out of the routine v1 scope**, but do not pretend routines replace it. Sequence it as a separate experiment after routines prove adherence value.

---

## 7. P0 scope (the smallest useful release)

| # | Capability | Acceptance |
|---|---|---|
| P0-1 | Create/edit/delete a routine (name, targets, tier, optional window, optional manual duration) | Persists across restart; edits never touch non-owned rules |
| P0-2 | Window projection | Compiles to exactly one existing schedule rule per routine; arms through the existing arbiter; idempotent re-apply |
| P0-3 | Manual projection (block-list only) | Starts the existing session path with the routine's targets/tier; deterministic request ID; double-tap is a no-op |
| P0-4 | Derived state | `idle / scheduled / active / degraded / suspended / failed` from real state; never a stored boolean |
| P0-5 | Ownership safety | Routine rules are **labelled, not silently hidden**: they stay visible to the rule list, status projection, Emergency Pass scope and shield copy. Delete removes only owned rules; deferred deletion respected. |
| P0-6 | Capacity guard (iOS) | Predictive count over persisted enabled rules + limits + an active session; warn near the empirical cap; hard-refuse only after a real registration failure. Never removes another rule. |
| P0-7 | Three seed templates | Focus, Wind-down (link to Sleep), Connection; all editable |
| P0-8 | Honest copy | "09:00–12:00", never "90 minutes" for a window; states when manual allow-list is unavailable |

**Explicitly not P0:** goals, streaks, challenges, insights attribution, shared routines, NFC, mindful friction, screen-free handoff, cross-device sync.

---

## 8. What would make users adopt it repeatedly (hypotheses)

1. It appears where the decision is made (Today), not in a settings subpage.
2. One tap enters the boundary; no confirmation for Easy, existing confirmation for Harder/Hardcore.
3. The state is legible: "Study · 09:00–12:00 · armed" vs "not verified".
4. Editing is cheap and never silently changes a running commitment.
5. It fails honestly and tells you what to fix.

## 9. What would make them abandon it

- A scheduled window that silently does not arm.
- A manual run that behaves differently from the window without saying so.
- Being asked to re-select apps for the "same" routine.
- Guilt copy or streak loss.
- Being unable to escape (over-strict defaults).
- A second place to manage rules that disagrees with the first.

---

## 10. Positioning (for founder review)

**Do not position as:** "automation", "AI", "a second brain for your habits", "Opal but free".

**Position as:** *"Save the boundary you already decided on. Start it, or let it start. See whether it is actually on."*

This is defensible because it is literally what the software does, and it maps to the verified product gap.

---

## 11. Founder decisions

1. Approve A3 (owned compilation) or run the A6 experiment first.
2. Approve three archetypes instead of six named routines.
3. Decide whether Wind-down is *linked* to Sleep (recommended) or duplicated.
4. Decide whether Connection's manual path ships Android-only (honest divergence) or waits.
5. Decide whether the friction/dismiss mechanism is a separate funded experiment.
