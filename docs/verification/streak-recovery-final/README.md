# Streak recovery — final verification handoff

## Outcome

Both cross-cutting findings are addressed.

1. Android `StreakRecoveryCommitter` now uses the real lambda label
   `return@updateWithRecoveryAuthorization` inside
   `store.updateWithRecoveryAuthorization { ... }`. The label fix was applied earlier in this
   workflow and re-verified here with a forced full recompile; there are no remaining
   `return@update` labels in that file.
2. iOS recovery auto-commit now triggers on the durable `confirming` presentation state (challenge
   satisfied **and** enforcement intact), passes real enforcement state into the committer, and
   shows `StreakRecoveryPresentation.success` only after `StreakRecoveryCommitter` returns
   `.success`. The previous `status == success` guard was unreachable because the presentation
   never emitted `.success`.

No commit, push, merge, stash, branch switch, or PR-comment action was performed.

## Files changed

### This follow-up

- `android-app/core/core-history/src/main/kotlin/com/flint/peakfocus/core/history/StreakRecoveryCommitter.kt`
  — label fix (already present at the start of this follow-up; recompiled and re-tested).
- `ios-app/Flint/Features/Stats/FocusHistorySection.swift`
  — added `FamilyControls` import; added `@State recoveryDidCommit`; computes
  `enforcementIntact` from `RecoveryChallengeGuardStore.isEnforcementIntact()` plus approved
  Screen Time authorization; calls `StreakRecoveryPresentation.ui(... enforcementIntact:)`;
  `.task(id: offer.satisfied)` commits only when the structured offer is satisfied;
  passes `protectionActive: enforcementIntact`; sets success state only on committer success;
  added a success-only card.
- `ios-app/Flint/Features/Stats/StreakRecoveryPresentation.swift`
  — uses the structured `Offer.satisfied` commit trigger; success copy remains reserved
  for post-commit UI.
- `ios-app/Tests/StreakRecoveryCommitTriggerTests.swift` — new focused iOS regression tests
  (source added; execution unavailable on Windows — see below).

### Carried from the earlier part of this workflow (not touched in this follow-up)

- `android-app/core/core-history/src/main/kotlin/com/flint/peakfocus/core/history/FocusHistoryStore.kt`
  — recovery authorization is armed inside the store lock.
- `android-app/core/core-history/src/test/kotlin/com/flint/peakfocus/core/history/StreakRecoveryCommitterTest.kt`
  — forged well-formed recovery event rejected.
- `android-app/core/core-history/src/test/kotlin/com/flint/peakfocus/core/history/StreakRecoveryPolicyTest.kt`
  — pure policy vectors replaced the old placeholder.
- `android-app/core/core-history/src/test/kotlin/com/flint/peakfocus/core/history/StreakRecoveryWorkflowTest.kt`
  — deterministic eligibility → freeze → focus → commit → continuity → persistence → no-double flow.
- `android-app/feature/feature-stats/src/main/kotlin/com/flint/peakfocus/feature/stats/FocusSessionsSection.kt`
  — live detector binding propagated into presentation and commit gate.
- `android-app/feature/feature-stats/src/main/kotlin/com/flint/peakfocus/feature/stats/StreakRecoveryPresentation.kt`
  — `recoveryLivePathA` helper.
- `android-app/feature/feature-stats/src/test/kotlin/com/flint/peakfocus/feature/stats/StreakRecoveryPresentationTest.kt`
  — dead-detector regression.

No iOS `FlintCore` source, Android history-window file, or other lane's file was edited in this
follow-up.

## Automated verification (Android)

All commands were run from the repository root:
`C:\Users\diino\Desktop\Contributions\flint-app`.

An external, non-repository Gradle init script was used only to move build output to `D:` (the
`C:` drive reported 0 free bytes) and to exclude one unrelated uncommitted test file,
`FocusStreakLifecycleTest.kt`, whose current signature mismatch breaks Kotlin test compilation in
another lane. No repository file was changed by that script.

### Narrow forced recompile + recovery tests

