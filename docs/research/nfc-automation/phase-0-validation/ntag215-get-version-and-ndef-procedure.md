# NTAG215 physical test procedure — GET_VERSION and NDEF round-trip

**Status: NOT RUN (0 of 12 steps executed)**
**Hardware:** stickers from the `BQBIQT / BQ-215QBK…-50` batch (NTAG215).
**Why this exists:** everything about the chips so far is *datasheet*-derived. This procedure is
the only thing that proves the batch in our hands is genuine NTAG215 and that our payload survives
a write/read cycle.

**Environment check (this host):** no NFC reader attached (`Get-PnpDevice` → no NFC-class device),
no Android device (`adb devices` → empty), no iPhone connected. → **Every step below is `NOT RUN`.**

---

## Part A — GET_VERSION (identity proof)

### A.1 What it is

`GET_VERSION` is a T2T command (opcode `0x60`) that returns an 8-byte factory identification block.
It **cannot be faked by a written NDEF payload** — it is issued as a raw transceive, so it identifies
the silicon rather than the content. This is why it runs **first**: if the batch is not NTAG215,
every memory-map assumption in the research is wrong.

### A.2 Expected response

| Byte index | Expected | Meaning |
| --- | --- | --- |
| 0 | `0x00` | Version header (fixed) |
| 1 | `0x04` | Vendor = **NXP** |
| 2 | `0x04` | Product type = **NTAG** |
| 3 | `0x02` | Product subtype (50 pF) |
| 4 | `0x01` | Major product version |
| 5 | `0x00` | Minor product version |
| **6** | **`0x11`** | **Storage size — the decisive NTAG215 identifier** |
| 7 | `0x03` | Trailing byte per datasheet (not used for identification) |

**Full expected response: `00 04 04 02 01 00 11 03`**

Decisive comparisons (from `05-ntag215-hardware-analysis.md`):

