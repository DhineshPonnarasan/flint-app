# 07 — UI/UX proposal

**Status:** proposal. No UI code changed; no new visual identity.
**Constraint:** every screen below is composed from components that already exist in the repository. No new colors, fonts, spacing scale, icon set, animation, or navigation paradigm.

---

## 1. Design principles for this feature

1. **One new noun, one new place.** "Routine" appears on Today (entry) and in Rules (management). It does not become a fifth tab.
2. **Truth over reassurance.** A routine that is not verified says so, with the same vocabulary the app already uses for degraded rules.
3. **Never re-decide for the user.** Tier and targets are pre-committed by the routine, but every weakening still goes through the existing confirmation/wait/defer flow.
4. **No new chrome.** Sheets keep `FlintSheetGrabber`; rows keep `FlintRow`/`FlintCard`; chips keep `ChipButtonStyle`/`FlintChip`.
5. **Copy states the platform truth.** "Starts automatically" is only used where the OS actually schedules it.

---

## 2. Navigation map

```
Today (existing tab)
├── routine chip row            → starts routine OR opens start sheet prefilled
├── "Start focus"               → StartFocusSheet (existing)
└── active routine card         → SessionView (existing) or routine detail (read-only)

Rules (existing tab)
├── Routines section            ← NEW section, above/below "Start from a template"
│   ├── routine row             → toggle (gated) / push detail
│   └── "New routine"           → Routine editor (push)
├── Schedules                   (unchanged)
├── Sleep / Morning Assist      (unchanged; optionally linked from a routine)
└── App limits / Open limits    (unchanged)

Insights (existing tab)         (unchanged in v1; routine attribution deferred)
You (existing tab)              (unchanged)
```

```mermaid
flowchart LR
  Today -->|tap chip| RunCheck{Ready?}
  RunCheck -->|yes, block-list| Session[SessionView]
  RunCheck -->|needs setup| StartSheet[StartFocusSheet prefilled]
  RunCheck -->|window-only routine| Detail[Routine detail read-only]
  Rules --> Routines --> Editor[Routine editor]
  Editor -->|save| Gate[RuleMutationFlow / EditorCommitmentDialog]
  Gate -->|applied| Rules
  Gate -->|confirm/wait/defer/deny| Gate
```

### 2.1 User journey (first useful routine)

```mermaid
flowchart TD
  A[Opens Flint, sees Today] --> B{Saw a routine chip?}
  B -->|no| C[Reads Today card / Start focus]
  B -->|yes| D[Taps 'Study · 09:00']
  D --> E{Routine ready?}
  E -->|needs apps| F[Start sheet prefilled: choose what rests]
  F --> G[Begin]
  E -->|ready, block-list| G
  E -->|window-only routine| H[Routine detail: 'Starts 09:00. Nothing to start now.']
  C --> I[Rules tab]
  I --> J[Routines section: 'Create a routine']
  J --> K[Name + When + What rests + Strictness]
  K --> L[Preview: apps, window, tier, platform truth]
  L --> M{Save}
  M -->|allowed| N[Armed / scheduled]
  M -->|Harder wait| O[Existing wait sheet → confirm]
  M -->|Hardcore active| P[Defer to occurrence end]
  M -->|capacity short| Q[Refusal + 'Save as manual only']
  N --> R[Today card: 'Study is on · until 12:00']
  G --> R
  R --> S{Ends naturally?}
  S -->|yes| T[Back to idle; history records the session]
  S -->|pass used| U['Recovery until 21:40' → resumes]
```

---

## 3. Entry points and discovery

| Surface | What appears | Source of truth |
|---|---|---|
| Today, above "Start focus" | Up to 3 routine chips: icon-less `ChipButtonStyle` label "Study · 09:00" | routine list |
| Today, when a routine window is active | `FocusedTodayCard`-style card: "Study is on · until 12:00" + "Why?" | derived state |
| Rules tab | "Routines" section with rows | routine list |
| iOS widget / Android Glance | Unchanged in v1; a routine name may appear as the cause label | status projection |
| Onboarding (later) | "What do you want more time for?" → seeds a template | **P1** |

