# 06 — Security threat model: NFC tag → rule automation

Agent 6 (Security Architect) · research-only · 2026-11-14
Scope: physical NFC sticker feature design under evaluation — register tag locally, write
opaque random registration ID in NDEF, map to rule, tap = trigger. Platform baseline:
NTAG215 (~504 B user memory, 7-byte factory UID) [DOCUMENTED — NXP NTAG213/215/216
datasheet, https://www.nxp.com/docs/en/data-sheet/NTAG213_215_216.pdf].

**Verification basis (read first).** Repo claims below were verified against source and
docs in this session. Web claims are graded against canonical vendor documentation;
the session could not re-fetch URLs (network fetch denied, no browser connected), so
URLs are references known at writing time — treat [DOCUMENTED]-web as "documented
vendor behavior, not re-fetched this session" and spot-check the URL before merging
an implementation claim from it. Items needing device or doc verification are
[UNCERTAIN].

## 1. Verified baseline (what exists today in Flint)

- No NFC code, `android.permission.NFC`, `<intent-filter>` NFC actions, or iOS NFC
  entitlement exists anywhere in the tree; the feature is greenfield. [DOCUMENTED —
  manifest/source grep, this session]
- Android release manifest: no `INTERNET` permission (privacy policy: "The Android
  release does not request network access", docs/privacy-policy.md), `allowBackup="false"`,
  `usesCleartextTraffic="false"`; the only exported activity is `MainActivity` with a
  LAUNCHER filter; `BlockActivity` is `exported="false"`; no deep links (`onOpenURL`
  absent on iOS; no BROWSABLE-VIEW intent filters — only `<queries>` for browser
  detection). [DOCUMENTED — manifests, this session]
- Android has **no** app-open PIN or Settings/uninstall interception (ledger F03
  "ABSENT", 2.5 "No Settings/uninstall/disable interception"). iOS has an app-open PIN
  (ledger F03 SIM-VERIFIED; `FlintAppLock` stores hash+salt in the app-group store, and
  its own doc comment says "UI access to Flint only; this does not change OS Screen
  Time enforcement"). [DOCUMENTED — docs/acceptance/v1-capability-ledger.md, source]
- Emergency Pass is a two-step review/confirm flow on Android (hosted E2E) and
  "PIN-free minimal recovery" on iOS; Shortcuts intents already confirm Hardcore
  starts (`confirmFlintStart`, FlintShortcutsRunner.swift). [DOCUMENTED — ledger, source]
- Android storage is plain `DataStore<Preferences>`; no EncryptedSharedPreferences or
  Android Keychain usage found. iOS uses app-group defaults (PIN hash, activity
  registration). [DOCUMENTED — grep, this session]
- Existing intent-driven-automation precedent is iOS-only (Shortcuts App Intents);
  Android automation APIs are ABSENT in release. [DOCUMENTED — ledger 3.2]

Consequence: today Flint exposes exactly one externally triggerable surface (the
launcher). NFC adds the second; it must be designed as an untrusted IPC input, not a
feature.

## 2. Assets, actors, trust boundaries (STRIDE)

Assets
- A1 rule/session state integrity (a protection state must change only when the user
  intends it)
- A2 registration mapping table (token → rule) confidentiality + integrity
- A3 registration token confidentiality (bearer secret)
- A4 confirmation/PIN gates (the UI authorization funnel)
- A5 availability of protection (Hardcore must not be silently disabled)
- A6 privacy: focus history, rule names, tag alias (local-only per privacy policy)
- A7 physical sticker availability (user can't lose the key)

Actors
- P1 device thief with locked phone
- P2 household member / brief unlocked-phone access
- P3 malicious stranger with an NFC reader, a cloned sticker, or a crafted sticker in
  proximity (<4 cm, sub-second contact)
- P4 malicious app installed on the same device (sandboxed)
- P5 remote attacker via a crafted NDEF URL record (tag found/left where the user taps)
- P6 the tag itself as untrusted input (malformed payloads)
- P7 rooted/jailbroken owner or possessor

Trust boundaries
- TB1 physical RF field ↔ phone NFC radio (possession and proximity boundary)
- TB2 OS tag dispatch ↔ Flint's exported components (IPC; OWASP MASVS-PLATFORM-2:
  "The app validates and sanitizes all input coming from IPC mechanisms" —
  https://mas.owasp.org/MASTG/ basics; [DOCUMENTED-weak: exact page not re-fetched])
- TB3 Flint ↔ local storage (root/jailbreak; backup)
- TB4 automated trigger paths ↔ the UI authorization funnel (the funnel is the real
  trust boundary of this feature)
- TB5 sticker ↔ physical world (who holds the key)

## 3. Threat enumeration (ID → STRIDE → analysis)

| ID | Threat | STRIDE | Grade | Net assessment |
| --- | --- | --- | --- | --- |
| T1 | Forged NFC intents from a malicious local app to the exported dispatch component | Spoofing/Tampering | [DOCUMENTED behavior; ANALYSIS impact] | Needs the registration ID to do anything; DataStore is app-private. Without it: harmless no-op. With it: same power as holding the tag. Mitigation is impact-tiering, not crypto. |
| T2 | Malicious app declares the same custom MIME type and wins/competes for tag dispatch, reading the token | Info disclosure, Elevation | [DOCUMENTED dispatch mechanics; ANALYSIS impact] | MIME strings are public in the APK; a competing app can receive the tag when Flint is not foreground-dispatching. Token alone is inert; combined with T1 it enables replay. Foreground-dispatch-only neutralizes for v1. |
| T3 | Tag cloning (UID or payload) / tag theft → duplicate key | Spoofing | [DOCUMENTED community; ANALYSIS impact] | Magic NTAG215 (UID-writable) cards and Flipper Zero emulation exist; cloning copies the whole payload (any MAC included). UID is not a secret and not clonage-resistant. Consequence: treat token as bearer; tier rule impact. |
| T4 | Malicious NDEF record types (URI, absolute URL, smart poster, vCard, external type, AAR, oversized/malformed) | Tampering, DoS, phishing | [DOCUMENTED platform behavior; UNCERTAIN parser details] | URI records make the OS dispatch ACTION_VIEW (browser or any matching handler) — platform-level, outside Flint. Flint's defense: write only one custom-MIME record; never parse or launch anything else; bounds-check and fail closed. |
| T5 | Replay | Spoofing | [ANALYSIS] | A relay attack is inapplicable (the reader is the phone itself). Replaying the token ≈ tapping the tag: it is possession, not a new attack. Debounce/dedup covers accidental re-fire. |
| T6 | Unauthorized automation triggering (no registration → action) | Spoofing | [ANALYSIS] | Allowlist-before-action (unknown ID = silent no-op) is the single highest-value control; it makes crafted tags inert. |
| T7 | NFC path bypasses PIN/UI confirmation (iOS) | Elevation of privilege | [ANALYSIS; repo facts DOCUMENTED] | Sharp edge of the whole model: iOS has a PIN gate and confirmation policies (Shortcuts confirm); if NFC-triggered mutations skip the funnel, a household member or stranger with the sticker does what the PIN exists to prevent. Route all NFC mutations through the same funnel. On Android no gate exists to bypass — the asymmetry is real and must be designed around, not papered over. |
| T8 | Multi-user/device confusion; tag reassignment | Tampering | [ANALYSIS] | Re-registering a tag on device B orphans device A's mapping. Use the factory UID (stored locally, non-secret) as a re-registration hint: UID matches but token differs → ask, never auto-fire. |
| T9 | DoS via rapid taps / intent floods / repeated dialogs | DoS | [ANALYSIS] | Debounce (2–3 s), dedup while a tap is in flight or a confirmation is open, and rate-limit forged-intent delivery. |
| T10 | Local storage tampering (rooted/jailbroken) | Tampering/Elevation | [ANALYSIS] | Attacker with root owns the device; the mapping grants only user-scoped rule triggering — no privilege escalation. `allowBackup=false` keeps tokens out of Android cloud backups; iOS computer backups may contain app-group data unless excluded — minor leak, note it. |
| T11 | Logging of tag identifiers | Info disclosure | [ANALYSIS; repo policy DOCUMENTED] | Never log token or UID; history records alias + trigger type. Mirrors the privacy policy's existing minimization (no raw URLs/package IDs in history). |
| T12 | App rollback/downgrade | Tampering | [ANALYSIS] | Payload carries a schema/version byte; unknown version → fail closed. Old app reading new tag = unknown ID = no-op. Low severity. |
| T13 | Task-injection nuisance: a manifest MIME filter lets any matching sticker open Flint over the user's current app | DoS/phishing nuisance | [ANALYSIS] | Mitigate by foreground-dispatch-only v1; revisit with UX review before any background dispatch. |
| T14 | Emergency Pass/Hardcore disabled by a prank or hostile tap | Tampering (protection loss) | [ANALYSIS] | Highest user-harm outcome of a stolen/cloned sticker (fires T3/T7). Confirm-before-act for high-impact rules. |

## 4. Deep dives

### 4.1 Is the Android NFC dispatch surface attackable by a malicious app or tag?

Yes, in bounded ways. (1) Tag dispatch resolves NFC intents like any implicit intent: any
app may declare matching intent filters (MIME types, URI schemes); dispatch picks the best
match, and ties go to a chooser — an app declaring Flint's MIME type can receive the tag
when Flint is not foreground-dispatching [DOCUMENTED mechanics — Android "NFC basics":
https://developer.android.com/guide/topics/connectivity/nfc/nfc and "Advanced NFC":
https://developer.android.com/guide/topics/connectivity/nfc/advanced-nfc; not re-fetched
this session]. (2) A tag whose payload contains a URI record causes the OS to dispatch
ACTION_VIEW for that URI — the browser or another handler opens with no Flint involvement;
the OS may also process AAR (launching an arbitrary named package) [DOCUMENTED-weak].
(3) Flint's NFC component must be exported to receive dispatch, so any local app can send
it a crafted NDEF intent — this is the classic untrusted-IPC case OWASP MASTG covers
under MASVS-PLATFORM-2; the countermeasure is validate-everything and fail-closed, not
trusting the intent source [DOCUMENTED requirement; page not re-fetched]. (4) Whether tag
dispatch reaches an app while the screen is locked varies; AOSP historically requires the
screen on and unlocked, with OEM variation [UNCERTAIN — verify on target devices/OEMs].

### 4.2 iOS surface

CoreNFC reading is a foreground, user-visible scan (system "Ready to Scan" sheet) for
arbitrary payloads; background tag reading (iPhone XS/XR and later) is limited to
supported NDEF payloads and surfaces as a system notification — launching the app from a
background tag requires a Universal Link or App Clip registration tied to a web domain in
App Store Connect [DOCUMENTED-weak — Apple Core NFC docs:
https://developer.apple.com/documentation/corenfc; not re-fetched]. Flint is local-first
with no domain/App Clips registration, so iOS v1 cannot fire silently from anywhere: the
user must open Flint and scan. This is an architectural constraint, and it bounds T13/T6
hard on iOS. It also means the iOS PIN gate is naturally in the path for in-app actions —
reuse it (T7).

### 4.3 Tag spoofing/cloning; why UID mapping is rejected

NTAG215 UIDs are factory-written and readable by any scanner; "magic" UID-writable NTAG215
cards and tool ecosystems (Amiibo cloning, Flipper Zero NFC emulation) are widely
documented [DOCUMENTED-community, e.g. https://docs.flipper.net/nfc; amiitool
https://github.com/socram8888/amiitool]. UID-based mapping is therefore both less private
(a scanner learns a stable ID without reading the payload) and not clonage-resistant.
Mapping on a random payload ID is strictly better; residual risk (a copied sticker) is a
possession problem (T3/T7), not an identifier problem.

### 4.4 Bearer-token analysis (the honest collapse)

The registration ID is a capability token. Every impersonation route — forged intent (T1),
MIME competition (T2), cloned tag (T3), leaked ID from backups/logs (T10/T11) — reduces to
"learned the token". No scheme short of per-tap challenge–response (impossible: the
sticker has no key and cannot sign) changes that. NTAG21x tag-side password protection
(PWD/AUTH0/PACK) exists [DOCUMENTED — NXP datasheet] but is weak (16-bit PACK,
community brute-forced in the Amiibo ecosystem) and breaks standard NDEF dispatch on both
platforms (the reader must raw-transceive an AUTH command before reading). Verdict: do
not chase unforgeability; tier the impact of what the token can do (T7/T14) and keep the
token off logs (T11).

### 4.5 Malicious NDEF payload matrix

| Record | OS behavior | Flint policy |
| --- | --- | --- |
| URI / absolute URL | Auto-dispatch ACTION_VIEW (browser/handler) [DOCUMENTED-weak] | Never write; never parse or open; unknown record → no-op |
| Smart poster | URI-bearing container [UNCERTAIN — parser details] | Treat as unknown → no-op |
| vCard | MIME dispatch to contacts-type apps | Unknown MIME → no-op; never import |
| AAR | May launch an arbitrary package name in the record | Not needed for foreground dispatch; if used, only Flint's own package; never process AARs read from tags |
| External/custom MIME | Only apps declaring that MIME | The one record Flint writes and reads; strict bounds/version checks |
| Malformed/oversized | Parser lives in the OS stack [ANALYSIS] | App-side: length caps, try/catch, fail closed; never trust array indices |

## 5. Mitigation evaluation (what each actually buys)

| Mitigation | Buys | Cost | Verdict |
| --- | --- | --- | --- |
| Random opaque 128-bit registration ID (CSPRNG) | Non-guessable bearer token; prevents ID collisions across devices/users; better privacy than UID | ~0 | v1 must-have |
| Allowlist-before-action (unregistered = silent no-op) | Kills T6, T1-forgery, T4 crafted tags, most of T13 | ~0 | v1 must-have |
| Custom MIME-only record; never open NDEF URLs | Removes T4 URL surface; keeps OS from auto-launching browser from Flint's tags | ~0 | v1 must-have |
| Foreground dispatch only (Android) / in-app scan (iOS) | Removes MIME competition (T2), task injection (T13), locked-screen ambiguity; bounds the feature to "user is already in Flint" | Real UX cost (no tap-anywhere magic) | v1 must-have; background dispatch is a separate reviewed feature |
| Debounce/dedup/idempotent transitions | T9, accidental double-taps, replay nuisance | Small | v1 must-have |
| Shared authorization funnel (same confirm/PIN policy as Shortcuts; iOS PIN covers NFC-originated mutations) | T7, T14 — the real harm cases | Small; reuse `confirmFlintStart` pattern | v1 must-have; make it an architecture rule, not a patch |
| Never log token/UID; alias in history | T11 | ~0 | v1 must-have |
| Explicit registration/reassignment flow; factory-UID re-registration hint (non-secret, local) | T8 | Small | v1 must-have |
| HMAC over the ID with app-local Keystore/Keychain key | Only scenario: ID leaked but key unknown; blocks forged-intent replay of a leaked ID. Clone copies the MAC; key is device-bound; key loss on reinstall matches allowlist loss | ~40 B payload (fits 504 B) + key management + cross-platform key code | v1.x optional, documented as defense-in-depth; NOT v1 |
| NTAG21x PWD/AUTH0 tag protection | Reader-side access control (weak) | Breaks standard dispatch; weak PACK; raw transceive complexity | Rejected |
| UID-based mapping | None over random ID; worse privacy; clonable | — | Rejected |
| Anti-clone heuristics / attacker fingerprinting | Security theater at this trust level | — | Rejected |

## 6. The honest core question: what does the sticker ADD?

With a local-only trust model, an attacker with physical phone access can already do
everything user-level (and on Android there is not even a PIN to defeat). The sticker adds
exactly four things and nothing else:

1. A possession-triggered automation channel that fires without an explicit in-app moment
   (Android especially, if background dispatch is ever enabled) — this is both the value
   and the incremental risk (T7/T14).
2. A potential bypass of UI-only authorization (iOS PIN/confirmations) if trigger paths
   are wired around the funnel — the single most important thing to design out (T7).
3. A new untrusted-input parsing surface and DoS vector (T4/T9).
4. Physical-world disclosure of a random token via the sticker itself (T3/T11).

It adds no remote attack surface (no network involvement; Android release has no INTERNET
permission), no privilege escalation, and no exfiltration path (the tag carries no PII).
Therefore proportionate v1 = the must-have list in §5. Everything beyond it for a
2-developer OSS app is security theater.

## 7. Privacy

- Tag payload: one vendor MIME string + a random token (+ optional schema version). A
  stranger who finds a tag learns only "this is a Flint tag" — no rule names, no session
  names, no user-identifying data. Do not put user-entered text in the payload.
- Lost/found tag = lost key: expose in-app "unregister this sticker" immediately; no
  remote revocation is possible or needed (nothing to revoke server-side).
- Logging: never record token/UID; history stores alias + "triggered by NFC" like the
  existing policy (docs/privacy-policy.md: history excludes raw URLs/package identifiers;
  400-day rolling retention). [DOCUMENTED]
- GDPR-ish: with no accounts and no server, the developers do not process personal data;
  the registration record is local personal data owned by the user. Apply Art. 5(1)(c)
  minimization as a design analog: store alias + rule ID + token, delete on
  unregistration/app-data clear, nothing else.
- Store disclosure: Android release gains `android.permission.NFC` (normal permission) —
  update the data-safety/permissions docs (docs/store/android/permissions.md,
  data-safety.md); iOS gains the CoreNFC "Near Field Communication Tag Reading"
  entitlement with its App Store justification text.

## 8. Prioritized mitigation plan

**v1 must-have** (mapped): M1 random 128-bit ID [T3,T8]; M2 allowlist-before-action
[T1,T2,T4,T6]; M3 custom-MIME-only, never open URLs [T4]; M4 foreground-dispatch-only
(Android)/in-app scan (iOS) [T2,T13, lock-screen ambiguity]; M5 shared authorization
funnel incl. iOS PIN coverage and confirm-before-act for high-impact rules (Hardcore
disable, Emergency Pass, stopping a running protection) [T7,T14]; M6 debounce + dedup +
idempotent transitions [T5,T9]; M7 no token/UID in logs [T11]; M8 explicit
register/reassign flow + factory-UID re-registration hint [T8]; M9 schema version byte,
fail closed [T12]; M10 store-data disclosure updates [privacy].

**v1.x / later**: background tag dispatch behind an explicit setting with the full
no-op-for-unknown guarantee and UX review [T13]; HMAC-signed payload with app-local key
[T1-with-leaked-ID]; considered reporting UI for unregistered taps (opt-in).

**Rejected**: NTAG21x password protection; UID-based mapping; anti-clone heuristics;
any scheme implying unforgeability at this trust level.

## 9. Open verification questions (device/doc)

- Android lock-screen/off-screen dispatch behavior across target OEMs [UNCERTAIN].
- Exact iOS background-notification behavior for NDEF payloads on iPhone XS+ [UNCERTAIN,
  docs not re-fetched].
- Android NDEF parser behavior for smart-poster records [UNCERTAIN].
- Play data-safety wording for the NFC permission [UNCERTAIN].

## 10. Sources

Repo (verified this session): docs/acceptance/v1-capability-ledger.md (F03, 2.5, 2.6, 3.2);
docs/privacy-policy.md; SECURITY.md; android-app manifests (app, blocking-overlay,
blocking-accessibility, core-common); FlintAppLock.swift; FlintShortcutsRunner.swift;
DataStore usage grep. Web (canonical, not re-fetched this session — see §1 note):
Android NFC basics https://developer.android.com/guide/topics/connectivity/nfc/nfc;
Android advanced NFC https://developer.android.com/guide/topics/connectivity/nfc/advanced-nfc;
Apple Core NFC https://developer.apple.com/documentation/corenfc; OWASP MASTG
https://mas.owasp.org/MASTG/ (MASVS-PLATFORM-2); NXP NTAG213/215/216 datasheet
https://www.nxp.com/docs/en/data-sheet/NTAG213_215_216.pdf; Flipper Zero NFC docs
https://docs.flipper.net/nfc; amiitool https://github.com/socram8888/amiitool;
classic NFC threat literature: Haselsteiner & Breitfuß, "Security in near field
communication (NFC)" (Nokia white paper, 2006; widely mirrored).
