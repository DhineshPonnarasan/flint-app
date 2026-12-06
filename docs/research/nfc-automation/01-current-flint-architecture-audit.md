# Flint Current Architecture Audit — Rules / Automation Surface (NFC Research Context)
*Research-only subagent deliverable. No repository files were modified.*

## 1. Scope and method
Deep audit of the automation/rules system, iOS (`FlintCore`) then Android (blocking stack), plus deep links, permissions, privacy manifests, testing. Findings are source-verified; inferences are flagged.

## 2. Verified facts
- **ADR posture:** ADR-001 (two native apps; no RN/Flutter/KMP for core); ADR-002 (local-first, no backend/accounts/analytics v1); ADR-010 (debug connected sandbox; release local-first); ADR-011 (personal vs managed authority); ADR-012 (authoritative protection contract: tier matrix, strongest-cause arbitration, scoped 5-min access, rolling 7-day Emergency Pass, global 60-min recovery, safety floor, truthful arming/recovery, versioned migration, local lifecycle events, PC-01…PC-84). Sources: `docs/architecture/00-architecture-decisions.md`.
- **iOS enforcement:** FamilyControls, ManagedSettings, ManagedSettingsUI, DeviceActivity, DeviceActivityReport; shield writes from monitor extension (`ios-app/Extensions/DeviceActivityMonitorExtension/FlintMonitor.swift:5-8`). Host app = config shell; extensions enforce.
- **Android enforcement:** AccessibilityService + UsageStatsManager → one pure `BlockDecisionEngine` (`android-app/blocking/blocking-engine/.../BlockDecisionEngine.kt:27`) → overlay/`BlockActivity`/`GLOBAL_ACTION_HOME`; FGS; `blocking-resilience`.
- **iOS conditional compile:** whole strict engine wrapped in `#if canImport(FamilyControls) && canImport(DeviceActivity) && canImport(ManagedSettings)` (e.g. `ios-app/Packages/FlintCore/Sources/FlintCore/FlintGatedRule.swift:3,377; FlintArbiter.swift:3,667; FlintSleepRulesController.swift:2,140; FlintRuleOccurrenceClock.swift:35,115) → iOS 18-era API requirement.
- **iOS persistence/authority:** `FlintDesiredRules` (`FlintRuleReloadEnvironment.swift:9`) via UserDefaults App Group (`flint.rules`, `flint.limits`, `flint.openLimit.rules`; `FlintRuleStoreKey.swift:4-18`); recovery/markers/ownership (`FlintRuleInitialization.swift`).
- **Android persistence/authority:** `EditorCommitmentStore` (`android-app/core/core-datastore/.../EditorCommitments.kt`), `EditorChange(upserts, deleteIds, limits, timerExit)`, `EditorCommitmentState(causes keys "rule:<id>"/"time:<pkg>"/"open:<pkg>"; pending; queued; timeline; quotaPeriodId); `BlockRulesStore` (`.../BlockRulesStore.kt`), `EditorRuleProjection` (in-editor runtime anchors).
- **Activation:** iOS `DeviceActivity` registrations (`flint.rule.<id>.i<incarnation>.r<revision>`, limits/openLimit/session/open/recovery carriers) → `FlintRuleMonitor.handle(.start/.end/.threshold)` → arbiter `applyQueued` → freeze → `applyProtection` → `ManagedSettings` shield. Android: `ActiveRulesBridge` → source-keyed `ActiveRulesHolder` (SOURCE_LEGACY/SOURCE_DATASTORE) → `BlockDecisionEngine.decide`; `EvaluationTimer`, `NextEvaluationBoundary`, `RuleClockProjection`, `CommitmentPolicy`, `HarderWaitPolicy`, `ClockChangeGuard`.

## 3. Rules deep audit
- iOS: `FlintGatedRule` protocol (domains schedules/limits/openLimits; kinds); `FlintScheduleRule`, `FlintLimitRule`, `FlintOpenLimitRule`; arbiter commit authority (revisions, queued changes, Harder waits, deferUntil, dominance); monitor; shield; init/recovery. Sleep = `FlintSleepRulesController` → mutations for fixed ids `sleep.night`/`sleep.morning` → arbiter → schedule → monitor → shield. Sessions = `FlintSessionController.startBlockNow` (source: manual/preset/shortcut/pomodoro/focusFilter/legacy/unknown; origin: appUI/shortcut/focusFilter/automation).
- Android: `BlockRule` (schedule==null ⇒ manual Block Now; `expiresAtEpochMs` one-shot session; transient `runtime`); Sleep = `SleepConfig.toRules()` → `sleep-window`/`sleep-morning` allow-list BlockRules → `EditorChange("Save Sleep")` → commit → publish → engine.

## 4. Sleep / session end-to-end (verified both platforms)
- Sleep iOS: config UserDefaults `flint.sleepConfig`, contractVersion 12, morning window derived, R-26 allow-list, R-27 tier adoption. Sleep Android: rules are single source of truth; `sleepConfigFrom` parses back.
- Sessions iOS: `startBlockNow(... source:origin:requestID:expectedRevision:replacing:confirmed:)`, `FlintProtectionPolicy.decideStart`, auto-clear plan (<15 min → `intervalWillEndWarning`; bounded rearm), end routes. Android: `session-` prefix + `expiresAtEpochMs`, `startSessionIfIdle`, `endTimerSession`.

## 5. Cause / trigger model (verified)
- iOS `FlintCauseState.Kind`: session, pomodoro, recurringSchedule, oneShotSchedule, sleep, timeLimit, openLimit (`FlintProtectionPolicy.swift:33-42`); causeID `"\(domain.rawValue):\(id):\(incarnation)@\(window?.identity ?? inactive)"`.
- Android `BlockCause`: reason ∈ {SCHEDULE, DEEP_FOCUS, MANUAL_SESSION, TIME_LIMIT, OPEN_LIMIT} (`BlockCause.kt:23-69`); `Verdict {Allow, Block(ruleId, reason)}`.
- **Conclusion:** today triggers are time boundaries, usage thresholds, manual, Focus, Shortcut/Siri, Pomodoro — **no external event-source (NFC/QR/location/app-open) field exists**.

## 6. Deep links / intents / privacy / testing / commands (verified)
- Deep link: `flint://open` (`GlanceShared/FlintGlanceModel.swift:69`), scheme in `ios-app/project.yml:71-73`; **in-app handling not located in source** (gap).
- iOS App Intents: `StartSessionIntent`, `StopSessionIntent`, `StartPomodoroIntent`, `FlintShortcuts` phrases, `FlintShortcutsRunner`, Focus filter. Android: none found.
- Privacy: `ios-app/Privacy/<target>/PrivacyInfo.xcprivacy`; entitlements; `project.yml` `GENERATE_INFOPLIST_FILE`, `NSSupportsLiveActivities`, CFBundleURLTypes. Android permissions incl. `PACKAGE_USAGE_STATS`, overlay, FGS, boot, battery exemption; no `isAccessibilityTool`.
- Commands: `make ios-gen/ios-build/ios-test`, `make android/android-test`, `make verify-ios`, `make verify-android`, `make verify`, `make gates DRY_RUN=1`; CI: `.github/workflows/{android-e2e,android-release-smoke,android,connected-services,ios-ui,ios,release,repository}.yml`.

## 7. Terminology mapping
Task brief "routines/automations" ↔ repo "rules / sessions / schedules / limits / Sleep" (+ internal "cause", "break level", "occurrence", "commitment", "tier"). A routine ≈ saved rule or a trigger-started session.

## 8. Verified vs Assumed
- **Verified:** source reads, ADR text, build/manifest reads, test inventory.
- **Assumed:** CoreNFC background feasibility, NfcAdapter behavior, App Link behavior, background NFC delivery, whether monitor extension can read tags, deep-link handling gap status.

## 9. Gaps/risks relevant to NFC
DeviceActivity pool (finite/undocumented); iOS 18 conditional compile gate; token caps; Harder-wait persistence; queued changes; time anchors; Emergency Pass; managed authority dormant; Play compliance; OEM battery; usage accuracy; DST/overnight.