**Discovery rule:** a user who never opens the Routines section must still see value — the chip row on Today is the primary discovery surface. This is why the chip row, not a settings page, is P0.

---

## 4. Routines overview (Rules tab)

**iOS** — inside `RulesView` (`ios-app/Flint/Features/Schedules/SchedulesView.swift:58`), as a section above "Start from a template" (`:123–132`).

**Android** — inside `BlocklistOverview` (`android-app/feature/feature-blocklist/.../BlocklistScreen.kt:379`), beside the existing Templates rail (`:521–534`).

```
┌ Routines ────────────────────────────────┐
│  Study                    09:00–12:00  ● │   ● = armed
│  Weekdays · Harder · 4 apps              │
│  ─────────────────────────────────────   │
│  Family Time              18:30–19:30  ◐ │   ◐ = not verified
│  Daily · Easy · allow-list               │
│  ─────────────────────────────────────   │
│  + New routine                           │
└──────────────────────────────────────────┘
```

- Row = `FlintRow` (iOS) / `FlintCard` (Android) with name, window summary, tier label, target count, state dot + spoken state.
- Toggle uses `EmberToggleStyle` (iOS) / existing switch (Android) and is **gated** exactly like a schedule toggle.
- Tapping the row pushes detail; tapping the state dot opens the same explanation the app uses for unarmed rules.

**Empty state:**
> "No routines yet. A routine saves the apps, time and strictness you keep choosing, so you can start it in one tap — or let it start on a schedule."
> Primary: "Create a routine". Secondary: "Start from a template".

---

## 5. Templates

Reuse the existing template cards, not a new carousel.

| Template | Window | Tier | Allow-list | What it compiles to |
|---|---|---|---|---|
| **Focus** | none (manual) or weekdays 09:00–12:00 | Harder | no | schedule rule + optional session |
| **Wind-down** | 22:30–07:00 | Harder | yes | **link to existing Sleep**, not a copy |
| **Connection** | 18:30–19:30 daily | Easy | yes | schedule rule (allow-list) |

- Templates prefill; they never lock fields.
- "Wind-down" must not create a second Sleep. If Sleep is already configured, the template offers "Use your Sleep window" and deep-links to the Sleep screen.
- Study / Deep Work / Reading / Gym are **name suggestions** inside Focus, not separate cards. This is deliberate (see `04-product-recommendation.md` §4).

---

## 6. Create routine (screen)

Push onto the existing `NavigationStack` (iOS, like `SleepModeView` at `SchedulesView.swift:111`) / a `BlocklistDestination` case (Android, `:108`).

```
Name            [ Study                    ]     (required, ≤64)
When            ( ) Start manually only
                (•) On a schedule            → days + start/end (TimePickerSheet)
                ( ) Both
What rests      [ Choose apps ▸ ]  or  [ Saved group ▸ ]
Strictness      [ Easy | Harder | Hardcore ]     (FlintSegmented)
Allowed instead ( ) No  (•) Yes → allowed apps/group
Preview         "Weekdays 09:00–12:00 · Harder · 4 apps + 2 sites.
                 Starts automatically on iPhone. On Android, blocks when you open a
                 protected app."
[ Save routine ]
```

Field-by-field rules:

| Field | Rule | Failure copy |
|---|---|---|
| Name | required, 1–64, trimmed | "Give this routine a name." |
| When | at least one of manual/schedule | "Choose how this routine starts." |
| Window | ≥15 min (iOS), start ≠ end, valid days | reuse existing schedule issue copy verbatim |
| Targets | non-empty; allow-list needs ≥1 allowed app | reuse `RuleDraftError` / `FlintSelectionIssue` copy |
| Tier | any; Hardcore shows the existing disclosure | existing Hardcore copy |
| Preview | always visible before save | — |

