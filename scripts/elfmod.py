"""Read what a kernel module (.ko, arm64) needs and offers."""
import struct


def _sections(d):
    assert d[:6] == b"\x7fELF\x02\x01", "not a 64-bit little-endian ELF file"
    shoff, = struct.unpack_from("<Q", d, 40)
    n, strndx = struct.unpack_from("<HH", d, 60)
    s = [struct.unpack_from("<IIQQQQIIQQ", d, shoff + 64 * i) for i in range(n)]
    names = s[strndx][4]
    return [(d[names + x[0]:d.index(b"\0", names + x[0])].decode(), x) for x in s]


def needs(d):
    """{symbol: CRC} the module was built against (its __versions section)."""
    out = {}
    for name, s in _sections(d):
        if name == "__versions":
            for o in range(s[4], s[4] + s[5], 64):
                crc, = struct.unpack_from("<Q", d, o)
                out[d[o + 8:o + 64].split(b"\0", 1)[0].decode()] = crc & 0xFFFFFFFF
    return out


def offers(d):
    """Symbols the module exports itself."""
    sec, out = _sections(d), set()
    for _, s in sec:
        if s[1] != 2:  # SHT_SYMTAB
            continue
        strtab = sec[s[6]][1][4]
        for o in range(s[4], s[4] + s[5], 24):
            a = strtab + struct.unpack_from("<I", d, o)[0]
            n = d[a:d.index(b"\0", a)]
            if n.startswith(b"__ksymtab_"):
                out.add(n[10:].decode())
    return out