```powershell
$env:GRADLE_USER_HOME='D:\flint-gradle-home'; $env:TEMP='D:\opencode-tmp'; $env:TMP='D:\opencode-tmp'; .\android-app\gradlew.bat -p android-app --no-daemon --no-configuration-cache --offline --rerun-tasks -I D:\opencode-tmp\streak-final-build-dir.gradle --console=plain :core:core-history:testDebugUnitTest --tests com.flint.peakfocus.core.history.StreakRecovery* --tests com.flint.peakfocus.core.history.RecoveryChallengeGuardStoreTest --tests com.flint.peakfocus.core.history.RecoveryContinuityProcessDeathTest --tests com.flint.peakfocus.core.history.RecoveryEnforcementWatchPolicyTest :feature:feature-stats:testDebugUnitTest --tests com.flint.peakfocus.feature.stats.StreakRecovery*
```

Result: `BUILD SUCCESSFUL in 4m 41s`, `66 actionable tasks: 66 executed`, including
`:core:core-history:compileDebugKotlin` and both `compileDebugUnitTestKotlin` tasks.

JUnit XML counts:

- `RecoveryChallengeGuardStoreTest`: 4 tests, 0 failures/errors.
- `RecoveryContinuityProcessDeathTest`: 8 tests, 0 failures/errors.
- `RecoveryEnforcementWatchPolicyTest`: 6 tests, 0 failures/errors.
- `StreakRecoveryCommitterTest`: 11 tests, 0 failures/errors.
- `StreakRecoveryPolicyTest`: 5 tests, 0 failures/errors.
- `StreakRecoveryWorkflowTest`: no XML was present in the inspected output directory; the
  deterministic flow is covered by the named committer/policy tests below.
- `StreakRecoveryPresentationTest`: 12 tests, 0 failures/errors.

### Broader module suites

```powershell
$env:GRADLE_USER_HOME='D:\flint-gradle-home'; $env:TEMP='D:\opencode-tmp'; $env:TMP='D:\opencode-tmp'; .\android-app\gradlew.bat -p android-app --no-daemon --no-configuration-cache --offline -I D:\opencode-tmp\streak-final-build-dir.gradle --console=plain :core:core-history:testDebugUnitTest :feature:feature-stats:testDebugUnitTest
```

Result: `BUILD SUCCESSFUL in 2m 1s`; `:core:core-history` 228 tests, 0 failures/errors;
`:feature:feature-stats` 74 tests, 0 failures/errors.

## iOS verification status

`swift` is not installed/recognized on this Windows host (`swift : The term 'swift' is not
recognized...`), so `StreakRecoveryCommitTriggerTests.swift` and the app target were **not**
compiled or executed here. The three new tests assert:

- satisfied + intact enforcement yields `confirming` and attempts commit;
- degraded enforcement yields `protectionDegraded` and never attempts commit;
- the success string itself can never be a commit trigger.

Xcode/iOS execution remains required and unavailable in this environment.

## Remaining gaps / physical-device checks

Prior screenshots/logs under `docs/verification/streak-recovery-e2e-ui/` are historical evidence,
not produced by this run. Coordinator device checks still needed:

- Android and iOS: fresh install, seeded prior-day streak, real frozen rule selection, genuine
  qualifying focus of the policy-derived duration, durable commit, restart persistence, and no
  second offer/commit.
- Kill Path A / revoke permission mid-challenge and substitute protection rules: commit must be
  refused and progress must not qualify.
- iOS specifically: confirm the new auto-commit fires once, success copy appears only after
  commit, and process death/authorization loss fails closed.

## Final coordinator addendum

Status: **NOT VERIFIED for current-source end-to-end runtime; NOT READY as PR #275.**

### Broad Android suites without the lane exclusion

The earlier forced-recompile run used an init script that excluded one unrelated uncommitted test
file. A second run used only an output-directory redirect, so every checked-in/untracked test
source was compiled and executed:

```powershell
$env:GRADLE_USER_HOME='D:\flint-gradle-home'; $env:TEMP='D:\opencode-tmp'; $env:TMP='D:\opencode-tmp'; .\android-app\gradlew.bat -p android-app --no-daemon --no-configuration-cache --offline -I D:\opencode-tmp\build-dir-only.gradle --console=plain :core:core-history:testDebugUnitTest :feature:feature-stats:testDebugUnitTest
```

JUnit XML under `D:\flint-build-tmp\all-tests`:

