# Android emulator validation results — Phase 0

**Track:** everything that can legitimately be validated **without NFC hardware**
**Target:** Android Emulator `emulator-5554` (`sdk_gphone64_x86_64`, Android 16 / API 36)
**Host:** Windows · **Branch:** `feat/streaks-experience` @ `491afca` (untouched)
**Date:** 2026-11-14

> **Scope statement.** This emulator has **no NFC hardware and no NFC service**. Nothing here is a
> physical NFC result. Every claim about tag behaviour is labelled **SIMULATED** or **BLOCKED**.
> No tag callback, UID, `GET_VERSION` response, or NDEF hardware result appears in this document.

---

## 1. Actual emulator environment (verified, not assumed)

| Item | Value | Source |
| --- | --- | --- |
| Device | `emulator-5554` | `adb devices -l` |
| Product / model | `sdk_gphone64_x86_64` / `sdk_gphone64_x86_64` | `adb shell getprop` |
| Emulated? | **yes** — `ro.kernel.qemu = 1` | `getprop` |
| Android version | **16 (API 36)** | `getprop ro.build.version.sdk` |
| Boot state | `sys.boot_completed = 1` | boot poll |
| AVD | `flint-windows-local` (cold boot, `-no-snapshot`) | `emulator -list-avds` |
| SDK platforms | android-35, android-36 | `$ANDROID_HOME\platforms` |
| Build-tools | 34.0.0, 35.0.0, 36.0.0, 36.1.0 | directory listing |
| JDK | **17.0.17** | `java -version` |
| Gradle | 9.8.2 (cached distribution) | `~/.gradle/wrapper/dists` |
| AGP / Kotlin | 9.5.0 (built-in Kotlin) | offline build |

### 1.1 A Phase 0 assumption that turned out to be **wrong**

Earlier Phase 0 (`phase-0-blockers.md` B-8) stated JDK 17 blocks Gradle because the repo's tooling
expects JDK 21. **That is incorrect for a simple project:** an offline build with **Gradle 9.8.2 +
AGP 9.5.0 succeeded on JDK 17** (`BUILD SUCCESSFUL in 39s`, no downloads — `--offline`).
What JDK 17 actually blocks is *Flint's own* `verify-android` gate, which may have other
requirements. **Correction recorded.**

Also corrected: AGP 9.x **provides built-in Kotlin support**; applying
`org.jetbrains.kotlin.android` as well fails with
*"Cannot add extension with name 'kotlin'"*. The harness had to drop the separate Kotlin plugin.
This matters for Phase 1: Flint already uses AGP 9.5.0, so NFC module code needs no new Kotlin plugin.

---

## 2. Task 1 — Emulator capability validation

All results are **real observations from this emulator**, captured from an installed app and from
`adb`.

| ID | Check | Expected no-NFC behaviour | Status | Evidence |
| --- | --- | --- | --- | --- |
| **E-01** | `android.hardware.nfc` feature present? | absent | **PASS** | `adb shell pm list features` → no match |
| **E-02** | `NfcAdapter.getDefaultAdapter(context)` | **`null`** | **PASS** | app log: `RESULT: NO NFC ADAPTER (getDefaultAdapter == null). Device has no NFC hardware.` |
| **E-03** | NFC system service available? | absent | **PASS** | `adb shell dumpsys nfc` → `Can't find service: nfc` |
| **E-04** | Reader mode available at *runtime*? | no | **PASS** | cannot enable without an adapter (E-02) |
| **E-05** | `hasSystemFeature(FEATURE_NFC)` from inside the app | `false` | **PASS** | app log: `hasSystemFeature(FEATURE_NFC)=false` |
| **E-06** | App survives the no-NFC path | no crash | **PASS** | `pidof com.flint.nfcphase0` → `3781` (alive after launch) |
| **E-07** | What happens if the null guard is skipped | crash | **PASS (negative control)** | app log: `NEGATIVE CONTROL: unguarded enableReaderMode threw NullPointerException -> null guard is required` |

### 2.1 Distinction that matters for Phase 1

- **Compile-time availability: PRESENT.** `NfcAdapter`, `NfcAdapter$ReaderCallback`,
  `enableReaderMode`, `disableReaderMode`, `Tag.getId`, `Ndef`, `NfcA`, `NdefRecord.createMime`
  all exist in the installed `platforms/android-36/android.jar` (verified with `javap`, Phase 0).