| Storage byte | Chip |
| --- | --- |
| `0x0B` | NTAG213 (**45 pages — the brief's "45 pages" figure belongs here, not to 215**) |
| **`0x11`** | **NTAG215 — expected** |
| `0x13` | NTAG216 |

**STOP RULE: if byte 6 ≠ `0x11`, halt hardware validation and reopen `05`.**

### A.3 How to run it

**Option 1 — Android scratch harness (raw transceive)**

```kotlin
val tag: Tag = ...                       // from onTagDiscovered
val nfcA = NfcA.get(tag)
nfcA.connect()
val resp: ByteArray = nfcA.transceive(byteArrayOf(0x60))   // GET_VERSION
Log.i("NfcPhase0", "GET_VERSION=${resp.toHex()}")          // expect 0004040201001103
nfcA.close()
```

> Use `NfcA`, **not** `Ndef`, for this step — `Ndef` only exposes NDEF file access.
> Note `FLAG_READER_SKIP_NDEF_CHECK` may be needed so the OS does not pre-read NDEF.

**Option 2 — iOS scratch target (`NFCTagReaderSession`)**

```swift
// Requires the TAG entitlement — see ios-entitlement-execution-checklist.md Stage 2
case .miFare(let tag):
    let cmd = NFCMiFareCommand(rawCommand: Data([0x60]))
    tag.sendMiFareCommand(cmd) { data, error in
        print("GET_VERSION=\(data.map { String(format: "%02x", $0) }.joined())")
    }
```

> On iOS a Type-2 tag is delivered as `.miFare` with `mifareFamily == .ultralight`
> (`02-ios-nfc-research.md`). **If only `NDEF` is granted, this step is `BLOCKED`** — an NDEF
> session cannot issue raw commands. Record that explicitly rather than skipping silently.

**Option 3 — external reader** (ACR122U / Proxmark3 / any NFC diagnostic app) if neither phone
is available. Acceptable for chip identity; not acceptable for phone-behavior evidence.

### A.4 Steps

| ID | Step | Expected | Status |
| --- | --- | --- | --- |
| **V-01** | `GET_VERSION` on sticker #1 | `00 04 04 02 01 00 11 03` | **NOT RUN** |
| **V-02** | `GET_VERSION` on sticker #2 and #3 (batch sample) | same byte 6 = `11` on all | **NOT RUN** |
| **V-03** | Record batch label + device + tool version | evidence row complete | **NOT RUN** |
| **V-04** | If byte 6 ≠ `11` on any unit | **STOP** → reopen `05` | **NOT RUN** |
| **V-05** | Confirm UID readable in the same session | 7 bytes, first byte `04h` | **NOT RUN** |

---

## Part B — NDEF round-trip (payload proof)

### B.1 Payload under test (`13-architecture-decision-record.md` §D5)

| Offset | Size | Field | Value |
| --- | --- | --- | --- |
| 0 | 1 | schema version | `0x01` |
| 1 | 16 | token | 128-bit random (CSPRNG) |
| 17 | 1 | flags/reserved | `0x00` |

**Total 19 bytes**, MIME type **`application/x-flint-nfc`**, written as a single record.
Capacity context: CC declares 496 B → max NDEF ≈ **491–493 B** → >25× headroom.

### B.2 Steps

| ID | Step | Method | Expected | Status |
| --- | --- | --- | --- | --- |
| **V-06** | **Write** | `NdefRecord.createMime("application/x-flint-nfc", payload19)` → `Ndef.get(tag).writeNdefMessage(msg)` (Android) / `NFCNDEFTag.writeNDEF` (iOS) | write succeeds, no `FormatException` | **NOT RUN** |
| **V-07** | **Read back immediately** | `Ndef.get(tag).ndefMessage` | 1 record; MIME matches; payload **byte-identical** to what was written | **NOT RUN** |
| **V-08** | **Round trip ×10** | encode → write → read → decode, 10 iterations on the same sticker | **10/10** identical; version byte still `0x01`; no drift | **NOT RUN** |
| **V-09** | **Cross-platform round trip** | Write on Android → read on iOS (and reverse) | identical bytes on both platforms | **NOT RUN** |
| **V-10** | **Size reality check** | Read CC page + NDEF length | CC `E1 10 3E 00`; NDEF data area 496 B; our message ≤ 19 B + TLV overhead | **NOT RUN** |
| **V-11** | **Durability spot-check** | 100 write cycles (rated 100 000) | all succeed | **NOT RUN** |
| **V-12** | **Foreign-tag control** | Read a tag written by someone else (URL/text record) | recognized as *not* ours → no action; no crash | **NOT RUN** |

### B.3 Commands (Android scratch harness)

```bat
:: after writing from the harness UI or a debug action
%ANDROID_HOME%\platform-tools\adb.exe logcat -s NfcPhase0:D > roundtrip-v08.log
```

Capture raw hex for V-07/V-08 — **screenshots are not sufficient evidence for byte comparisons**.

### B.4 iOS caveat

iOS NDEF write requires a `NFCNDEFReaderSession`/`NFCTagReaderSession` **and** the entitlement
array to include the needed format. If only `TAG` is granted, use `NFCTagReaderSession` +
`NFCNDEFTag.writeNDEF`. If only `NDEF` is granted, Part A is blocked but Part B works.
**Record which parts are executable with the granted array** — this directly resolves open
question **U3**.

---

## Part C — Evidence pack

For every executed step record:

- [ ] Device model, OS/API level, tool or app version
- [ ] Sticker batch label + UID (hex)
- [ ] Raw hex transcript (`GET_VERSION`, NDEF bytes)
- [ ] Result status: `PASS` / `FAIL` / `BLOCKED` / `NOT RUN`
- [ ] Any deviation from expected bytes, verbatim

**Never record a result that was not observed.** A step that could not be performed is `NOT RUN`,
not `PASS`.

---

## Exit gate

| Condition | Verdict |
| --- | --- |
| V-01 + V-02 show byte 6 = `11` **and** V-06…V-08 pass on both platforms | **PASS** → hardware assumptions proven; payload format may be frozen |
| V-01/V-02 pass, cross-platform V-09 not yet run | **PASS (partial)** → freeze payload, schedule V-09 in Phase 5 |
| No sticker/reader/device available | **BLOCKED** |
| byte 6 ≠ `11` | **FAIL** → halt, reopen `05` |

**Current status: BLOCKED — requires ≥1 physical NFC reader (phone) and ≥2 stickers from the batch.**
