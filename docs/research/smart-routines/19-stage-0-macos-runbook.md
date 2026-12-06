# 19 — Stage 0 macOS execution runbook

**Status:** handover runbook. Nothing executed on macOS from this session.
**Why this file exists:** Path A requires the macOS/T3 host (Xcode, `swiftc`, `make`, physical iPhone). The session that prepared this package runs on Windows and has no route to that host — no T3/Orca tooling, no macOS SSH target. This runbook is the exact sequence to execute there without re-deriving decisions.

---

## 1. Preconditions (verify before creating anything)

```sh
make doctor                 # toolchain paths; expect Xcode, xcodegen, JDK 21, Android SDK
xcodebuild -version         # Xcode 15.3+
xcodegen --version
java -version               # JDK 21 for verify-android
adb devices                 # Android device/emulator
```

If `make doctor` reports missing Xcode or JDK 21, stop: the verification conditions cannot be met.

---

## 2. Confirm the baseline commit

```sh
cd <path-to>/flint-app
git fetch --all --prune          # read-only network; no writes to branches
git rev-parse HEAD               # expect 491afca3...
git rev-parse --abbrev-ref HEAD  # expect feat/streaks-experience
git status --short               # record the dirty inventory; do not change it
git worktree list                # record all worktrees
```

**Expected baseline:** `491afca3`, branch `feat/streaks-experience`, ~49 pre-existing dirty entries plus `docs/research/smart-routines/`.

If HEAD differs, stop and reconcile with the founder before proceeding.

---

## 3. Create the isolated worktree

```sh
cd <path-to>/flint-app
git worktree add ../flint-stage0 -b stage0/prefill-experiment 491afca3
cd ../flint-stage0
git status --porcelain           # MUST be empty
git rev-parse HEAD               # MUST be 491afca3...
```

Rules:
- Do **not** reuse `flint-nfc-phase1`, `prA-worktree`, `prB-worktree`, `pr-269-docfix`, `pr-268-work`, or `pr-278-work`.
- Do not cherry-pick from the streaks branch: the baseline is `491afca3` itself.
- Do not copy the parent worktree's dirty files into the new worktree.
- No commits or pushes without separate approval.

If `stage0/prefill-experiment` already exists, stop; do not force-reuse it.

---

## 4. Baseline verification (before any Stage 0 change)

Run and record, on the Mac:

```sh
make verify-ios
make verify-android
./gradlew :feature:feature-blocklist:testDebugUnitTest --tests '*AppDetailCopyTest*'
```

Record for each: command, exit code, pass/fail counts, and host locale/JDK.

**Known baseline failure (from Windows/JDK 17):** `AppDetailCopyTest > times show the weekday only when not today`, U+202F vs space. Determine whether macOS reproduces it. Do not modify the test or formatting.

**Gate B0:** if `verify-ios` or `verify-android` fails for any reason other than the known baseline failure, stop and report before writing Stage 0 code.

---

## 5. Implementation order

Follow `14` §4 exactly. Sequence:

1. iOS `Stage0Study` core (assignment, salt, consent, configs, logger, retention) + unit tests.
2. Android `Stage0Study` + `Stage0Core` (pure) + unit tests.
3. iOS consent surface + treatment chips; wire `TodayView` / `StartFocusSheet`.
4. Android consent surface + treatment chips; wire `TimerScreen` / `MainActivity`.
5. Build flags (`project.yml`, `app/build.gradle.kts`).
6. Export incl. `guardrail_summary` per `18` §4.
7. Non-interference static check.

**Allowed files:** exactly those in `14` §4. If any additional file is required, stop and report.

**iOS U2 snapshot rule:** the last-configuration snapshot is **study-owned** (its own file). It must not read/write `FlintGroupStore.saveSelection` or overwrite the user's current selection. If a safe snapshot is not possible, stop and report the limitation (founder stop condition).

---

## 6. Test commands

```sh
# iOS
make verify-ios
xcodebuild test -scheme Flint -destination 'platform=iOS Simulator,name=iPhone 17'

# Android
make verify-android
./gradlew :feature:feature-blocklist:testDebugUnitTest
./gradlew :feature:feature-blocklist:testDebugUnitTest --tests '*Stage0*'
```

New tests per `16` §11. Existing suites must stay at baseline (plus the known failure).

---

## 7. Device verification

| # | Device | Check |
|---|---|---|
| D1 | iPhone (physical) | Window-less start from a config chip; real Screen Time outcome |
| D2 | iPhone | Hardcore disclosure + confirmation identical to baseline |
| D3 | iPhone | Export via share sheet; summary block present; delete control works |
| D4 | Android stock | Inline chips; `prefill_partial` fallback when a package is missing |
| D5 | Android OEM | Force-stop/reboot; no duplicate or lost lines beyond the last write |
| D6 | Both | 90-day purge with the clock moved forward |
| D7 | Both | Protection behaviour identical in A and B (start, stop, break, pass) |

No device result may be inferred from simulator or CI.

---

## 8. Privacy and network verification

```sh
./gradlew :app:assembleRelease
python scripts/verify_local_first_apk.py <path-to-apk>
# iOS: inspect the built Info.plist and entitlements for new keys
```

Assert: no new permission, no network entitlement/key, no third-party SDK, export contains only `15` §2–§4 keys plus the `18` summary counts.

---

## 9. Rollback and kill switch

Per `17` §4–§5:
- local "Stop study and delete my data" control present in every study build;
- revert the Stage 0 commits;
- ship a cleanup build that deletes `stage0/`;
- re-run `make verify-ios` / `make verify-android`;
- notify participants.

---

## 10. Evidence to return

1. `git worktree add` output and `git status --porcelain` (empty).
2. Baseline `make verify-*` results, including the `AppDetailCopyTest` outcome on macOS.
3. Exact changed files (diff stat).
4. New test list and results.
5. Device results per D1–D7.
6. Privacy/network verification output.
7. Confirmation that the parent worktree, PRs #268/#275/#278/#280, and both review clones are untouched.

---

## 11. Stop conditions (from the authorization)

- Clean baseline cannot be established.
- The iOS snapshot requires overwriting user selections.
- Any enforcement or commitment change becomes necessary.
- The allowlist is insufficient.
- A privacy or metric definition remains unresolved.

Stop and report; do not work around a stop condition.
