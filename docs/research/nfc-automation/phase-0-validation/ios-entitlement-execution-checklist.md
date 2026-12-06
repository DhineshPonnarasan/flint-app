# iOS entitlement validation — developer execution checklist

**Purpose:** clear blocker **B-1/B-2** (iOS NFC entitlement availability).
**Owner:** Developer A — requires a **macOS host with Xcode** and **Apple Account Holder access**
to `com.flint.peakfocus`. **Cannot be executed on the Windows host used for Phase 0.**
**Status of this checklist: NOT RUN (0 of 14 steps complete).**

> **Rule:** record an outcome for every step. Do not mark a step complete on expectation —
> only on observed evidence (screenshot, portal record, or console output).

---

## Stage 1 — Establish the facts (read-only, ~10 min)

- [ ] **A1.1** Confirm you are on macOS with Xcode installed. Record versions:
      `xcodebuild -version` → ____________ · `swift --version` → ____________
- [ ] **A1.2** Record the Apple Account Holder / team: Team ID `__________` · account `__________`
      (record the **ID only** — never a password, key or session token)
- [ ] **A1.3** Regenerate the project from the spec — **never hand-edit `Flint.xcodeproj`**:
      ```sh
      cd ios-app && make ios-gen        # xcodegen from project.yml
      ```
      Confirm `ios-app/Flint.xcodeproj` appears (it is git-ignored — expected).
- [ ] **A1.4** Verify the current entitlements file has **no** NFC key (baseline):
      `grep -c nfc ios-app/Flint/Flint.entitlements` → expected **0**

## Stage 2 — Check capability availability (the decisive question)

- [ ] **A2.1** Open `Flint.xcodeproj` → target **Flint** → **Signing & Capabilities**
      → **+ Capability** → search **Near Field Communication Tag Reading**.
      - [ ] **Selectable** → go to Stage 3
      - [ ] **Not selectable / greyed out** → go to Stage 4
      - [ ] Xcode not signed in / no team → **BLOCKED**, record why
- [ ] **A2.2** Record the **exact** entitlement array Xcode writes:
      `com.apple.developer.nfc.readersession.formats = [ __________ ]`
      (expected candidates: `TAG`, `NDEF`, or both — this resolves research open question **U3**)
- [ ] **A2.3** Verify where it landed:
      ```sh
      grep -A2 readersession ios-app/Flint/Flint.entitlements
      ```
      Expected: the key present in `Flint.entitlements` (XcodeGen owns this file; it is tracked).
- [ ] **A2.4** Confirm the App ID in the developer portal shows the capability:
      Certificates, Identifiers & Profiles → Identifiers → `com.flint.peakfocus`
      → Capabilities → **Near Field Communication Tag Reading** = enabled.
      Capture a screenshot (redact the team ID if desired).
- [ ] **A2.5** Confirm the provisioning profile was regenerated and includes the entitlement
      (Automatic signing usually does this). Record profile name + expiry: ____________

## Stage 3 — If selectable: wire it up and prove it (still no app feature code)

- [ ] **A3.1** Add the usage description **via `ios-app/project.yml`**, not by editing the
      generated plist — under the host target's `info.properties`:
      ```yaml
      NFCReaderUsageDescription: "Flint reads nearby NFC tags to start a focus session when you tap your Flint sticker."
      ```
      then `make ios-gen` again. Confirm it appears in the generated Info.plist.
      *Accurate and localized per App Review 5.1.1(ii); a missing/wrong string is a crash + rejection risk.*
- [ ] **A3.2** Build for a **physical device** (not simulator — simulators have no NFC radio):
      ```sh
      make ios-build          # or xcodebuild -scheme Flint -destination 'generic/platform=iOS'
      ```
      Status: **PASS / FAIL** — output: ____________
- [ ] **A3.3** Run the **foreground read spike in a scratch target** (do NOT add NFC code to
      `ios-app` during Phase 0). On an iPhone XS+:
      - Start `NFCTagReaderSession` (iOS 13+; our floor is iOS 16.0 → available)
      - Tap one of our stickers
      - Capture: `tag.identifier` (7 bytes, expect first byte `04h`) + NDEF bytes
      Status: **PASS / FAIL / NOT RUN**
- [ ] **A3.4** **Negative control (important):** temporarily build **without**
      `NFCReaderUsageDescription` and start a session → confirm the app **terminates**.
      This proves the string is genuinely mandatory rather than assumed.
      Status: **PASS / FAIL / NOT RUN** *(restore A3.1 afterwards)*
- [ ] **A3.5** Record whether `NFCNDEFReaderSession` (needs `NDEF`) or only
      `NFCTagReaderSession` (needs `TAG`) is usable with the granted array:
      **usable: ____________**

## Stage 4 — If NOT selectable: request the entitlement

- [ ] **A4.1** Follow the same process already documented for Family Controls in
      `docs/store/ios/review-notes.md` (Certificates, Identifiers & Profiles → App ID →
      enable Near Field Communication Tag Reading → Save → regenerate profile).
- [ ] **A4.2** If the portal requires an entitlement request / justification, model the text on
      the Family Controls request template in `review-notes.md`, stating honestly:
      Flint is a local-first focus utility; NFC is read only when the user opens the scan
      screen and taps their own sticker; no tag data leaves the device.
- [ ] **A4.3** Record request date + status. **Do not predict turnaround.**
      Status: **SUBMITTED / BLOCKED (record reason)**
- [ ] **A4.4** If the capability is genuinely unavailable for this App ID, record that as a
      **FAIL** and escalate — it invalidates the iOS plan (`11` Phase 0 exit criterion).

## Stage 5 — Evidence pack

Attach to this directory (redact team IDs and any personal data):

- [ ] Screenshot of Signing & Capabilities showing the NFC capability
- [ ] Screenshot of the portal App ID capability list
- [ ] `Flint.entitlements` diff (expected: one new key)
- [ ] Generated Info.plist containing `NFCReaderUsageDescription`
- [ ] Physical-device read transcript: UID hex + NDEF bytes
- [ ] Xcode version, macOS version, device model, iOS version

---

## Pass / fail gate

| Condition | Verdict |
| --- | --- |
| A2.1 selectable **and** A2.2 array recorded **and** A3.3 physical read succeeds | **PASS** → iOS may enter Phase 1 |
| A2.1 selectable but no physical device available for A3.3 | **BLOCKED** (provisioning OK, read path unproven) |
| A2.1 not selectable, A4 request submitted | **BLOCKED** — wait; no Phase 1 iOS work |
| A2.1 not selectable and request refused | **FAIL** → reopen architecture for iOS (Shortcuts-NFC fallback per `02`) |
| Not run | **NOT RUN** |

**Current overall status: BLOCKED — 0/14 steps executed.**
