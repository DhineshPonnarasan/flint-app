# 05 — NTAG215 Hardware & Protocol Analysis

**Agent 5 — NFC Hardware and Protocol Specialist**
**Date:** 2026-11-14
**Scope:** Research only. No application source was modified; no dependencies were installed; no git operations were performed. This file is the only artifact produced.
**Evidence classes:** `[DOCUMENTED]` = stated in NXP datasheet / official platform docs. `[OBSERVED]` = commonly reported/observed in practice, not verified on our hardware. `[UNCERTAIN]` = plausible but not verifiable from available sources here; must be verified by lab testing. `[CALCULATED]` = arithmetic derived from documented values.

## 0. Source provenance & evidence base

**Primary source (treat as the datasheet of record):**
NXP Semiconductors, *NTAG213/215/216 — NFC Forum Type 2 Tag compliant IC with 144/504/888 bytes user memory*, Rev. 3.2, 2 June 2015, Doc 265332 (`NTAG213_215_216.pdf`). Full URL: `https://www.nxp.com/docs/en/data-sheet/NTAG213_215_216.pdf` — this exact URL returns 404 to non-browser fetchers today; the full text was extracted locally from a mirror (`https://resources.mrchip.cn/storage/pdf/20221115/536cc1df84377a179e687c052517567f.pdf`) that presents itself as the same Rev. 3.2 document. Section/table references below cite the Rev. 3.2 content. `[DOCUMENTED, via mirror of the NXP datasheet — the live NXP URL should be re-checked by another agent if provenance matters]`

**User-supplied hardware description (NOT independently verified; no product photographs were supplied to me and none are invented):**

- Chip: NTAG215, 13.56 MHz, ISO/IEC 14443A
- Total memory 540 bytes; user-available ~504 bytes
- Write endurance 100,000 cycles; data retention 10 years
- Adhesive sticker form factor; packaging label "BQBIQT - BQ-215QBK... - 50"

The datasheet corroborates 13.56 MHz, ISO/IEC 14443 Type A, 540 B total / 135 pages / 504 B user memory, 100,000 write cycles, 10-year retention (datasheet §1.4, §2.1, Table 1). The packaging label and the sticker's antenna dimensions, vendor authenticity, and physical layer (e.g., actual NTAG215 vs. generic T2T-compatible clone) are `[UNCERTAIN]` — the only way to confirm the die inside one of these stickers is to scan one and issue `GET_VERSION` (see §6.4).

**Correction to the research brief:** the brief asserts "540 bytes total and 45 × 4-byte pages". Those two numbers do not describe the same chip.

- NTAG213 = **45 pages** = 180 B total = 144 B user memory.
- **NTAG215 = 135 pages = 540 B total = 504 B user memory** (datasheet §2.1, §8.1, Figure 6).
- NTAG216 = 231 pages = 924 B total = 888 B user memory.

`[DOCUMENTED]`. Treat the brief's "45 pages" figure as a mistaken carry-over from NTAG213; all analysis below uses 135 pages.

**Web access constraints during research:** `websearch` returned HTTP 402; DuckDuckGo rate-limited several queries; NXP's own site 404s the datasheet URL for this fetcher. Secondary web facts are therefore marked accordingly and double-checked against the datasheet wherever possible.

---

## 1. NTAG215 memory map (exact)

EEPROM: 135 pages × 4 bytes = **540 bytes total** (datasheet §2.1, §8.1). ATQA `0x0044`, SAK `0x00` (§9.4, Tables 24–25) — SAK 0x00 confirms this is a T2T/ISO14443-3-A tag, **not** ISO/IEC 14443-4 ISO-DEP. 7-byte UID, cascade level 2 (CT = `0x88`). `[DOCUMENTED]`

| Page (hex / dec) | Bytes | Name / function | Writable? |
|---|---|---|---|
| 0x00–0x01 (0–1) + byte 0 of 0x02 | 9 B | UID + 2 check bytes: SN0…SN6, BCC0 = CT⊕SN0⊕SN1⊕SN2, BCC1 = SN3⊕SN4⊕SN5⊕SN6 (§8.5.1; SN0 = `0x04` = NXP per ISO/IEC 14443-3) | **No** — programmed and write-protected at production test |
| 0x02 byte 1 (byte 1 of page 2) | 1 B | Internal data (reserved for NXP) | No / RFU |
| 0x02 bytes 2–3 | 2 B | **Static lock bytes** (L3…L15 per page + block-locking bits BLx) — OR-only programming, irreversible, tearing-proof | Lock bits only: 0→1, never 1→0 |
| 0x03 (3) | 4 B | **Capability Container (CC)** — delivery value `E1 10 3E 00` (E1 = T2T magic, 10 = version 1.0, 3E = NDEF data area size, 00 = access) | Bits may only be set 0→1 (irreversible, tearing-proof) |
| 0x04–0x81 (4–129) | 504 B | **User memory** — data pages. Delivery: page 4 = `03 00 FE 00` (zero-length NDEF TLV + terminator), page 5 = `00 00 00 00`; page ≥ 5 content undefined at delivery | **Yes** — normal WRITE/FAST_WRITE/COMPATIBILITY_WRITE, subject to AUTH0/PROT, locks, and CFGLCK |
| 0x82 (130) | 4 B | **Dynamic lock bytes** — cover pages 0x10 (16) onward, 16-page granularity for NTAG215 (locks 456 data bytes, i.e. pages 16–127 at 16-page granularity + bit 7 of byte 0 locks pages 128–129); byte 3 always reads `BDh`; default `00 00 00` | Lock bits only: 0→1, irreversible, tearing-proof |
| 0x83 (131) | 4 B | **CFG0 / page 131**: MIRROR (byte 0, incl. STRG_MOD_EN), RFUI (byte 1), MIRROR_PAGE (byte 2), AUTH0 (byte 3, default `FF` = protection disabled) | Yes (unless CFGLCK or AUTH0 protects) |
| 0x84 (132) | 4 B | **CFG1 / page 132**: ACCESS byte (byte 0) — PROT (b7), CFGLCK (b6), RFUI (b5), NFC_CNT_EN (b4), NFC_CNT_PWD_PROT (b3), AUTHLIM (b2:0) | Yes (unless CFGLCK/AUTH0 protects). PROT, CFGLCK, AUTHLIM are the access-rights bits — there is no separate "CONFIG page 3 / bytes 28–31"; the brief's description refers to this ACCESS byte |
| 0x85 (133) | 4 B | **PWD** (32-bit password, LSB first), default `FF FF FF FF`. **Never readable** — READs return `00h` | Yes (even when CFGLCK = 1; recommend AUTH0 = page 0x85 after writing PWD) |
| 0x86 (134) | 4 B | **PACK** (16-bit password acknowledge, LSB first) + RFU bytes, default `00 00`. **Never readable** | Yes (even when CFGLCK = 1) |