**Save path:** identical to the rule editor — `RuleMutationFlow` (iOS) / `EditorCommitmentDialog` (Android). The user sees confirm/wait/defer/deny using the existing sheet; there is no new mutation UI.

---

## 7. Edit routine

- Same screen, prefilled.
- Strengthening edits behave like a rule edit.
- Weakening edits against an active Harder occurrence → existing wait.
- Weakening against active Hardcore → `deferRequired`; the sheet says "Save for after this occurrence" and `QueuedRuleChangeView` shows the queued change (iOS) / queued row (Android).
- Editing a routine **never** mutates a running session's frozen targets.

---

## 8. Schedule configuration

Reuse `TimePickerSheet` (iOS `SchedulesView.swift:657`) and the Android day/time editor. No new time picker.

- Days use the platform's existing convention (iOS Monday-first UI, Calendar numbering in the model; Android ISO in the model). The routine model normalises to ISO and converts at the iOS boundary.
- Overnight windows are allowed and explained the same way as schedules.
- DST/time-zone behaviour is the existing rule behaviour; copy says "Uses your saved time zone (Europe/London)".

---

## 9. App selection

- iOS: `.familyActivityPicker` exactly as `StartFocusSheet.swift:59` and `ScheduleEditor`.
- Android: existing `AppPickerScreen` / `InstalledApps`.
- Saved groups (`FlintGroupStore` / `GroupsStore`) appear as one-tap chips, exactly as in `StartFocusSheet.groupChips` (`:191–206`).
- **No parallel selection system.** The routine stores group IDs and resolves them at compile/start time.

---

## 10. Protection settings

- Tier segmented control with the existing three options and the existing hint text ("Stop any time", "Stopping takes friction", "Locked until it ends").
- Hardcore selection triggers the existing confirmation dialog copy.
- Allow-list toggle shows the existing "allowed apps required" rule.
- **Platform disclosure line** (new copy, same typography as `flintSecondary`):
  - iOS: "Scheduled routines are enforced by iOS even when Flint is closed."
  - Android: "Scheduled routines are enforced when you open a protected app; Android cannot notify Flint at the exact start time."
  - Manual + allow-list on iOS: "Starting a routine manually is block-list only. Use a schedule for allow-list hours." (See `05-ios-android-feasibility.md` §7.)

---

## 11. Active routine state

**Derived, never stored.** Three surfaces, one truth:

| Surface | Copy | Derivation |
|---|---|---|
| Today card | "Study is on · until 12:00" | owned rule occurrence contains now |
| Rules row | "Armed" / "Not verified" | `FlintArmingHealth` observed activity |
| Session view (manual run) | existing session UI | `FlintActiveSession.ownerID` |

States:

```
idle        "Not running"              (no occurrence, no session)
scheduled   "Next: tomorrow 09:00"     (next occurrence known)
active      "On · until 12:00"         (occurrence contains now)
degraded    "Not verified"             (enabled, unarmed/unobserved)
suspended   "Recovery until 21:40"     (pass recovery)
failed      "Couldn't start" + reason  (last apply failed)
```

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> scheduled: window saved/armed
  idle --> active: manual start
  scheduled --> active: OS boundary / app open
  active --> idle: window ends / session completes
  active --> suspended: Emergency Pass
  suspended --> active: recovery ends
  scheduled --> degraded: registration missing
  active --> degraded: detector/permission lost
  degraded --> scheduled: rearmed
  idle --> failed: apply failed
  failed --> idle: retry
