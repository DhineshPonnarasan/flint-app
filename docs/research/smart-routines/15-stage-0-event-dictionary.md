# 15 — Stage 0 event dictionary

**Status:** specification. Nothing implemented.
**Applies to:** the research build described in `14`; the protocol in `12`.
**Principle:** if a field is not listed here, it must not be written. The encoder rejects unknown keys.

---

## 1. File format

- One JSON object per line (JSONL), UTF-8, newline-terminated.
- Append-only; one file per install; rotate at 5,000 lines or 1 MB; keep at most 3 files.
- Location: app-private Application Support / `filesDir` under `stage0/`.
- Never uploaded automatically. Export is participant-initiated via the system share sheet.

---

## 2. Common fields (every event)

| Field | Type | Required | Notes |
|---|---|---|---|
| `v` | int | yes | Schema version. Stage 0 = `1` |
| `ts` | int64 | yes | Epoch milliseconds, UTC |
| `seq` | int | yes | Monotonic per install; detects dropped/reordered lines |
| `ev` | string | yes | Event name (see §4) |
| `arm` | string | yes | `"A"` (control) or `"B"` (treatment) |
| `platform` | string | yes | `"ios"` or `"android"` |
| `osMajor` | string | yes | Coarse only, e.g. `"16"`, `"27"`, `"15"`. Never the exact build |
| `build` | string | yes | Study build tag, e.g. `"stage0-2026-11-a"` |
| `flow` | string | conditional | 8 hex chars, random per start flow; required for flow events |

**Not present anywhere:** install ID, salt, device identifiers, locale, timezone, app names, package names, bundle IDs, tokens, categories, domains, URLs, notification content, contacts, location, free text.

---

## 3. Configuration fingerprint

```
inputs   = (groupID ?? "none") | durationMinutes | tier | targetCount
fp       = lowerHex( SHA256( salt + "|" + inputs ) )[0..15]      // 16 hex chars
salt     = 32 random bytes, per install, never exported
```

Rules:
- `tier` is one of `easy|harder|hardcore`.
- `groupID` is a local UUID and is **only** an input; it never appears in the log.
- The salt is never exported, so fingerprints are **not comparable across participants**. They are used only for within-participant repeat detection and distinct-config counting.
- Manual selections with no saved group use `"none"`; repeat detection for those is weaker and must be reported as such.
- A fingerprint is stable across relaunches because the salt and inputs persist.

---

## 4. Event catalogue

### 4.1 `study_consent`

| Field | Type | Values |
|---|---|---|
| `decision` | string | `accepted`, `declined` |
| `consentVersion` | string | e.g. `"stage0-v1"` |

Emitted once per install per consent decision (re-emitted only if the participant changes their mind).

### 4.2 `sheet_opened`

| Field | Type | Values |
|---|---|---|
| `surface` | string | `today_chip`, `start_button`, `timer_inline` |
| `prefill` | bool | whether a configuration chip prefilled the flow |
| `prefilledFrom` | string | `none`, `config_chip`, `group_chip` |

Creates a new `flow`. On Android, `timer_inline` replaces `sheet_opened` because there is no sheet.

### 4.3 `config_changed`

| Field | Type | Values |
|---|---|---|
| `field` | string | `targets`, `duration`, `tier` |
| `edits` | int | total edits to that field in this flow (≥1) |

At most one event per field per flow, emitted when the flow is submitted or abandoned. No values are logged.

### 4.4 `start_submitted`

| Field | Type | Values |
|---|---|---|
| `fingerprint` | string | 16 hex chars (§3) |
| `tier` | string | `easy`, `harder`, `hardcore` |
| `durationMin` | int | 5…1440 |
| `targetCount` | int | number of selected apps + categories + domains |
| `source` | string | `prefill`, `manual` |

`source = prefill` iff a configuration chip initiated the flow.

### 4.5 `start_result`

| Field | Type | Values |
|---|---|---|
| `ok` | bool | start accepted |
| `reasonClass` | string? | only when `ok = false`: `capacity`, `permission`, `storage`, `tier_gate`, `invalid`, `other` |

`reasonClass` is a fixed enum. Never free text.

### 4.6 `session_end`

| Field | Type | Values |
|---|---|---|
| `route` | string | `completed`, `ended_early`, `pass`, `superseded`, `unknown` |
| `elapsedMinBucket` | string | `0-5`, `5-15`, `15-30`, `30-60`, `60-120`, `120+` |

Bucketed, not exact, to reduce behavioural detail.

### 4.7 `break_used`

| Field | Type | Values |
|---|---|---|
| `tier` | string | `easy`, `harder`, `hardcore` |
| `grantSec` | int | `300` (ordinary) |

### 4.8 `schedule_created`

| Field | Type | Values |
|---|---|---|
| `source` | string | `editor`, `template` |

Context only: users may substitute schedules for sessions, which is a confounder.

### 4.9 `export`

| Field | Type | Values |
|---|---|---|
| `lineCount` | int | lines written to the export file |
| `droppedLines` | int | lines skipped by the 90-day purge |

No destination, no filename, no participant identifier.

---

