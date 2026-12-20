#!/usr/bin/env python3
"""Put a new kernel into the phone's stock boot.img.

    pack_boot.py <stock boot.img> <Image.gz> <new boot.img> --avbtool <avbtool>

Everything except the kernel is copied from the stock image: ramdisk, OS version
and patch level, and the verified boot properties.
"""
import argparse
import re
import struct
import subprocess
import sys

PAGE = 4096


def up(n):
    return (n + PAGE - 1) // PAGE * PAGE


def main():
    ap = argparse.ArgumentParser()
    for x in ("stock", "kernel", "out"):
        ap.add_argument(x)
    ap.add_argument("--avbtool", required=True)
    a = ap.parse_args()
    s, k = open(a.stock, "rb").read(), open(a.kernel, "rb").read()
    if s[:8] != b"ANDROID!" or struct.unpack_from("<I", s, 40)[0] != 4:
        sys.exit("the stock image is not a version 4 boot image")
    if k[:2] != b"\x1f\x8b":
        sys.exit("the kernel must be compressed with gzip, like stock")
    ks, rs = struct.unpack_from("<II", s, 8)
    sig, = struct.unpack_from("<I", s, 1580)
    info = subprocess.run([a.avbtool, "info_image", "--image", a.stock], check=True, capture_output=True, text=True).stdout
    content = int(re.search(r"Original image size:\s+(\d+)", info)[1])
    salt = re.search(r"Salt:\s+([0-9a-f]+)", info)[1]
    props = re.findall(r"Prop: (\S+) -> '([^']*)'", info)

    img = bytearray(s[:PAGE])
    struct.pack_into("<I", img, 8, len(k))
    img += k + bytes(up(len(k)) - len(k))
    r = PAGE + up(ks)
    img += s[r:r + up(rs)]
    img += s[r + up(rs):r + up(rs) + up(sig)]
    # The bootloader refuses to flash an image with less content than stock.
    img += bytes(max(0, content - len(img)))
    open(a.out, "wb").write(img)
    cmd = [a.avbtool, "add_hash_footer", "--image", a.out, "--partition_name", "boot", "--partition_size", str(len(s)),
           "--algorithm", "NONE", "--salt", salt]
    for key, value in props:
        cmd += ["--prop", f"{key}:{value}"]
    subprocess.run(cmd, check=True)
    print(f"kernel {ks} -> {len(k)} bytes, content {content} -> {len(img)} bytes")


if __name__ == "__main__":
    main()