```

**Never** show "Protected" when `degraded`. This matches ADR-012 §1 and the existing health copy.

---

## 12. Routine completion

- Manual run: existing `SessionCompleteView` (iOS) / Android completion notification + history row. The routine name is the session name.
- Window: no completion screen; the Today card returns to idle and, if a session was never started, history records only what actually happened (no fabricated completion).
- Optional one-tap reflection is **P2**, never required.

---

## 13. Failure and degraded states

| Failure | UI | Action |
|---|---|---|
| iOS capacity shortfall | Inline card on save: "This routine needs 2 more iOS activity slots (18 of about 20 used). Free a slot in Rules, or use it as a manual routine." | "Open Rules" / "Save as manual only" |
| Registration not observed | Row state "Not verified" + same explanation used for schedules | "Check again" |
| Permission revoked | Existing health banner on Today/Settings (unchanged) | existing fix routes |
| Time uncertain / clock change | Existing `time_uncertain` copy | existing reconcile |
| Storage unavailable | Editor sheet: "Routines are unavailable right now. Your draft was kept." | retry |
| Android detector down | "Protection service isn't connected. Retry or check setup." | existing route |

No new error taxonomy: reuse the app's existing health and mutation outcomes.

---

## 14. Delete and disable

| Action | Behaviour | Copy |
|---|---|---|
| Disable | Owned rule turned off through the gate; record kept | "Turned off. Your rule history stays." |
| Re-enable | Re-arms; may hit capacity | existing arming messages |
| Delete | Delete owned rules; drop record when none remain; if Hardcore active → defer | "This routine ends at 12:00, then it will be deleted. [Delete anyway? / Keep]" |
| Delete while disabled | Immediate | "Delete this routine? The apps and schedule it created will be removed. Your other rules are not touched." |

---

## 15. Overlap and conflict messaging

- Two routines overlapping: Today shows the **strongest** cause as the headline and a secondary line "Also active: Family Time".
- Manual start while a routine window is active: the start sheet shows the existing "Replace the running session?" confirmation only when a *session* is running; a window is not a session and is not replaced.
- Weakening across routines: existing deny/wait copy, naming the blocking cause.
- Tapping "Why?" opens a read-only list of contributing causes (name, tier, until) — the same data already in the status projection; no new engine call.

---

## 16. Emergency Pass

- Unchanged. Available from the session/shield surface as today.
- Routine surfaces only *reflect* recovery: "Recovery until 21:40" and a disabled action.
- The routine UI never offers to spend a pass directly; it routes to the existing pass sheet.

---

## 17. Accessibility

| Requirement | Implementation |
|---|---|
| Dynamic Type / font scaling | All text uses `FlintFont` / existing Compose typography; no fixed-height text containers; test at AX5 |
| Tap targets | ≥44×44 (iOS), ≥48 dp (Android); chips already 44 |
| VoiceOver/TalkBack | Routine row is one element: "Study, weekdays 9 AM to 12 PM, Harder, armed"; state dot is not the only carrier |
| Color independence | State uses text + shape, not colour alone |
| Reduce Motion | No new animation; existing transitions only |
| Focus order | Routine section follows the Rules header, before Schedules |
| Custom actions | "Start", "Edit", "Turn off" as rotor/custom actions |

---

## 18. Localization

- All new strings go through the existing string mechanism (iOS `LocalizedStringResource` where used; Android `stringResource` — note the repo's known partial-localization debt).
- Copy avoids idioms ("brick phone", "deep work" as a proper noun where avoidable) and avoids concatenated sentences.
- Window strings are composed from existing time formatters (`SleepPresentation.clock` pattern, `TimeText` on Android).
- Do not ship a template name that cannot be translated ("Touch Grass" style names are avoidable).

---

## 19. Explicitly not adding

- No fifth tab, no new nav bar, no onboarding carousel in v1.
- No new colours, gradients, illustrations, or icons; no new motion.
- No streak/goal UI in the routine surface (separate feature, contested).
- No "AI suggestions" or auto-adjusting tiers.
- No routine sharing UI.
- No NFC setup flow until the platform path exists.

---

## 20. UX acceptance criteria

1. A first-time user can create a block-list routine with a window in **under 2 minutes**, timed on device.
2. The Today chip starts the routine in **one tap** and reflects the real result (started / needs setup / not verified).
3. The Rules row never claims "armed" unless the registration is observed.
4. Every failure state has a named cause and a route to fix it.
5. No routine action can delete, weaken, or rename a non-owned rule.
6. All screens pass AX5 large-text and VoiceOver/TalkBack labelling on a physical device.
