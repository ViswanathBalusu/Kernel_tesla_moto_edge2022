#!/usr/bin/env python3
"""Check that a built kernel still fits the phone's stock modules.

The kernel refuses a module when the checksum of any symbol it uses differs from
the one it was built with. Most drivers of this phone are such modules, so one
difference can mean no display, no storage or no boot.

    check_abi.py <Module.symvers> --stock-abi abi_gki_aarch64.xml --modules stock_module_symbols.txt
"""
import argparse
import re
import sys


def symvers(path):
    out = {}
    for line in open(path):
        f = line.rstrip("\n").split("\t")
        if len(f) >= 3:
            out[f[1]] = (int(f[0], 16), f[2])
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("symvers")
    ap.add_argument("--stock-abi", required=True)
    ap.add_argument("--modules", required=True)
    a = ap.parse_args()
    ours = symvers(a.symvers)
    bad = []

    n = 0
    for line in open(a.modules):
        crc, sym, users, first, *opt = line.split()
        n += 1
        if sym not in ours:
            if opt:
                print(f"  {sym}: absent, optional for {first}")
                continue
            bad.append(f"{sym}: missing, needed by {users} stock module(s), e.g. {first}")
        elif ours[sym][0] != int(crc, 16):
            bad.append(f"{sym}: {ours[sym][0]:#010x} but {users} stock module(s) expect {crc}, e.g. {first}")
        elif ours[sym][1] != "vmlinux":
            bad.append(f"{sym}: is in module {ours[sym][1]}, which the phone does not have")
    print(f"stock modules: {n} kernel symbols checked")
    if n < 1000:
        bad.append("the list of stock module symbols is incomplete")

    n = 0
    for tag in re.findall(r"<elf-symbol\b[^>]*>", open(a.stock_abi).read()):
        sym, crc = re.search(r"\bname='([^']+)'", tag), re.search(r"\bcrc='(0x[0-9a-f]+)'", tag)
        if not (sym and crc):
            continue
        n += 1
        sym = sym[1]
        if sym not in ours:
            bad.append(f"{sym}: missing, in Google's ABI list")
        elif ours[sym][0] != int(crc[1], 16):
            bad.append(f"{sym}: {ours[sym][0]:#010x}, Google's ABI list has {crc[1]}")
    print(f"Google's ABI list: {n} symbols checked")
    if n < 1000:
        bad.append("Google's ABI list could not be read")

    for b in bad[:50]:
        print("  " + b)
    if bad:
        sys.exit(f"FAILED: {len(bad)} problem(s); stock modules may not load")
    print("OK: every symbol matches")


if __name__ == "__main__":
    main()
