#!/usr/bin/env python3
"""Apply vbios/patch-1f9d.json to YOUR OWN dump of the GTX 1650 Mobile VBIOS.

usage: python apply_patch.py your-dump.rom patched.rom

Refuses to run unless the input SHA-256 matches the spec and every old byte
matches. Verifies the output SHA-256 afterwards. Never flash the output: the
GPU rejects it (the VBIOS signature is checked). Load it with the driver
override loader instead (see the README).
"""
import hashlib
import json
import pathlib
import sys


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    spec = json.loads((pathlib.Path(__file__).parent / "patch-1f9d.json").read_text(encoding="utf-8-sig"))
    rom = bytearray(pathlib.Path(sys.argv[1]).read_bytes())

    if len(rom) != spec["input_size"] or sha256(rom) != spec["input_sha256"]:
        print("STOP: input is not the expected VBIOS (size/SHA-256 mismatch).")
        print("  expected", spec["input_sha256"])
        print("  got     ", sha256(rom))
        return 1

    for p in spec["patches"]:
        off = int(p["offset"], 16)
        old = bytes.fromhex(p["old"])
        new = bytes.fromhex(p["new"])
        if bytes(rom[off:off + len(old)]) != old:
            print(f"STOP: bytes at {p['offset']} are not {p['old']}")
            return 1
        rom[off:off + len(new)] = new

    if sha256(rom) != spec["output_sha256"]:
        print("STOP: output SHA-256 does not match the spec; not writing.")
        return 1

    pathlib.Path(sys.argv[2]).write_bytes(rom)
    print("wrote", sys.argv[2], sha256(rom))
    return 0


if __name__ == "__main__":
    sys.exit(main())