## 5. Forbidden fields (hard list)

| Category | Examples | Why |
|---|---|---|
| App identity | bundle ID, package name, app display name | personal content / re-identification |
| Targeting | tokens, categories, domains, URLs | privacy boundary of the focus-history contract |
| Device identity | IDFA, IDFV, Android ID, serial, advertising ID | prohibited |
| Network identity | IP, carrier, SSID | not needed |
| Person | name, email, contacts, account | no accounts exist; never add |
| Free text | notes, reasons, reflections | unbounded personal content |
| Exact timing of use | per-event timezone, exact session seconds | reduced to buckets |
| Precise OS | build number, patch level | coarse `osMajor` only |

**Encoder rule:** a compile-time/test-time allowlist maps each `ev` to its permitted keys; unknown keys throw in debug and are dropped in release.

---

## 6. Metric formulas

Let `S` = set of `start_result` with `ok = true`; `F` = set of `sheet_opened`; `T` = `start_submitted`.

| Metric | Formula |
|---|---|
| `repeat14` | `1` if ∃ fingerprint with ≥3 events in `S` inside `[firstOk.ts, firstOk.ts + 14d]`; participant-level proportion |
| `repeat7` | same with `+7d` |
| `adopt_prefill` | `|{T : source = prefill}| / |T|` (arm B; report for A as 0 by definition) |
| `time_to_first_start` | median(`firstOk.ts − consent.ts`) in seconds |
| `sheet_to_start_ms` | for each `flow` with both `F` and `T`: `T.ts − F.ts`; median |
| `edit_rate` | `|{flow : prefill = true ∧ has config_changed}| / |{flow : prefill = true ∧ has T}|` |
| `abandon_rate` | `|{flow ∈ F : no T within 600000 ms}| / |F|` |
| `distinct_configs` | `|{fingerprint : count ≥ 1 in S within 14d}|` per participant |
| `completion_rate` | `|{session_end : route = completed}| / |S|` |
| `break_rate` | `|break_used| / |S|` |
| `hardcore_share` | `|{T : tier = hardcore}| / |T|` |
| guardrail: undisclosed Hardcore | must be `0`; every Hardcore submit must be preceded by the existing disclosure in the same flow (verified in UI tests, not inferred from events) |

**Anchoring:** all participant windows start at the first successful start, not at consent, so a slow first week does not distort the 14-day window.

---

## 7. Worked examples

```json
{"v":1,"ts":1763500000000,"seq":1,"ev":"study_consent","arm":"B","platform":"ios","osMajor":"27","build":"stage0-2026-11-a","decision":"accepted","consentVersion":"stage0-v1"}
{"v":1,"ts":1763500300000,"seq":2,"ev":"sheet_opened","arm":"B","platform":"ios","osMajor":"27","build":"stage0-2026-11-a","surface":"today_chip","prefill":true,"prefilledFrom":"config_chip","flow":"9f2a1c3d"}
{"v":1,"ts":1763500304000,"seq":3,"ev":"config_changed","arm":"B","platform":"ios","osMajor":"27","build":"stage0-2026-11-a","flow":"9f2a1c3d","field":"duration","edits":1}
{"v":1,"ts":1763500310000,"seq":4,"ev":"start_submitted","arm":"B","platform":"ios","osMajor":"27","build":"stage0-2026-11-a","flow":"9f2a1c3d","fingerprint":"3b7e0c1a9d4f2e65","tier":"harder","durationMin":90,"targetCount":4,"source":"prefill"}
{"v":1,"ts":1763500312000,"seq":5,"ev":"start_result","arm":"B","platform":"ios","osMajor":"27","build":"stage0-2026-11-a","flow":"9f2a1c3d","ok":true}
{"v":1,"ts":1763500312000,"seq":6,"ev":"session_end","arm":"B","platform":"ios","osMajor":"27","build":"stage0-2026-11-a","route":"completed","elapsedMinBucket":"60-120"}
```

---

## 8. Retention and deletion

| Rule | Detail |
|---|---|
| Retention | 90 days from `ts`, evaluated on launch and before export |
| Purge | Whole lines removed; `droppedLines` counted for the next `export` event |
| Withdrawal | Deletes the `stage0/` directory, clears the consent flag; no further writes |
| Export | Applies purge first; writes only the current file(s); share sheet only |
| Backup | iOS file marked excluded from iCloud backup; Android `filesDir` is not backed up by default |
| Crash safety | A truncated final line is ignored on read; the reader never throws |

---

## 9. Privacy verification (how we prove §5)

1. **Encoder allowlist test** — attempting to write an unlisted key fails in tests.
2. **Source scan** — `rg` over `Stage0*` for `bundleIdentifier`, `packageName`, `ApplicationToken`, `WebDomain`, `domain`, `url`, `IDFA`, `identifierForVendor`, `ANDROID_ID` must return no hits.
3. **Export inspection** — a fixture export is parsed and asserted to contain only the keys in §2–§4.
4. **Build check** — `scripts/verify_local_first_apk.py` still passes (no network permission added).
5. **Consent copy review** — a non-engineer confirms the screen matches §6 of `14`.