Byte counts: 26 B manufacturer/config data + 28 lock bits + 4 B CC + 504 B user + 8 B dynamic lock/config ≈ 540 B total `[DOCUMENTED, §8.1]`.

**What exactly is user-writable (plain answer):**

1. **Always/only:** data pages 0x04–0x81 (**504 bytes**, pages 4–129).
2. **One-way only (0→1):** CC bits (page 3 byte 3 etc.), static lock bytes (page 2 bytes 2–3), dynamic lock bytes (page 0x82) — these never return to 0 and there is no EEPROM erase.
3. **Config bytes:** MIRROR, MIRROR_PAGE, AUTH0 (page 0x83), ACCESS (page 0x84), optionally frozen by CFGLCK; PWD/PACK (pages 0x85/0x86) always writable while not protected by AUTH0, and always writable even under CFGLCK.
4. **Not writable at all:** UID + BCC bytes, internal byte (page 2 byte 1).

NDEF and delivery state: at delivery page 4 = `03 00 FE 00` = empty NDEF TLV (`03`, length `00`) + TLV terminator `FE` (§8.5.6 Table 6). So a factory tag is a valid empty NDEF tag.

---

## 2. NDEF support

### 2.1 Capability container and NDEF data area

`[DOCUMENTED, §8.5.4, Table 4]` — CC (page 3) at delivery: `E1 10 3E 00`.

- Byte 0: `E1` = NFC Forum T2T magic.
- Byte 1: `0x10` = T2T version 1.0.
- Byte 2: `0x3E` (62) → NDEF data area size = 62 × 8 = **496 bytes** (field unit = 8 bytes per NFC Forum T2T).
- Byte 3: `00` = no access restriction (`0F` would mark the NDEF area read-only — see §4).

Delivery CC for the sibling chips (for reference): NTAG213 `E1 10 12 00` → 18 × 8 = 144 B; NTAG216 `E1 10 6D 00` → 109 × 8 = 872 B (datasheet Table 4).

**Note:** the 496-byte declared NDEF area is **8 bytes smaller** than the 504-byte user area (pages 128–129 / `0x80`–`0x81` fall outside the CC-declared NDEF area). The datasheet documents both numbers but not the reason. `[DOCUMENTED values; UNCERTAIN reason]`

### 2.2 NDEF message framing (Type 2 Tag)

Per NFC Forum T2T Operation (Technical Specification, v1.1, 31.05.2011 — referenced as Ref. 2 in the datasheet) and NFC Forum NDEF (v1.0, 24.07.2006 — Ref. 3):

```
CC (4 B, page 3)
NDEF
Message
TLV    03  <len>  <NDEF message bytes>        <-- Tag 0x03 = NDEF Message TLV
Terminator
TLV    FE                                     <-- Tag 0xFE = terminator, 1 byte
```

- TLV length field: if message length < `0xFF` (255) → 1 length byte; if ≥ 255 → `0xFF` followed by 2 big-endian length bytes.
- Delivery content: `03 00 FE 00 00` at pages 4–5 = valid zero-length NDEF configuration. `[DOCUMENTED, Table 6]`
- TLV header overhead: 2 B (message ≤ 254 B) or 4 B (message ≥ 255 B), plus 1 B terminator `FE`. `[DOCUMENTED framing; sizes CALCULATED]`

### 2.3 Exact NDEF capacity on NTAG215

Data area per CC = 496 B.

- Short-length path (message ≤ 254 B): `2 + N + 1 ≤ 496` → **N ≤ 493 B**
- Long-length path (message ≥ 255 B): `4 + N + 1 ≤ 496` → **N ≤ 491 B**

So the absolute NDEF-message ceiling is **≈ 491–493 bytes**, and vendors/tooling commonly quote **"492 bytes NDEF capacity"** for NTAG215 (e.g., nfcbuilder.com NTAG215 page; proudtek.com cites datasheet §8.5.4 Table 4; conversely duomy.com quotes 493). `[CALCULATED from DOCUMENTED values; the 492 vs 493 boundary is a [UNCERTAIN] reporting convention, not a chip difference]` — for design purposes, treat **~490 bytes** as the hard ceiling and **≤ 480 bytes** as a safe target.

