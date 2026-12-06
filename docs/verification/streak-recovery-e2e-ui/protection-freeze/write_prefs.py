#!/usr/bin/env python3
"""Minimal Preferences DataStore protobuf writer for block_rules_v1 seed."""
from __future__ import annotations

import struct
import sys
from pathlib import Path


def _varint(n: int) -> bytes:
    out = bytearray()
    while n > 0x7F:
        out.append((n & 0x7F) | 0x80)
        n >>= 7
    out.append(n & 0x7F)
    return bytes(out)


def _key(field: int, wire: int) -> bytes:
    return _varint((field << 3) | wire)


def _len_delim(field: int, payload: bytes) -> bytes:
    return _key(field, 2) + _varint(len(payload)) + payload


def _string_value(s: str) -> bytes:
    # preferences.proto Value { string string = 5; }
    raw = s.encode("utf-8")
    return _len_delim(5, raw)


def _map_entry(name: str, value_msg: bytes) -> bytes:
    # PreferenceMap.preferences entry: key=1 string, value=2 Value
    entry = _len_delim(1, name.encode("utf-8")) + _len_delim(2, value_msg)
    return _len_delim(1, entry)


def build_prefs(rules_encoded: str) -> bytes:
    return _map_entry("block_rules_v1", _string_value(rules_encoded))


def main() -> int:
    # id|name|enabled|breakLevel|allowListMode|apps|domains|days|start|end|expiresAt
    rule = "reco|Reco|true|EASY|false|com.android.chrome~Chrome|||-1|-1|-1"
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "flint_preferences.preferences_pb")
    out.write_bytes(build_prefs(rule))
    print(f"wrote {out} ({out.stat().st_size} bytes) rule={rule}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
