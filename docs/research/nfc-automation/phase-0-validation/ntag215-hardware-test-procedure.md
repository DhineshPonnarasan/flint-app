# NTAG215 physical hardware test procedure — Phase 0

**Status: NOT RUN (all hardware cases) — static/protocol facts PASS**
**Hardware:** the purchased BQBIQT `BQ-215QBK…-50` stickers (NTAG215, ISO/IEC 14443A, 13.56 MHz,
540 B total / ~504 B user memory, 100 k write cycles, 10-year retention).
**Environment constraint:** this Windows host has **no NFC reader** (`Get-PnpDevice` → no NFC class
device), **no Android device** (`adb devices` → empty) and **no iPhone**. The AVD has no `hw.nfc`
and the emulator has no tag-injection mechanism.

**Therefore: zero physical tests were executed. No result below is claimed as observed.**

---

## 0. What can be verified without hardware (static)

| # | Item | Basis | Status |
| --- | --- | --- | --- |
| S1 | NTAG215 = 135 pages × 4 B = **540 B** total; user area pages 4–129 = **504 B** | NXP NTAG213/215/216 datasheet, cited in `05-ntag215-hardware-analysis.md` | **PASS** (documented) |
| S2 | Capability Container `E1 10 3E 00` declares a **496 B** NDEF area → max single NDEF message ≈ **491–493 B** | same | **PASS** (documented + calculated) |
| S3 | Our payload needs **19 B** (`version 1 + token 16 + flags 1`) → >25× headroom | `13-architecture-decision-record.md` §D5 | **PASS** (calculated) |
| S4 | UID is **7 bytes**, factory-programmed, NXP manufacturer byte `04h`, not user-writable on genuine chips | NXP datasheet | **PASS** (documented) |
| S5 | Lock bits (static lock page 2, dynamic lock page `0x82`, CC `0Fh` read-only marker, CFGLCK) program **0→1 irreversibly** | NXP datasheet | **PASS** (documented) |
| S6 | Password protection = 32-bit PWD / 16-bit PACK / AUTH0 / PROT / AUTHLIM (pages `0x83`–`0x86`); default `PROT=0` blocks **write only**, not read | NXP datasheet | **PASS** (documented) |
| S7 | GET_VERSION response byte for NTAG215 storage = **`0x11`** (NTAG213 = `0x0B`, NTAG216 = `0x13`) | NXP datasheet | **PASS** (documented) — **must be confirmed against the physical batch** |
| S8 | NDEF/Type-2 flow does not verify UID or originality signature by default | `05` | **PASS** (documented) |

**Note on the brief's "45 pages":** that figure belongs to **NTAG213**, not NTAG215. NTAG215 has
135 pages. Corrected in `05`; recorded here so the test team does not use the wrong map.

---

## 1. Preconditions

- [ ] ≥3 stickers from the `BQ-215QBK…-50` batch (use one as a **sacrificial** lock/write test unit).
- [ ] Physical device with NFC: **iPhone XS or later** (iOS 16+) **and** an Android device (API 23+).
- [ ] A tag-reading utility **or** a scratch harness (never `android-app` / `ios-app` during Phase 0).
- [ ] Optional but recommended: a dedicated NFC reader (e.g. ACR122U / Proxmark3) for `GET_VERSION`.
- [ ] Record: sticker batch label, device model, OS version, tool version.

**Sacrificial unit rule:** NTAG215 locking and password-setting are **irreversible**. Never run
T-H08/T-H09 on a sticker you intend to ship to a user.

---

## 2. Hardware test cases