- **Runtime availability on this target: ABSENT.** No feature, no service, adapter `null`.

So the emulator validates the **unavailable branch** of the feature, not the NFC branch. That is
still valuable: it is exactly the branch most likely to crash or lie to the user.

---

## 3. Task 2 — How Flint should behave without NFC

### 3.1 Recommended behaviour (requires no hardware to decide)

| Surface | Recommendation | Rationale (evidence) |
| --- | --- | --- |
| Capability detection | Gate on **both** `packageManager.hasSystemFeature(FEATURE_NFC)` **and** `NfcAdapter.getDefaultAdapter(context) != null` | E-01/E-02 show they agree here, but they can disagree on odd OEM builds; checking both is one line |
| Entry point | **Hide** the "NFC tags" entry point entirely when unavailable | Avoids a dead-end screen and avoids implying readiness |
| If already visible (e.g. deep link) | Show a neutral **"NFC isn't available on this device"** state with no retry CTA | Retrying cannot fix absent hardware |
| NFC present but **switched off** | Distinct state: *"Turn on NFC to use tags"* + button to system NFC settings | This is user-fixable, unlike E-01 |
| Crash safety | **Never** call `enableReaderMode`/`disableReaderMode` on a null adapter | E-07 proves the unguarded call throws `NullPointerException` |
| Status honesty | Never render "Ready to scan" unless an adapter exists **and** reader mode registered successfully | Flint's brand is truthful degraded states |
| Toggle-off mid-use | Disable reader mode in `onPause`; on resume, re-check adapter and `isEnabled()` | Standard lifecycle; also bounds battery |

### 3.2 Verified vs recommended

- **Verified on this emulator:** `getDefaultAdapter == null`, `hasSystemFeature == false`, no `nfc`
  service, app does not crash, unguarded call throws `NullPointerException`.
- **Recommended only (not yet implemented):** all UI wording, hiding behaviour, settings deep link.
  Implementing them is Phase 1 work and was **not** done here.

---

## 4. Task 3 — Platform-neutral NFC core tests

**Finding: the core does not exist.** Repo-wide search returns **zero** NFC code
(`android.nfc`, `NfcAdapter`, `permission.NFC`, NDEF handling) in `android-app`, and no tag registry,
codec, resolver or debounce logic anywhere.

Per the task rules — *"If the core is not implemented, do not create production code. Provide a
proposed test specification."* — **no production code was written.** Proposed specification:

| ID | Test | Type | Precondition | Expected | Status |
| --- | --- | --- | --- | --- | --- |
| C-01 | Tag identifier validation: token is exactly 16 bytes | JVM unit | codec exists | reject other lengths | **BLOCKED** (not implemented) |
| C-02 | NDEF payload parse: version byte accepted, unknown version rejected (fail closed) | JVM unit | codec exists | `null`/error, no exception escape | **BLOCKED** |
| C-03 | Registry CRUD + persistence round trip (DataStore) | JVM/Robolectric | registry exists | identical after reopen | **BLOCKED** |
| C-04 | Tag→rule mapping resolves to the intended rule | JVM unit | resolver exists | correct rule id | **BLOCKED** |
| C-05 | Unregistered tag → silent no-op | JVM unit | resolver exists | no side effect | **BLOCKED** |
| C-06 | Duplicate registration attempt → refused or explicit reassign | JVM unit | registry exists | defined outcome, no silent overwrite | **BLOCKED** |
| C-07 | Invalid/oversized/fuzzed payload → fail closed | JVM unit | codec exists | no crash, no action | **BLOCKED** |
| C-08 | Debounce suppresses repeats inside window | JVM unit | trigger API exists | one execution | **BLOCKED** |
| C-09 | Idempotency: active session not restarted | JVM/Robolectric | session authority exists | no duplicate session | **BLOCKED** |
| C-10 | Session execution integrates with `BlockRulesStore.startSessionIfIdle` → `BlockDecisionEngine` | Robolectric/instrumented | wiring exists | `Verdict.Block` for targeted apps | **BLOCKED** |

**None of C-01…C-10 can run today** because the production types do not exist. They are the Phase 1
acceptance tests.

---

## 5. Task 4 — Simulated NFC event testing (**SIMULATED**)

### 5.1 What was built

An **isolated JVM reference model** at `C:\Windows\Temp\opencode\nfc-sim\NfcTriggerSim.java` —
**outside the Flint repository**, plain `javac`/`java`, zero dependencies, zero Android.