Note this is **not** the same as "504 bytes": many casual sources (and possibly the packaging we received) conflate user memory with NDEF capacity. The binding number a phone will honor is the CC value: **496 B data area**.

### 2.4 Maximum payload sizes (single-record messages) [CALCULATED]

NDEF record (short record, no ID): `flags/TNF (1) | type length (1) | payload length (1) | type (n) | payload`.

- **URI record** (`TNF = 0x01` well-known, type `U`, RTD_URI): payload = 1 URI-identifier prefix code byte + UTF-8 URI suffix. Fixed overhead ≈ 4 B record header + 1 B prefix code = 5 B.
  - Message ≤ 254 path: max URI suffix ≈ 493 − 8 ≈ **485 ASCII chars**
  - Message ≥ 255 path: ≈ 491 − 10 ≈ **481 ASCII chars**
  - Commonly summarized: **~480 ASCII chars URL** fits in one record.
- **Text record** (`TNF = 0x01`, type `T`, RTD_Text): payload = 1 status byte (encoding/language id length) + 2 B language code (e.g. "en") + text. ~2 B more overhead than URI record → **~478–483 ASCII chars** English text.
- External/custom record types cost 1 B type-length + name length — irrelevant at our sizes.

These ceilings assume the full 496-byte CC area is writable (it is) and no other records are present. Multi-record messages simply partition the same budget.

---

## 3. UID facts

`[DOCUMENTED, §8.5.1]`

- **7-byte UID**, cascade level 2 per ISO/IEC 14443-3; first byte SN0 = `04h` (NXP manufacturer ID); UID spread across page 0, page 1, and byte 0 of page 2.
- **Check bytes:** BCC0 = CT ⊕ SN0 ⊕ SN1 ⊕ SN2 (CT = `88h`), BCC1 = SN3 ⊕ SN4 ⊕ SN5 ⊕ SN6 (§8.5.1 — definitions are stated in text). UID (SN0…SN6) and the two check bytes are stored across page 0, page 1, and byte 0 of page 2; page 2 byte 1 = internal; bytes 2–3 = static lock bytes. Do **not** rely on which physical byte holds BCC0 vs BCC1 — read the UID from the anticollision exchange (SELECT/CT cascade), not from memory offsets. `[DOCUMENTED for the formulas/storage extent; UNCERTAIN for sub-byte BCC placement — the figure's bracket rendering cannot be resolved unambiguously from the vector data and is irrelevant to any app-level use]`
- **Programmed and write-protected at production test.** There is no command to change the UID on a genuine NTAG215; bits cannot be cleared once set and the UID pages are not addressable by WRITE.
- **Unique?** SN0 = `04h` identifies NXP; the remaining 6 bytes are an NXP-allocated serial — effectively unique per die. Uniqueness is a manufacturing property, not a cryptographic guarantee, and there is no public registry to audit it against. `[DOCUMENTED uniqueness property; UNCERTAIN: NXP's allocation scheme is not public]`
- **Locked at manufacture:** yes, both physically and logically.

**UID is NOT a security credential — three distinct reasons (all [DOCUMENTED]):**

1. It is **broadcast in cleartext** during anticollision (ISO/IEC 14443-3), before any authentication exists. Any nearby reader sees it.
2. The T2T protocol has **no reader→tag authentication of the UID** — the phone never proves the tag "owns" the UID; there is nothing to check against.
3. NTAG215's only UID-linked cryptographic artifact is the **originality signature** (§5), which proves *the silicon is a genuine NXP die*, not *which physical tag this is to you*, and is not checked by standard NDEF readers.

**Cloning / emulation reality:**

- **NDEF payload: always clonable.** Any writable tag can be copied byte-for-byte with common tools (NFC Tools, TAGMO, Android TagWriter). Cloning an NTAG215's contents is a sub-minute operation with commodity hardware. `[OBSERVED]`
- **UID: clonable in many setups, not by rewriting a genuine tag.**
  - Genuine NTAG215: UID immutable. `[DOCUMENTED]`
  - "Magic" UID-changeable T2T-compatible stickers (Chinese clone ICs, typically sub-$1 in bulk) can be written with an arbitrary 7-byte UID at ISO/IEC 14443-3 layer and are widely sold as "NTAG215 UID modifiable". `[OBSERVED via marketplace listings; vendor-specific, UNCERTAIN for any specific batch]`
  - Dedicated ISO14443-A emulators (Proxmark3, Chameleon Ultra, Flipper Zero class devices) can emit arbitrary UIDs including `04h`-prefixed ones. `[OBSERVED; capability of those classes of device — not tested against our stickers]`
  - **Android HCE cannot emulate an NTAG215.** Android HCE emulates ISO-DEP cards (ISO/IEC 14443-4, APDUs, AID routing) only, mandates Nfc-A at the link layer, and per Android documentation HCE devices should be assumed to present a *random* UID per tap; Type 2 Tag protocol emulation is not provided. `[DOCUMENTED, developer.android.com/develop/connectivity/nfc/hce]`
  - **iOS cannot emulate cards at all** — Core NFC is reader/writer mode only. `[DOCUMENTED, developer.apple.com/documentation/corenfc]`
