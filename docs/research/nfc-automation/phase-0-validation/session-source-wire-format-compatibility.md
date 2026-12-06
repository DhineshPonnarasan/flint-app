# FlintSessionSource wire-format compatibility — investigation and proposed solution

**Question:** the NFC plan wants to add `nfc` to `FlintSessionSource`. Is that a breaking
wire-format change, and what is the backward-compatible way to do it?
**Answer: it is additive and safe for focus history on both platforms; the only strict-decode site
is the iOS durable session-authority state, and it is fixable in one place.**
**Method:** direct source reading (`file:line` evidence). No file modified.
**Note:** the independent free-model reviewer assigned to this question hit its usage limit, so this
investigation was performed by the coordinator directly against source.

---

## 1. The concern (restated accurately)

`FlintSessionLifecycle.swift:3-4` says:

> `/// How a focus session was started. Raw values are the focus-history wire names`
> `/// (docs/architecture/focus-history.md); keep them stable.`

and `focus-history.md:39` lists `source` as a **closed-looking** set:
`manual, preset, shortcut, pomodoro, focus_filter, legacy, unknown`.

Two different readings are possible:

- **(R1) Closed set** — adding a value breaks compatibility.
- **(R2) Stable identifiers** — existing values must never be renamed or removed; new ones may be
  added because the wire type is a string.

The code decides which reading is correct. **It is R2.**

---

## 2. Evidence

### 2.1 The focus-history wire format stores `source` as a **String**, not the enum

| Platform | Declaration | Evidence |
| --- | --- | --- |
| iOS | `public var source: String?` inside `struct FlintHistoryEvent: Codable` | `ios-app/Packages/FlintCore/Sources/FlintCore/FlintHistoryEvent.swift:59` |
| Android | `val source: String? = null` inside `HistoryEvent` | `android-app/core/core-history/.../HistoryEvent.kt:34` |

**Consequence:** an unknown source string does **not** fail decoding on either platform. A v1 build
reading a record written by a v1.1 build sees `"nfc"` as an opaque string, exactly as it already
tolerates any value. There is no enum in the history path.

### 2.2 The format is explicitly forward-tolerant by design

`focus-history.md:69-70`:

> "Unknown `type` values (from a newer build) are preserved on compaction and ignored by
> aggregation. Records with `v` greater than the reader supports are preserved and ignored."

and `focus-history.md:6`:

> "Each platform keeps the wire names in **one** enum, and readers accept old and new names."

This is the intended contract: **additive evolution, closed set of identifiers, open set of values.**

### 2.3 There is no exhaustive `switch` over `FlintSessionSource` anywhere

| Search | Result |
| --- | --- |
| `case .shortcut` / `case .focusFilter` (any switch arms) | **0 matches** in `ios-app` |
| `FlintSessionSource.allCases` / `.source ==` | **0 matches** in `ios-app` |

The enum is only ever *carried* (constructor params, struct fields), never switched on. So adding a
case **cannot** break compilation through exhaustiveness.

### 2.4 The one genuinely strict site: iOS durable session authority

`ios-app/Packages/FlintCore/Sources/FlintCore/FlintSessionAuthority.swift`:

- `Generation.source: FlintSessionSource` (line 35) — `Generation: Codable` (line 27)
- `PreviousApplication.source: FlintSessionSource` (line 53)

These are **Codable structs decoded with the synthesized (strict) conformance**. Swift's
auto-synthesized `RawRepresentable` decoding **throws `DecodingError.dataCorrupted`** for an
unrecognized raw value — there is no custom `init(from:)` on `FlintSessionSource`.

**The real risk is therefore not history, it is downgrade:** if a v1.1 build persists authority
state containing `"nfc"` and an **older** build (or a fork tracking `main` from before the change)
then decodes it, the decode **throws**, and the durable session/restoration state is lost — which in
this codebase is a protection-correctness concern, not a cosmetic one.

`FlintSessionOrigin` (the `originRoute` concept) is **not** affected: it is already persisted as
`String?` (`FlintHistoryEvent.swift:65`, `HistoryEvent.kt:40`) and already accepts free-form values
beyond the documented list (e.g. `editor_terminal` appears in tests).

---

## 3. Options

### Option A — add `case nfc = "nfc"` and document it (RECOMMENDED)

- Add the case; no existing raw value changes.
- Update `focus-history.md:39` to include `nfc` (documentation only — the reader is a `String`).
- Add a **tolerant decoder** to `FlintSessionSource`:

```swift
public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = FlintSessionSource(rawValue: raw) ?? .unknown
}
```

- Emit `originRoute: "automation"` alongside it (already a documented legal value,
  `focus-history.md:45`) so the *automation* dimension is explicit and separately queryable.