It models the *proposed* trigger policy only:

```
debounce → payload validation (version / token length) → allowlist lookup
        → rule exists? → rule enabled? → session already active?
        → confirmation required? → execute
```

**What it is:** an executable specification of the resolver semantics.
**What it is not:** Flint code, an NFC reader, or evidence about hardware. All identifiers are
synthetic (`java.util.Random`, seeded) — **no UID was read from any sticker.**

### 5.2 Execution

```
javac NfcTriggerSim.java && java NfcTriggerSim
```

### 5.3 Results — 14 passed, 0 failed

| ID | Scenario | Expected | Observed | Class |
| --- | --- | --- | --- | --- |
| S-01 | Valid registered tag | `EXECUTED` | `EXECUTED` | **SIMULATED PASS** |
| S-02 | Unknown tag | `NO_OP_UNKNOWN_TAG` | `NO_OP_UNKNOWN_TAG` | **SIMULATED PASS** |
| S-03 | Malformed identifier (4-byte token) | `NO_OP_UNKNOWN_TAG` | `NO_OP_UNKNOWN_TAG` | **SIMULATED PASS** |
| S-04 | Unsupported schema v99 | `NO_OP_UNKNOWN_TAG` | `NO_OP_UNKNOWN_TAG` | **SIMULATED PASS** |
| S-05 | Duplicate tap within 2 s | `NO_OP_DEBOUNCED` | `NO_OP_DEBOUNCED` | **SIMULATED PASS** |
| S-06 | 5 taps in 600 ms | exactly 1 execution | 1 execution | **SIMULATED PASS** |
| S-07 | Disabled automation | `NO_OP_DISABLED` | `NO_OP_DISABLED` | **SIMULATED PASS** |
| S-08 | Deleted automation | `NO_OP_DELETED_RULE` | `NO_OP_DELETED_RULE` | **SIMULATED PASS** |
| S-09 | Session already active | `NO_OP_SESSION_ACTIVE` | `NO_OP_SESSION_ACTIVE` | **SIMULATED PASS** |
| S-10 | High-impact rule | `CONFIRMATION_REQUIRED` | `CONFIRMATION_REQUIRED` | **SIMULATED PASS** |
| S-11 | Execution failure | explicit failure, not silent | `EXECUTION_FAILED` | **SIMULATED PASS** |
| S-12 | Offline local execution | `EXECUTED` (no network path exists) | `EXECUTED` | **SIMULATED PASS** |
| S-13 | 100 synthetic unknown tokens | 0 executions | 0 executions | **SIMULATED PASS** |
| S-14 | Different tag inside debounce window | `EXECUTED` (not suppressed) | `EXECUTED` | **SIMULATED PASS** |

### 5.4 Honest limits of this evidence

- It proves the **specification is coherent and testable**, and that the intended ordering
  (validate → allowlist → state → confirm → execute) yields the right *shape* of decision.
- It proves **nothing** about Flint's real engine, real timing, real storage, or real NFC events.
- It is not a substitute for C-01…C-10, which must run against production types in Phase 1.
- S-11 is modelled, not observed — the model simply has an outcome enum member for failure.

---

## 6. Task 5 — Rules Engine safety (a simulated trigger must not weaken protection)

### 6.1 What is verified in Flint source today

| Invariant | Evidence | Meaning for NFC |
| --- | --- | --- |
| Non-interactive origins **cannot** complete a confirmation | `FlintRuleArbiter.swift:172` — `guard origin == .interactive else { return .confirmationRequired(ticket, raisesTier: raisesTier) }` | An NFC trigger must **not** be treated as `.interactive`; otherwise it could confirm tier-raising / weakening edits by itself |
| Background routes never auto-complete a weakening change | `FlintProtectionPolicy.swift:129` — "Background routes report `confirmation_required` and never complete automatically." | NFC must report `confirmation_required`, not "done" |
| Hardcore start and session replacement require explicit user confirmation | `FlintShortcutsRunner.swift:10` `confirmFlintStart`, called at lines 24 (Hardcore) and 29 (replace running session) | A tag tap must route through the **same** funnel, never a parallel path |
| Strongest blocking cause still blocks | `BlockDecisionEngine` verdict model + ADR-012 arbitration (`docs/architecture/protection-contract.md`) | Starting a new cause cannot loosen an existing one |
| No Android confirmation equivalent exists | grep for `confirmStart` / `requiresConfirm` in `android-app` → **no matches** (consistent with the documented absence of an Android app-lock) | **On Android, NFC must be start-only** — it must never stop, disable, or downgrade a commitment |