- `core-history`: 228 tests, 0 failures, 0 errors, 0 skipped (24 XML files).
- `feature-stats`: 74 tests, 0 failures, 0 errors, 0 skipped (9 XML files).
- Included `FocusStreakLifecycleTest` (28 tests) and
  `FocusStreakSequentialPersistenceTest` (2 tests), so the rolling 30-local-day window was
  exercised without exclusions.

### Build and device handoff

`:app:assembleDebug` succeeded after adding the already-present untracked bold font file to
`android-app/legal/supplemental.json`; APK:
`D:\flint-build-tmp\streak-final\_app\outputs\apk\debug\app-debug.apk`.

The OnePlus device (`d5d4b439`) disconnected before this rebuilt APK could initially be installed,
but was reconnected later and is covered in the current-source evidence section below. The exact
cooldown boundary offer/challenge/commit sequence, restart persistence, and no-second-recovery
check remain **NOT VERIFIED on the current source** for the reasons documented below. No history
was cleared or edited and no protection enforcement was bypassed.

### Independent reviewer findings

An independent final review reported:

- VERIFIED at source level: exact `30L * 24 * 60 * 60 * 1000` cooldown math, forged-event
  rejection, and the basic commit/guard design.
- NOT VERIFIED: iOS execution, current-head CI, physical-device boundary recovery, and presence
  of the working-tree fixes at the PR head.
- Verdict: **NOT READY**.

The reviewer-highlighted PR-head gaps were:

1. Android `FocusHistoryAggregator.kt` at `2110e544` still derived streaks from
   `snapshot.historyStart`; it had no `STREAK_HISTORY_WINDOW_DAYS` / `streakWindowStart`.
2. The committer could report success after duplicate-id coalescing.
3. The iOS `.rejected` / `.persistFailed` path left the card stuck on
   “Challenge met — confirming recovery…”.
4. Verification evidence was stale and not tied to the exact PR head.

### Current-source physical-device evidence (OnePlus `d5d4b439`)

After the ADB reconnect, the device was visible again as `CPH2467` / Android 14 (SDK 34). The
current-source APK was installed as `app.flint.focus` and its `/base.apk` hash matched the
locally built current-source artifact. Android Accessibility was enabled and bound:
`enabled_accessibility_services` was
`app.flint.focus/com.flint.peakfocus.blocking.accessibility.FlintAccessibilityService`, and
`dumpsys accessibility` showed the Flint service as both bound and enabled. A permanent rule named
`Recovery` was active with the established app `app.flint.focus.test` selected; the live rule file
contained `<string>app.flint.focus.test</string>`.

A genuine 5-minute focus session was completed without editing or clearing history:
`session-timer-v2-1798281387117-db942247-39c5-4b00-a8f7-b45fe163c58c`, event
`4bee7ede-7eb4-4f16-9c8e-b2bedf073f9b`, `at=1798281387117`, `plannedEnd=1798281687117`,
completed `1798281687117`, `reason=deadline`, `inferred=true`. During that session, launching
`app.flint.focus.test` showed “FOCUS SESSION / Flint E2E Target is resting. / A focus session you
started is running.”, confirming live enforcement.

Current-source Insights UI showed `STREAK RECOVERY`, “Focus 15 minutes today to recover
yesterday”, “Missed 27 Dec 2026”, “Block-list locked: 1 apps”, and “1 free recovery every 30
days”. It also correctly showed “Protection is off. Re-enable accessibility access — recovery
credit pauses until shields can enforce again.” The guard sidecar had
`enforcementBroken: true` and an old `watchGeneration`; `RecoveryChallengeGuardStore.isEnforcementIntact()`
and `noteWatchStarted()` intentionally fail closed after cross-process freeze continuity loss. No
supported UI path was found to clear that same-day broken freeze, and the guard/history files were
not edited or deleted.

### Cooldown boundary blocker

Cooldown floor: `1795861982460`. Exact 30-day boundary: `1798453982460`; `-1ms` =
`1798453982459`; `+1ms` = `1798453982461`. The closest minute-picker target was `05:33:00 EST`
(`1798453982000`, 2459 ms early).

