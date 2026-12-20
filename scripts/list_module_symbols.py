#!/usr/bin/env python3
"""List the kernel symbols, with checksums, that a firmware's modules need.

    list_module_symbols.py <folder with .ko files>... > data/stock_module_symbols.txt

Symbols that another of these modules provides are left out: the kernel does
not supply those.
"""
import pathlib
import sys

from elfmod import needs, offers

files = sorted(p for d in sys.argv[1:] for p in pathlib.Path(d).rglob("*.ko"))
if not files:
    sys.exit(__doc__)
need, own = {}, set()
for p in files:
    d = p.read_bytes()
    own |= offers(d)
    for sym, crc in needs(d).items():
        need.setdefault(sym, {}).setdefault(crc, set()).add(p.name)
for sym in sorted(need):
    if sym in own:
        continue
    for crc, users in sorted(need[sym].items()):
        print(f"0x{crc:08x} {sym} {len(users)} {sorted(users)[0]}")
print(f"{len(files)} module files", file=sys.stderr)