- Net: a determined copier with <$100 of gear can reproduce both the UID and the NDEF bytes of one of our stickers. Neither field authenticates anything. `[DOCUMENTED protocol properties; OBSERVED tool availability]`

---

## 4. Write protection mechanisms (NTAG215)

All lock mechanisms program bits 0→1 only; **there is no erase**. Any lock set is **permanent and irreversible** on NTAG215. `[DOCUMENTED, §8.5.2, §8.5.3, §8.5.4]`

### 4.1 Protection mechanisms table

| Mechanism | Register / location | Protects against | Does NOT protect against |
|---|---|---|---|
| **Static lock bits** L3–L15 (one bit per page, pages 3–15) | page 0x02, byte 2-3; set via WRITE to page 2 (bytes are OR-ed) | Writes to CC and pages 4–15 (incl. factory NDEF). Freezing pages containing critical config | Anything ≥ page 16; reading; cloning; UID spoofing |
| **Block-locking bits** BL_CC (b0), BL9-4 (b1), BL15-10 (b2) | page 0x02, byte 2, bits 0–2 | Freezes the *locking configuration itself* for the CC byte (03h), pages 04–09 and 0Ah–0Fh — prevents later "unlock then relock differently" tampering | Reads; ≥ page 10-16 areas covered by dynamic locks |
| **Dynamic lock bytes** (7 × 16-page groups + 128–129 bit) | page 0x82 (130), bytes 0 & 2; byte 3 reads `BDh` | Writes to pages 16–129 = the entire 456-B user payload area in 16-page granularity (with pages 128–129 locked as a pair) | Reads (unless PROT=1 + AUTH0 ≤ page); cloning; config/PWD security |
| **CC read-only access marker** (byte 3 ← `0Fh`, OR-ed) | page 0x03, byte 3 | NFC Forum convention flag telling T2T readers the NDEF area is read-only — well-behaved phones/writers refuse to rewrite | Ill-behaved writers that ignore CC; reads; anything non-NDEF-aware |
| **Full read-only conversion** (static locks on pages 3–15 + dynamic locks on 16–129 + CC `0Fh`) | composed above | Byte-for-byte permanent freeze of the tag (factory-birth-of-death tag) | Physical destruction (shearing sticker) — irrelevant; cloning to *another* tag — nothing stops that |
| **Password protection — PWD/PACK** | PWD page 0x85 (32-bit, LSB-first), PACK page 0x86 (16-bit); never readable (reads return `00h`) | Unauthorized WRITE (PROT=0) or unauthorized READ+WRITE (PROT=1) to pages ≥ AUTH0 | Reading NDEF when PROT=0 (default); cloning (payload is fully readable); brute force of the 32-bit PWD unless AUTHLIM set; the password itself is only 32 bits |
| **AUTH0** (first protected page; default `FFh` = disabled) | page 0x83, byte 3 | Defines from which page password verification is required; a value higher than the last user page effectively disables protection; typical hardening: AUTH0 = 0x85 (protect PWD page) or 0x04 (protect all user memory) | Pages below AUTH0 (still unprotected); AUTH0 itself is a normal config byte — it can be rewritten until CFGLCK is set; does nothing against reads/cloning |
| **PROT bit** (b7 of ACCESS byte) | page 0x84, byte 0, bit 7 | Selects write-only protection (0b, default) vs read+write protection (1b) | As above |
| **CFGLCK bit** (b6 of ACCESS byte) | page 0x84, byte 0, bit 6 | Permanently locks first two config pages (0x83/0x84: MIRROR/AUTH0 and ACCESS) against writes; takes effect after power cycle; PWD/PACK remain writable by design | PWD/PACK changes; brute force |
| **AUTHLIM** (3 bits, b2:0 of ACCESS byte) | page 0x84, byte 0 | Limits negative PWD_AUTH attempts; on reaching the limit, the protected region is **permanently** dead to PWD_AUTH — ever (even with the correct password) | Denial-of-service via deliberate failed attempts (attacker bricks your sticker); does not encrypt anything |
| **NFC_CNT_EN / NFC_CNT_PWD_PROT** | page 0x84 bits 4 and 3; counter is 24-bit, auto-incremented on first READ/FAST_READ after power-up; mirror via MIRROR/MIRROR_PAGE (UID/counter ASCII into NDEF) | Tap counting / optional audit; can gate READ_CNT behind password | Deletion of count; replay; confidentiality |
| **ECC originality signature (READ_SIG, cmd `3Ch`)** | 32 B ECDSA signature over the UID, secp128r1, NXP private key, programmed at production, immutable | Detection of **non-NXP silicon** (proves "genuine NXP die made this UID") when the reader bothers to verify with NXP's public key (AN11350) | Cloning to genuine-but-second-hand or legitimately-NXP-batch tags; human/owner authentication; NDEF copy |

### 4.2 Making a tag read-only — precise answer

**Yes, and irreversibly.** Procedure: (1) write desired NDEF; (2) OR CC byte 3 to `0Fh`; (3) set static lock bits for pages 3–15 (and their block-lock bits to freeze CC/4–9/10–15 locking); (4) set dynamic lock bits for pages 16–129; (5) optionally set CFGLCK. After step (3)/(4), no WRITE command — from any phone or reader, ever — can change those pages. There is no password or admin escape; lock bits are hardware one-way. `[DOCUMENTED]`