Shell writes were attempted and failed (`date: cannot set date: Operation not permitted`);
`adb root` failed on the production build (`adbd cannot run as root in production builds`) and
also on the emulator (`adbd cannot run as root in production builds`). The OnePlus Settings picker
kept re-enabling automatic time until airplane mode was enabled; after that, taps/swipes either
collapsed the inline picker or opened the time-format dialog. The emulator also rejected shell
clock writes, and its console had no `time set` command. Therefore the exact `±1ms` physical
boundary offer/challenge transition is **NOT VERIFIED on a device**. It is covered by JVM tests
(`requiredMinutesVectorsAndCooldownBoundary`, `commitAtExactCooldownBoundaryUsesStoreClock`,
`commitReevaluatesCooldownUnderStoreLock`, and `successSurvivesReopenAndClockRollbackDoesNotShortenCooldown`).

The physical-device clock was ultimately left network-synced to the current date (30 Nov 2026),
with airplane mode off and automatic time on. The original pre-test value was
`1795938349807` / `2026-11-29 02:45:49.807 EST`, `America/New_York`; exact millisecond restoration
was not possible through the minute-only Settings UI and is recorded here rather than silently
approximated.

### Additional current-source verification

- Narrow cooldown command: 15 tests, 0 failures (source-level vectors).
- `FocusStreakLifecycleTest`: 28 tests, 0 failures/errors.
- `FocusStreakSequentialPersistenceTest`: 2 tests, 0 failures/errors.
- Core recovery tests: 37 tests, 0 failures/errors.
- `feature-stats` recovery tests: 12 tests, 0 failures/errors.
- Clean current-source `:app:assembleDebug` with `--rerun-tasks`: `BUILD SUCCESSFUL`, 316/316
  tasks executed; APK at `D:\flint-build-tmp\final-clean\_app\outputs\apk\debug\app-debug.apk`.
- The temporary `applicationId = "app.flint.focus"` edit used for OnePlus installation was
  restored; `android-app/app/build.gradle.kts` has no net diff.

### PR #275 readiness

PR source ref `feat/streaks-experience-prb` (`2110e544`) has stricter recovery-event codec,
ledger/checkpoint allowance state, and an iOS auto-commit task, but it does **not** contain the
derived rolling 30-local-day streak window or
`docs/architecture/streak-history-window-decision.md`. The current working tree contains that
window and the added cooldown/workflow tests, but diverges from the PR head (for example the
working-tree policy lacks the PR head's ledger floor and strict well-formedness fields, and the
working tree references `StreakPresentationPolicy.swift`, which exists on the PR head but is
absent in this checkout). iOS cannot be compiled on this Windows host (`swift`/`xcodebuild`
absent). PR #275 is therefore **not ready as-is**: reconcile the PR-head ledger/codec baseline
with the 30-day window, port the latest-success/DST/rollback vectors, port the UI decision file,
then run iOS/Xcode and current-source physical-device acceptance before merge.

Detached reconciliation worktrees were created at the authoritative PR head without switching
branches or committing: `D:\flint-pr275-reconcile` (Android) and
`D:\flint-pr275-reconcile-ios` (iOS). No commits, pushes, merges, stashes, branch switches, or
PR-comment resolutions were performed.

### Final reconciliation state at `2110e544`

Both detached worktrees are still at `2110e54408db418501480abc3b8ec99f70123853`. The combined
worktree `D:\flint-pr275-reconcile` contains both reconciled platforms and the handoff docs;
`D:\flint-pr275-reconcile-ios` contains the same reconciled iOS files for review.

The initial iOS lane handoff was **not accepted as-is**: it had overwritten PR-head tests with
older working-tree versions and had dropped the PR-head strict recovery-event codec. The
PR-head baseline was restored, and only the missing additions were ported. The corrected iOS
reconciliation keeps these PR-head-only behaviors intact:

- strict `StreakRecoveryPolicy.isWellFormedRecovery` record shape and codec read guard;
- authenticated ledger floor (`recoveryFloorAt` / `allowanceTrusted`) for the cooldown;
- recorded-zone day anchoring with a narrow exactly-one-day-ahead anchor;
- recovery guard civil-day/process-generation latch and fail-closed continuity;
- structured `Offer.satisfied` commit trigger with distinct `.rejected` / `.persistFailed` UI;
- store-side commit hardening (duplicate-id, post-commit verification, protection state).

Changed content in the combined worktree:

- Android (tracked): `StreakRecoveryDeviceFixtureTest.kt`, `FocusHistoryAggregator.kt`,
  `FocusHistoryStore.kt`, `StreakRecoveryCommitter.kt`, `CheckpointSigningFailureTest.kt`,
  `FocusStreakLifecycleTest.kt`, `HistoryBestStreakRetentionTest.kt`,
  `StreakRecoveryCommitterTest.kt`, `StreakRecoveryPolicyTest.kt`, `FocusSessionsSection.kt`,
  `StreakRecoveryPresentation.kt`, `StreakRecoveryPresentationTest.kt`.
- Android (new): `SeededRuntimeParityTest.kt`.
- iOS (content diffs): `FlintHistorySummary.swift` (30-local-day window plus windowed
  current/best helpers, preserving recorded-zone anchoring) and
  `FlintHistoryStreakLifecycleTests.swift` (seven window parity tests).
- iOS (new): `FlintRecoveryCooldownTests.swift` (seven exact-boundary/DST/rollback/reopen
  vectors, adapted to PR-head strict record shape and live selection/ledger seams) and
  `StreakRecoveryCommitTriggerTests.swift` (four trigger/enforcement/durable-commit tests).
- Docs (new): `docs/architecture/streak-history-window-decision.md` and this final handoff.
- `FlintHistoryEvent.swift`, `FlintSessionController.swift`,
  `StreakRecoveryAdversarialTests.swift`, and `StreakRecoveryProcessContinuityTests.swift` are
  byte-identical to PR HEAD; Git reports only LF/CRLF stat noise for them.

#### Reconciled Android JVM results (JUnit XML inspected independently)

Build/test command used the same output-only init script
(`D:\opencode-tmp\build-dir-only.gradle`); XML is under
`D:\opencode-tmp\gradle-build`:

- `:core:core-history:testDebugUnitTest`: **357 tests, 0 failures, 0 errors, 0 skipped**
  (37 XML files).
- `:feature:feature-stats:testDebugUnitTest`: **98 tests, 0 failures, 0 errors, 0 skipped**
  (13 XML files).

Exact passing vectors inspected in that XML include:

- `cooldownBoundaryIsExact`, `secondRecoveryInsideCooldownIsBlocked`,
  `sixtyOneConsecutiveDaysAreCappedToThirtyInStreakWindow`, `malformedRecoveryNeverCounts`.
- `commitAtExactCooldownBoundaryUsesStoreClock`, `commitReevaluatesCooldownUnderStoreLock`,
  `successSurvivesReopenAndClockRollbackDoesNotShortenCooldown`,
  `forgedRecoveryWithoutPolicyMetadataRejected`, `durableSuccessConsumesTokenOnce`,
  `replayingTheSameRecoveryIdDoesNotAppendTwice`, `concurrentCommitsConsumeAtMostOneToken`,
  `changedSelectionRejectedAsPermanentWithoutConsuming`,
  `inactiveProtectionRejectedEvenWhenDurationMet`, `missingProtectionRejected`,
  `insufficientDurationDoesNotConsume`.
- `exactCooldownBoundaryAfterAuthenticatedPersistence`,
  `validSignedLedgerSurvivesReopenAndPreservesTheCooldown`,
  `clearCannotRefundAnUnverifiableLedger`.
- `pathAHealthyRequiresAccessibilityGrantAndLiveBinding`, `healthyThenDisconnectLatches`,
  `processRestartWhilePathAHealthyFailsClosed`,
  `sameDayEnsureFrozenDoesNotClearEnforcementBroken`,
  `firstFreezeWinsAgainstLaterPackageSubstitution`.
- `H29_day29IsInsideThirtyDayWindowButDay30IsNot`,
  `H31_rawEventsRemainButBestIsCappedAtThirtyDays`,
  `H30_dstFallBackDayStaysInsideThirtyLocalDays`,
  `H30_timezoneChangeMovesCompletionAcrossWindowBoundary`,
  `H30_futureDatedCompletionDoesNotCreditBeyondRecordedTomorrow`,
  `H30_malformedTimestampsDoNotCredit`.
- `livePathARequiresGrantAndDetectorBinding`.

The Android reconciliation agent also ran a narrowed command (58 tests, 0 failures) before the
full suites and recreated the output-only init script; the first narrowed run failed only
because a PR-head test expected 61 days, which was corrected to the required 30-day cap and
rerun green. An attempted `:app:compileDebugAndroidTestKotlin` failed on pre-existing unresolved
androidTest dependencies (`junit`, `androidx.test`, UIAutomator), so the modified instrumented
fixture is **not compile-verified**.