| ID | Test | Method | Expected | Status |
| --- | --- | --- | --- | --- |
| **H-01** | **NDEF detection** | Bring tag into field with NDEF reader | Tag detected as ISO14443-3A Type 2; CC page readable | **NOT RUN** |
| **H-02** | **NDEF reading** | Read after writing (H-04) | `Ndef.getNdefMessage()` returns exactly 1 record, MIME `application/x-flint-nfc`, payload 19 bytes | **NOT RUN** |
| **H-03** | **NDEF write** | Write 19-byte record to a blank sticker | Write succeeds; read-back matches | **NOT RUN** |
| **H-04** | **Payload round trip** | Encode → write → read → decode, 10× | Decoded `version==0x01`, token byte-identical, flags `0x00`; **10/10 identical** | **NOT RUN** |
| **H-05** | **GET_VERSION** | ISO14443-4/T2T `GET_VERSION` command (0x60) | Response `00 04 04 02 01 00 11 03` — vendor `04h`, storage size **`11h`** | **NOT RUN** |
| **H-06** | **Storage identifier `0x11`** | Same as H-05, on ≥3 stickers from the batch | All report `11h` (proves genuine NTAG215, not 213/216) | **NOT RUN** |
| **H-07** | **Tag UID availability** | Read UID from foreground session (iOS `NFCTagReaderSession` / Android `Tag.getId()`) | 7 bytes, first byte `04h`; stable across repeated reads on the **same** device | **NOT RUN** |
| **H-08** | **Read/write protection behavior** *(sacrificial sticker)* | Write NDEF → lock via static/dynamic lock bytes | Subsequent write **fails**; read **still succeeds**; **irreversible** | **NOT RUN** |
| **H-09** | **Password protection behavior** *(sacrificial sticker)* | Set AUTH0/PROT, then attempt read and write | `PROT=0`: read OK, write blocked; `PROT=1`: read blocked. Confirm it **breaks standard NDEF dispatch** as `05` predicts | **NOT RUN** |
| **H-10** | **Repeated scanning** | 50 consecutive reads of the same registered sticker | 50/50 success; **no** degradation; identifies natural double-fire rate for debounce tuning (M6) | **NOT RUN** |
| **H-11** | **Two stickers in sequence** | Read sticker A then sticker B within 1 s | Distinct UIDs and distinct tokens; no cross-association | **NOT RUN** |
| **H-12** | **Unregistered sticker** | Read a sticker never written by Flint | Not in registry → **silent no-op** (allowlist-before-action) | **NOT RUN** |
| **H-13** | **Write endurance spot-check** | 100 write cycles on one sticker | All succeed (rated 100 000) | **NOT RUN** |
| **H-14** | **Placement / detune** | Sticker on metal, near battery, under 1 mm plastic | Read succeeds at ~1–2 cm; fails on bare metal without ferrite → informs placement guidance | **NOT RUN** |
| **H-15** | **Cloned-tag control** | Copy payload to a writable/UID-writable card | Clone **succeeds** (expected — proves UID/payload are not credentials) | **NOT RUN** |

### Explicitly out of scope for Phase 0

- NDEF **write** on iOS must be confirmed in the same run as H-03 (iOS write requires the `TAG`
  entitlement and a `NFCTagReaderSession`; see `ios-entitlement-validation.md` E7).
- Read-only locking as a **product** decision is deferred (`12` B8) — H-08 is a capability probe on a
  sacrificial unit only.

---

## 3. Suggested execution order

1. **H-05 / H-06 first** (GET_VERSION) — cheap, and it validates the entire batch before anything
   else is attempted. *If `11h` does not come back, stop: the memory map assumptions are wrong.*
2. H-01 → H-03 → H-04 (read path and round trip).
3. H-07 (UID), H-10/H-11 (repeat & sequencing), H-12 (unregistered).
4. H-15 (clone control), H-14 (placement).
5. H-08 / H-09 **last**, on the sacrificial sticker only.

**Stop rule:** any deviation from the expected `GET_VERSION` response halts hardware validation and
reopens `05` (hardware analysis) before any further work.

---

## 4. Evidence to capture

For every case: device model + OS build, tool/app version, sticker batch label, and either a
logcat/console transcript or a photograph of the reader output. Screenshots alone are insufficient
for H-05 — capture the raw response bytes.

Record results in `phase-0-results.md` using only `PASS` / `FAIL` / `BLOCKED` / `NOT RUN`.
**Never write a result that was not actually observed.**