**Breaks:** nothing at runtime. **Cost:** one enum case, one decoder, one doc line, one Android
string constant, plus tests. **Benefit:** history tells the truth ("started by NFC"), future
filtering works, and the `.unknown` fallback already exists in the contract so the degradation is
semantically defined rather than a crash.

> Note: `unknown` is already a first-class documented value, so the fallback is *consistent with the
> existing contract* — this is not inventing a new tolerance model.

### Option B — reuse an existing source value (e.g. `.shortcut`) + `originRoute: "automation"`

- Zero wire change; zero enum change; zero doc change (`automation` is already legal).
- **Breaks:** nothing.
- **Cost:** history can never distinguish an NFC tap from a Shortcuts/Siri start; the app would
  display a source that is factually wrong for NFC-triggered sessions. Any future "show my NFC
  sessions" or per-trigger analytics would require a migration anyway.

**Verdict:** acceptable as a *fallback* if we ever must avoid touching the enum, but it is a
semantic debt, not a design.

### Option C — versioned/additive wire change (e.g. new optional field)

- Introduce e.g. `trigger: "nfc"` as a new optional additive field, leaving `source` untouched.
- **Breaks:** nothing; readers ignore unknown optional fields.
- **Cost:** duplicates a concept that already exists (`originRoute`), and creates a second
  provenance dimension to maintain forever. `v` stays `1` because the change is additive.

**Verdict:** over-engineering — `originRoute` already fills this role.

---

## 4. Recommendation

**Adopt Option A**, with Option B's `originRoute: "automation"` as a complementary signal:

1. `case nfc = "nfc"` in `FlintSessionSource`.
2. Tolerant `init(from:)` mapping unknown raw values to `.unknown` (protects authority-state
   downgrade; the fallback value already exists in the contract).
3. Leave `FlintSessionOrigin.automation` as the origin, and persist it as `originRoute: "automation"`.
4. Update `docs/architecture/focus-history.md:39` (add `nfc`) — documentation only.
5. Android: no codec change needed (`source: String?`); add a `"nfc"` constant beside the other
   source literals so both platforms agree on the spelling.
6. **Never** rename or remove an existing raw value — that *is* the breaking change the doc warning
   protects against.

### Why the doc warning still matters

"Keep them stable" is correctly understood as **"do not rename, do not remove, do not renumber"**.
Those would break old readers. Adding is explicitly supported by the format's stated forward
compatibility (§2.2).

---

## 5. Required tests

| # | Test | Asserts |
| --- | --- | --- |
| T-1 | iOS: encode `.nfc`, decode → `.nfc` | round trip |
| T-2 | iOS: decode `FlintSessionSource` from `"nfc"` **in an old-shaped payload** | tolerant decoder path |
| T-3 | iOS: decode `FlintSessionSource` from a **bogus** raw `"martian"` | falls back to `.unknown`, **does not throw** |
| T-4 | iOS: `FlintSessionAuthority.Generation` containing `"nfc"` decodes | authority state survives a newer writer |
| T-5 | iOS: `FlintHistoryEvent(source: "nfc")` encodes/decodes | history is string-typed; no enum involvement |
| T-6 | Android: `HistoryEvent(source = "nfc")` round trips through `HistoryCodec` | codec tolerance |
| T-7 | Android: an unknown source string (e.g. `"from_the_future"`) is preserved on compaction | forward compatibility |
| T-8 | Cross-platform parity: both platforms emit exactly `nfc` (not `NFC`, not `nfc_tag`) | one spelling |
| T-9 | Aggregation: a session with `source:"nfc"` counts as a normal focus session | no bucketing regression |
| T-10 | Regression: existing history files (all seven legacy values) still aggregate identically | no behaviour change |

Test placement: `ios-app/Tests/` (T-1…T-5, T-9, T-10) and
`android-app/core/core-history/src/test/` (T-6…T-8). No hardware required — these are pure unit
tests and can run before any NFC code exists.

---

## 6. What this means for Phase 0 → Phase 1

- **INC-1 / B-9 is downgraded from "wire-format risk" to "small additive change + one tolerant
  decoder".** It is no longer a blocker, but it **must** be in the first Phase 1 commit because
  every NFC session start depends on it.
- It should **not** be done speculatively in Phase 0 (Phase 0 forbids source changes).

## 7. Could not verify

- Whether any *external* consumer (widgets, extensions, report extensions) decodes
  `FlintSessionAuthority` independently of the host — the tolerant decoder makes this moot either
  way, but the exact set of readers was not enumerated.
- The independent reviewer's opinion (quota exhausted); this is a single-reviewer finding.