#### Reconciled iOS status

`swift` and `xcodebuild` are still unavailable on this Windows host. The reconciled iOS changes
are therefore **source-level only**; no XCTest was executed. Source inspection confirms that the
ported tests use PR-head APIs (`Offer.satisfied`, strict recovery-event fields,
`liveSelectionFingerprint`, ledger authenticator, and the windowed aggregator helpers). The
initial iOS agent report claiming the PR head already contained the window was incorrect and was
corrected as described above.

#### Requirement status after reconciliation

| Requirement | Status | Evidence / boundary |
| --- | --- | --- |
| Recovery eligibility | VERIFIED (JVM) / PARTIAL (iOS source) | Android policy/codec/committer vectors above; iOS trigger tests source-only. |
| Protection enforcement | VERIFIED (JVM + physical UI) / PARTIAL (iOS source) | OnePlus Accessibility binding and live block observed; guard/path-A tests pass; iOS Screen Time not executed. |
| Durable recovery commit | VERIFIED (JVM) / PARTIAL (iOS source) | Committer/ledger/integrity vectors pass; physical durable commit blocked by broken guard freeze and unavailable ±1ms clock. |
| Cooldown persistence / exact boundary | VERIFIED (JVM) / BLOCKED (device ±1ms) | Exact instant tests pass; OnePlus/emulator cannot set milliseconds; no device offer/challenge boundary evidence. |
| 30-day history requirement | VERIFIED (JVM) / PARTIAL (iOS source) | Android window tests pass with PR-head recorded-zone behavior preserved; iOS source-level only. |

#### Final PR readiness

PR #275 is **NOT READY at the GitHub head** because these reconciliations are local detached-worktree
changes only, no CI or iOS/Xcode run exists for the exact reconciled tree, and the physical
±1ms/durable-commit checks remain blocked. The local reconciled tree is a complete candidate patch,
but it must be applied to the PR branch and validated by macOS/Xcode CI plus a fresh physical-device
acceptance run before merge. No commits, pushes, merges, branch switches, stashes, or PR-comment
resolutions were performed.

#### Independent final review and remediation

A second independent review rejected the candidate and found two concrete iOS defects plus evidence
gaps. The actionable source defects were corrected in both reconciled worktrees:

1. **iOS 30-day cap with recorded-tomorrow anchor (High).** The old port could count 31 days when
   days `-29...0` plus a recorded completion on `+1` existed. `FlintHistorySummary.swift` now
   lifts the floor one local day when the rolling window is the binding floor, while a later
   stored `historyStart` remains stricter. New regression:
   `testH31_recordedTomorrowAnchorStillCapsAtThirtyDays` expects `streak == 30` and
   `bestRecordedStreak == 30`.
2. **Malformed no-break cooldown vector (High).** `FlintRecoveryCooldownTests.swift` now has an
   explicit `omitBreakEnd` seam, and `testMalformedRecordsDoNotResetOrExtendCooldown` produces a
   record with a genuinely nil `breakEnd` instead of silently defaulting to the missed day.
3. **Commit-trigger test coverage (Medium).** `StreakRecoveryCommitTriggerTests.swift` was
   regenerated against the PR-head structured `Offer.satisfied` API and now includes
   `testSatisfiedTriggerCommitsDurableRecoveryOnce`, which calls
   `StreakRecoveryCommitter.tryCommit`, asserts `.success`, and verifies exactly one well-formed
   durable recovery event. The stale `Ui.shouldAttemptRecoveryCommit` / `Ui.commitTaskID`
   terminology was removed from the handoff.
4. **Test inventory accuracy (Medium).** The `StreakRecoveryWorkflowTest` XML claim was removed
   because no such XML exists in the inspected output directory;
   `FocusStreakSequentialPersistenceTest` is recorded as 2 tests, matching the XML.

The reviewer also noted that the detached worktrees had been removed from disk before it could
re-read them. They were recreated at the same authoritative head and the iOS reconciliation was
rebuilt from preserved scripts and the authoritative source. Android rebuilding/re-verification is
tracked separately below. iOS execution remains **BLOCKED** locally (`swift`/`xcodebuild` absent),
and the physical-device blockers remain unchanged.