### 6.2 Design conclusion (recommendation, not implemented)

1. **v1 NFC is start-only.** A tag may *begin* a session; it may never stop one, disable a rule, or
   lower a tier. This is the single most important safety rule, and it is cheap to enforce.
2. A tag-triggered start must carry the same non-interactive origin as a Shortcut so
   `FlintRuleArbiter` refuses to let it confirm anything (`:172`).
3. Because Android has **no** confirmation gate, Android must additionally refuse tag-originated
   *replacement* of a running session (the iOS `confirmFlintStart` "replace" case has no Android
   counterpart to lean on).
4. The trigger must reuse the existing execution path
   (`BlockRulesStore.startSessionIfIdle` → `ActiveRulesBridge` → `BlockDecisionEngine`) — not a new
   one, and not a direct write to rule storage.

### 6.3 Status

**BLOCKED** — the runtime safety test (X-10: "tag cannot weaken a commitment") cannot execute until
the trigger exists. Only the **code-level invariants above** were verified, by reading source.

---

## 7. Classification summary

| Class | Count | IDs |
| --- | --- | --- |
| **PASS** (real emulator evidence) | **7** | E-01 … E-07 |
| **SIMULATED PASS** (JVM policy model) | **14** | S-01 … S-14 |
| **BLOCKED** (core not implemented) | **10** | C-01 … C-10 |
| **BLOCKED** (needs physical NFC) | **30** | V-01…V-12 (12), AR-01…AR-16 (16), H-08/H-09 (2) |
| **FAIL** | **0** | — |
| **BLOCKED** (runtime safety test) | **1** | X-10 |

---

## 8. What is complete without NFC hardware vs. what needs a real phone

### 8.1 Completable now — no NFC hardware (done in this pass)

- ✅ **Capability detection semantics** (E-01…E-05) — feature/service/adapter absence.
- ✅ **Crash safety of the unavailable path** (E-06) and the **negative control** (E-07).
- ✅ **Offline build viability** of Android NFC code against `compileSdk 36` (the harness with
  `enableReaderMode`, `NfcA.transceive`, `Ndef`, `Tag.getId` compiled and installed).
- ✅ **Resolver policy semantics** (S-01…S-14) — as a labelled simulation.
- ✅ **Code-level safety invariants** (§6.1) — by reading source.
- ✅ **Test specifications** C-01…C-10 for Phase 1.

### 8.2 Still requires a **real Android phone with NFC**

| Needs | Why the emulator cannot do it |
| --- | --- |
| `GET_VERSION` chip identity (V-01, V-02) | No radio, no tag injection, no NFC service |
| NDEF read/write/round trip (V-06…V-12) | same |
| UID retrieval (V-05, AR-05) | same |
| Reader-mode callbacks and timing (AR-04, AR-09) | same |
| Background / locked behaviour (AR-12, AR-13, A-06…A-08) | same, plus OEM variance |
| `NfcAdapter.ignore()` API-23 guard (AR-11) | needs an API 23–25 *physical* NFC device |
| Real rules-engine integration (C-10, X-10) | needs the Phase 1 implementation **and** a device for end-to-end proof |

**Bottom line:** the emulator closed **every software-level question** that does not depend on a
radio. It cannot close a single hardware question, and this document does not claim it did.

---

## 9. Artifacts

| Artifact | Location | In repo? |
| --- | --- | --- |
| Emulator probe app (Kotlin, AGP 9.5/Kotlin built-in) | `C:\Windows\Temp\opencode\nfc-scratch\` | **No** |
| JVM policy model (Java) | `C:\Windows\Temp\opencode\nfc-sim\NfcTriggerSim.java` | **No** |
| This results document | `docs/research/nfc-automation/phase-0-validation/android-emulator-results.md` | Yes (research only) |

Both scratch artifacts are throwaway and must not be merged.

## 10. Repository integrity

| Check | Result |
| --- | --- |
| Branch / HEAD | `feat/streaks-experience` / `491afca` — unchanged |
| Pre-existing working-tree entries | **44**, identical to session start (streaks work untouched) |
| Changes to `android-app` | **none** |
| Manifests / Gradle in Flint | **not modified** |
| Dependencies added to Flint | **none** (scratch app has zero dependencies) |
| Commits / pushes | **none** |
| Production NFC implementation | **not started** |