**Password protection does NOT prevent reading.** With default PROT=0b, a protected tag still returns NDEF/user bytes to any reader; it only blocks writes. With PROT=1b it also blocks reads, but then ordinary NDEF phone flows see errors rather than "locked" UX, and the protection still provides no cloning resistance (an attacker who captures one valid password...) — and PWD is only 32 bits, brute-forceable with a dedicated reader in principle; AUTHLIM turns brute force into permanent bricking instead. Per the datasheet's own remark (§8.8): *"password protection ... has to be intended as an easy and convenient way to prevent unauthorized memory accesses. If a higher level of protection is required, cryptographic methods can be implemented at application layer."* `[DOCUMENTED]`

**What password protection does NOT prevent (explicit list):** reading (PROT=0), byte-for-byte cloning, UID spoofing on magic chips, replay, relay, denial of service via AUTHLIM bricking, and any determined attacker with a Proxmark-class tool. It is an anti-tamper speed bump, not access control.

---

## 5. Cloning & security reality

### 5.1 What is achievable vs not (passive 13.56 MHz stickers, buyer's threat model)

| Capability | Feasible? | Notes |
|---|---|---|
| Copy NDEF bytes to a fresh writable tag | **Yes — trivially, <$5 of equipment** | Any NFC writer app does it; NDEF has no integrity binding to UID unless you put one in the payload and verify it in-app |
| Read everything on the tag (except PWD/PACK which return `00h`) | **Yes** | NTAG215 has no encrypted segments; only PWD/PACK are read-protected-at-hardware |
| Reproduce the 7-byte UID on non-genuine silicon | **Yes, with magic UID-changeable ICs** | Marketplace-grade; not from rewriting a genuine NTAG215 |
| Emulate an arbitrary 7-byte UID (incl. `04h` NXP-prefixed) | **Yes** — Proxmark3 / Chameleon / Flipper-class ISO14443-A emulators | T2T layer does anticollision with no auth |
| Emulate the tag from an **Android phone** (drop-in NTAG215 replacement) | **No** | HCE = ISO-DEP/APDU only, random UID per tap (§3); stock Android cannot be a Type 2 Tag |
| Emulate the tag from an **iPhone** | **No** | Core NFC has no card-emulation mode |
| Defeat a **genuine NTAG215's** UID immutability | **No** (publicly known) | UID pages are not addressable for write |
| Verify genuine NXP origin of a tag | **Yes, if the app implements READ_SIG verification** | secp128r1 ECDSA; 32-B signature; AN11350; requires raw command support (Android `NfcA.transceive` yes; iOS Core NFC raw T2T command support is `[UNCERTAIN]` and likely unavailable/fragile for NFCNDEFTag flows) |
| Per-tap unforgeable proof a *specific genuine tag* was presented | **No — not with NTAG215** | Would require NTAG 424 DNA-style AES-CMAC/SUN (below) |
| Stop a copier from byte-copying our registered payload onto their own sticker for **any** check we could run **client-side only** | **No** | The copy is indistinguishable in content; only a per-tag secret verified server-side can distinguish copies |

### 5.2 Does any practical, cheap anti-cloning exist for passive stickers?

**Yes — exactly one class: NXP NTAG 424 DNA (and 223/224) with SUN/SDM.** Mechanism `[DOCUMENTED, NXP NTAG 424 DNA product page & datasheet NT4H2421Gx; NFCTEC/industry secondary sources]`:

- AES-128 mutual authentication, ISO/IEC 14443-4 / NFC Forum Type 4.
- **SUN (Secure Unique NFC) / SDM**: each read generates a unique SUN message (a URL containing an encrypted/CMAC'd counter + UID), verified against AES-128 keys held by the verifier. A clone without the keys cannot mint valid SUN messages; replayed messages are detected via the monotonic counter.
- Requires: verifier-side AES-128 keys, and server-side (or vendor-SDK-side) SUN verification — practically designed for cloud-verified anti-counterfeit ("scan to verify") flows.
- Not purchased by us. Cost is meaningfully higher than NTAG215 (roughly 2–4× in single-tag pricing `[OBSERVED]`).

**Critical fit analysis for Flint (local-first, no account, no analytics, on-device only):**

1. Flint's tag is a **self-imposed friction device** (foqos-style: tap to start/stop a blocking session). The adversary is *the owner of the phone*, attacking their own habit tool.
2. Any verification key capable of checking SUN/CMAC must live either (a) on our server — we have none, by design; or (b) inside the app — where the same user who owns the phone can extract it (static analysis, Frida, or debugger) and then mint valid-looking SUN data locally. Client-side-only anti-clone is cryptographically unsound against the device's owner, regardless of chip.
3. Therefore **no anti-cloning technology — including NTAG 424 DNA — produces a meaningful security gain for this product** unless Flint adds a backend that verifies SUN server-side. That would contradict the local-first posture and is not what the brief asks for.
4. Cloning a Flint tag (sticking a copied ID on a second phone or a second location) is indistinguishable-from-legitimate in a local-first model and is also harmless to the product's purpose: the user is only deceiving their own friction tool.

**Honest conclusion: a genuine technical limitation justifies different hardware ONLY if Flint ever needs per-tap unforgeable authentication verified off-device (e.g., paid anti-counterfeit vouchers, physical-signed challenges, consumable one-shot tokens). For session start/stop friction, it does not.** Buying NTAG 424 DNA now would add cost and setup complexity (keys, provisioning, URL personalisation) for zero threat-model benefit.

The ECC originality signature is worth knowing about but likewise does not anti-clone: it lets a capable app reject non-NXP silicon, yet (a) copied *payloads* still verify as "a genuine NXP tag", because the copy lands on another genuine tag; (b) consumers' NDEF flows never run it; (c) iOS raw T2T command access is `[UNCERTAIN]`. It is an anti-counterfeit hook, not an anti-clone control.

---

## 6. Practical phone behavior

### 6.1 Read/write ranges

- **Datasheet ceiling:** "Operating distance up to 100 mm" — but only with strong field and large antenna geometries; not representative of a small sticker. `[DOCUMENTED, datasheet §2 Features]`
- **Real-world with a small adhesive sticker (this product class):** ~1–2 cm is typical; ~4 cm is the outer envelope in good conditions. `[OBSERVED]`
- **iPhone background tag reading** (iPhone XS/XR and later, iOS 13+): works screen-on, near-tap; Apple states the system blocks it while an NFC session is in progress, Apple Pay is in use, camera is in use, or airplane mode is enabled; older iPhones (7/8/X) do in-app reading only; Macworld quoted "within 1.6 inches (≈4 cm)" at the iOS 13 launch. `[DOCUMENTED (developer.apple.com background tag reading; corenfc docs) + OBSERVED (1.6-inch figure)]`
- **Android:** NFC usually at the phone's top third (vendor-dependent `[UNCERTAIN]`); taps at 1–4 cm typical; apps can use `NfcA`/`NDEF`/`Ndef` tech stacks with foreground/intent dispatch; raw `NfcA.transceive` works for custom commands (e.g., READ_SIG). `[DOCUMENTED (developer.android.com NFC docs)]`
- Read is **inductive/H-field** at 13.56 MHz — no line-of-sight, no light required; but the tag is passive and needs the phone's field to power/read it.

### 6.2 Placement / materials

- **Metal (and ferrite):** conductive surfaces generate eddy currents that reflect/absorb the 13.56 MHz field and detune the coil. Plain stickers on metal often drop to near-zero range. Fix: ferrite sheet backing, or purpose-made on-metal (ferrite-backed) tags. `[OBSERVED]`
- **Phone bodies:** aluminium frames and the wireless-charging/NFC coil placement matter; stickers on a **phone case** (the classic foqos pattern — plastic/leather/TPU) are fine; stickers directly on the metal phone back or over the NFC antenna path can be unreliable. `[OBSERVED]`
- **Batteries & carbon fiber:** Li-ion packs and carbon-fiber composites attenuate/detune as well; avoid sticking over either. `[OBSERVED]`
- **Water / human tissue:** 13.56 MHz is absorbed by water; hand-body between phone and tag reduces range; tap firmly. `[OBSERVED]`
- **Orientation:** coils are planar spiral; parallel planes align best; the exact angle tolerance is sticker-antenna dependent — test with our specific stickers. `[UNCERTAIN]`

### 6.3 Dual-tag collisions

- NTAG215 supports **true anticollision** (datasheet §1.5) — a *reader* can select one tag among several in field. That is a reader-side capability.
- **Phones do not reliably enumerate multiple tags.** Typical behavior: the phone locks onto the strongest/first tag per its polling order; two tags in the field yield missed, partial, or wrong-tag reads. `[OBSERVED]`
- **Design rule: one NFC sticker per physical spot.** Never sandwich two NFC tags (e.g., a payment card and a sticker) back-to-back; expect flakiness.
- If multiple Flint stickers could be in one place (e.g., key + wallet), treat it as a UX bug, not a security model.

### 6.4 Verifying our physical batch (recommended lab check)

The packaging string "BQBIQT - BQ-215QBK... - 50" cannot be mapped to a vendor from public sources I could reach; authenticity is `[UNCERTAIN]`. Cheap verification for a sample of the 50-pack:

1. Scan with NFC Tools / TagInfo (Android or iOS).
2. Check ATQA = `00 44`, SAK = `00` (Type 2 Tag, not ISO-DEP).
3. Issue **GET_VERSION** (`60h`): expect vendor `04` (NXP), product `04` (NTAG), subtype `02` (50 pF), version `01.00`, **storage size `11h`** (= 504 B), protocol `03` (ISO/IEC 14443-3). Any other response ⇒ not a genuine NTAG215 (or reprogrammed clone). `[DOCUMENTED, Table 28]`
4. Check delivery CC = `E1 10 3E 00` and page 4 = `03 00 FE 00`.
5. Optionally **READ_SIG** (`3C 00`) and verify with NXP's published public key per AN11350 if we ever need silicon authenticity (not required for v1 friction).

---

## 7. Recommended payload size budget (opaque registration identifier + optional URL)

**Non-negotiable content rule:** the tag must carry **no secrets**. Treat everything on it as world-readable. The "identifier" is a bearer label into the app's local registry, not a key.

**Recommended design (per tag):**

| Element | Encoding | Size on wire (in NDEF) |
|---|---|---|
| NDEF TLV header + terminator | `03 2C … FE` | 5 B |
| URI record header (well-known `U`) | flags `D1` (MB|ME|SR|TNF=1), type len `01`, payload len, type `U` | 5 B + payload |
| URI identifier prefix | e.g. `04h` (`https://`, NFC Forum RTD_URI) `[DOCUMENTED, RTD_URI]` | 1 B |
| HTTPS URL with embedded opaque id | `https://<host>/n/<id>` where `<id>` = 128-bit random, base64url (22 chars) or UUID string (36 chars) | ≈ 30 + 22…36 ≈ 52–66 B |
| **Total message** | | **≈ 63–77 bytes** |

Budget headroom: **< 80 of ~490 available bytes used (< 17%).** Even a chatty variant (URL + Text record with a short label + Flint-specific record) stays under ~150 B. `[CALCULATED]`

**Is ~504 B sufficient? Emphatically yes — with >6× headroom**, and still sufficient even if we restrict ourselves to the CC-declared 496-byte NDEF area and to the NTAG213-class 137-byte NDEF ceiling. A 128-bit random identifier (16 B raw / 22 B base64url) is the right size: unguessable for practical purposes, tiny, URL-safe, and collision-free at any plausible tag count. Do **not** use UID as the identifier even though the chip exposes it — it buys nothing (§3), breaks if a sticker is ever replaced, and leaks a stable per-physical-object value into URLs.

**Binding model:** tag stores only the opaque id; the app (local-first) keeps the id↔profile binding in its own store. Registration flow = read tag, mint random id, write it, done.

**Practical encoding recommendation:** single URI record, `https://` prefix code, short path. Avoid vCard/multi-record payloads; avoid putting PII on the sticker; avoid URL-encoding mistakes by keeping the id base64url.

**Write-once vs rewritable:** leave the tag **rewritable** during provisioning; optionally freeze read-only later with §4.2 only once the product decision is made — remember read-only is **irreversible**, which fights with tag-reuse/returns/RMA and with future changes to the id scheme. Password-protecting (PROT=0, AUTH0=0x04, AUTHLIM=001b or disabled) is a softer guard if we want anti-accidental-rewrite without bricking risk.

---

## 8. Explicit hardware recommendation

### **KEEP the NTAG215 stickers. Do not switch. Do not buy NTAG 424 DNA (yet).**

Justification, against the brief's own decision rule ("only recommend new hardware if genuinely justified"):

1. **Capacity:** NTAG215's ~490 B usable NDEF ceiling vs our < 80 B need — switching to anything bigger solves a problem we don't have.
2. **Threat model:** Flint is a local-first friction tool. There is no backend to verify cryptograms, and on-device keys are extractable by the very user the tool is frictioning. No passive-sticker anti-clone exists that helps here (§5.2).
3. **The only honest upgrade, NTAG 424 DNA + SUN/CMAC, requires a verification server to mean anything** — against product posture and brief; it would also fail against app-key extraction. It is justified solely by a future requirement for *server-verified per-tap authenticity* (anti-counterfeit vouchers, consumable one-shot tags, signed challenges). None of those is in the current plan.
4. **UID-level "security" is not real security** on any of these chips; paying more for 7-byte ROM won't change that.
5. **Practicalities:** stickers already purchased, form factor fits the friction-tag use case, 100k write endurance / 10-year retention exceed any plausible use; NTAG213 would *also* suffice capacity-wise but is a pointless downgrade.
6. **Action items instead of new hardware:** (a) lab-verify one sticker via GET_VERSION (§6.4) to confirm genuine NTAG215 silicon; (b) keep tag contents secret-free (§7); (c) decide separately whether production tags ship write-protected (read-only lock is irreversible — default: stay rewritable or PROT=0 password); (d) document that tag loss/copy is an accepted non-threat for v1.

If Flint later ships a **server-verified** feature (account sync, consumables, attendance/vouchers), re-open this decision and evaluate NTAG 424 DNA then.

---

## 9. Open questions

1. **Sticker identity/authenticity** — what is the exact IC in the delivered batch (GET_VERSION check pending)? Is the "BQ-215QBK" string a vendor's genuine NTAG215 or an NTAG213/magic-UID relabeled part? (Affects lock-bit behavior, NDEF capacity, and any future originality-check plans.)
2. **Sticker antenna & case compatibility** — dimensions, coil geometry, and read reliability through intended placement (phone case vs laptop lid vs book) and on metal/glass; requires physical testing, not datasheet prediction.
3. **iOS raw T2T command access** — can a Core NFC app issue READ_SIG / GET_VERSION on current iOS for authenticity checks, or is NDEF-only access enforced? (Affects whether §5's originality hook is usable on iPhone at all. Marked `[UNCERTAIN]`; needs a device spike.)
4. **Production locking policy** — ship tags rewritable (default), password PROT=0 (soft), or full read-only lock (irreversible)? Product decision with return/exchange implications.
5. **Registration identifier scheme** — host for the `/n/<id>` URL (or custom scheme like `flint://n/<id>`?); whether the id is 128-bit base64url, UUID, or shorter; collision/privacy review of putting the id in a URL that may surface in browser history.
6. **Replacement/returns flow** — what happens when a sticker dies (lost, damaged, peeled)? Re-registration invalidates nothing unless ids are single-use; confirm intended UX.
7. **Dual-tag environments** — wallet/phone case co-location with other NFC items; measure failure rates before shipping.
8. **NFC counter use** — do we want READ_CNT-style tap counting for UX (e.g., "times unblocked")? It is per-tag (not per-user), strictly monotonic (24-bit; does not reset), and can be password-gated; the MIRROR feature could auto-embed the counter or UID ASCII into the NDEF on each read. Needs a product decision.
9. **Packaging label parsing** — "BQBIQT - BQ-215QBK... - 50": confirm "50" = pack quantity and that the co-milled stock is fresh (EEPROM data retention clock starts at manufacture).
10. **NDEF version corner** — whether any target readers choke on our CC byte 2 (`3E`) or require exact `0xFE` terminator placement; test against iOS NDEF reader, Android NdefReader, and Chrome/Web NFC if relevant.

---

## 10. Sources

1. NXP Semiconductors — *NTAG213/215/216 NFC Forum Type 2 Tag compliant IC with 144/504/888 bytes user memory*, Rev. 3.2, 2 June 2015, Doc 265332. NXP URL: https://www.nxp.com/docs/en/data-sheet/NTAG213_215_216.pdf (returns 404 to scripted fetchers; content verified via faithful full-text copy: https://resources.mrchip.cn/storage/pdf/20221115/536cc1df84377a179e687c052517567f.pdf ). Sections used: §1.4–1.5, §2.1 (EEPROM), §8.1 (block description), §8.5.1–8.5.7 (memory org, UID, locks, CC, delivery content, config pages), §8.6 (NFC counter), §8.8 (password protection), §8.9 (originality signature), §9.4 (ATQA/SAK), §10.1/§10.8 (GET_VERSION, READ_SIG), Table 4 (CC/MLEN), Table 6 (delivery content NTAG215), Table 8–11 (config/ACCESS/AUTH0), Table 28 (GET_VERSION response). `[DOCUMENTED]`
2. NFC Forum — *Tag Type 2 Operation Technical Specification* v1.1 (31.05.2011); *NFC Data Exchange Format (NDEF)* v1.0 (24.07.2006); *RTD URI / RTD Text* specs. Referenced as Ref. 2 and Ref. 3 in the datasheet; normative text not freely redistributable. https://nfc-forum.org (specifications portal). `[DOCUMENTED — referenced via datasheet; TLV framing/0x03/0xFE/CC semantics]`
3. ISO/IEC 14443-3:2018 — *Cards and security devices for personal identification — Contactless proximity objects — Part 3: Initialization and anticollision.* https://www.iso.org/standard/73598.html — anticollision, cascade levels, CT/BCC, UID broadcast pre-auth. Note: NTAG215 does **not** implement ISO/IEC 14443-4 (no ISO-DEP, no RATS/ATS; SAK=0x00). `[DOCUMENTED]`
4. NXP — *AN11350: NTAG21x Originality Signature Validation* (ECC/secp128r1 originality check procedure). http://www.nxp.com (document number 2604**1; cited as Ref. 5 in datasheet). `[DOCUMENTED — existence and purpose; content not re-verified]`
5. NXP — *AN11456: NTAG215/216(F)/NTAG I2C Using the dynamic lock bits to lock the tag* (mandatory reading before writing page 0x82 from real NFC devices). Referenced as Ref. 9 in the datasheet. `[DOCUMENTED — existence; required before any dynamic-lock write]`
6. Android Developers — *Host-based card emulation overview*. https://developer.android.com/develop/connectivity/nfc/hce — HCE = ISO-DEP/APDU/AID routing only; HCE devices present random UIDs; not T2T. `[DOCUMENTED]`
7. Android Developers — *NfcA*, *Ndef*, *NfcAdapter* API references. https://developer.android.com/reference/android/nfc/tech/NfcA — raw transceive capability on Nfc-A (Android 4.4+). `[DOCUMENTED]`
8. Apple Developer — *Core NFC*; *Adding Support for Background Tag Reading* (iPhone XS/XR+, iOS 13+, screen-on; blocked by airplane mode / camera in use / Apple Pay / active Core NFC session); *NFCNDEFTag* (NDEF read/write, no card emulation). https://developer.apple.com/documentation/corenfc — and public coverage of iPhone 7/8/X (in-app Core NFC only) vs XS+ background reading: https://www.macworld.com/article/231911/what-apples-background-tag-reading-nfc-update-means-for-you-and-businesses.html `[DOCUMENTED + OBSERVED]`
9. NXP — *NTAG 424 DNA* product page and *NT4H2421Gx* datasheet (AES-128, SUN/SDM, CMAC, Tap counter) — the only passive-sticker anti-clone class. https://www.nxp.com (NTAG424DNA), datasheet file NT4H2421Gx.pdf. Secondary explainers: NFCTEC SUN/SDM overview https://www.nfctec.com/en/blog/ntag424-dna-sun-url-authentication-example `[DOCUMENTED + OBSERVED secondary]`
10. NDEF capacity reporting (secondary, for the 492-vs-493 figure): nfcbuilder.com NTAG capacity calculator ("NTAG215: 496-byte data area, up to 492 bytes of NDEF message"); duomy.com ("493 bytes"); proudtek.com ("CC declares 496 and 872 for NTAG215/216, per datasheet §8.5.4 Table 4"). `[OBSERVED — secondary vendor sources; arithmetic in §2.3 is CALCULATED]`
11. Metal/ferrite behaviour: nfcbuilder / xakmag ferrite sheet guide / clrfid anti-metal NFC (eddy-current detuning; ferrite backing as remedy). `[OBSERVED]`

**Tooling caveats:** live web search was unavailable (HTTP 402); DuckDuckGo partially rate-limited; NXP datasheet URL 404s to non-browser agents (content taken from a faithful mirror). Any fact marked `[UNCERTAIN]` in this document must be verified by physical testing before it influences a product decision.
