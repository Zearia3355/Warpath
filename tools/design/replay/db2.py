"""Just enough WDC3-WDC5 to read rows of integers: yields (id, [fields], relation)."""
import struct


def rows(raw):
    magic = raw[:4]
    assert magic in (b"WDC3", b"WDC4", b"WDC5"), magic
    o = 4 + (132 if magic == b"WDC5" else 0)
    (nrec, nfield, rsize, ssize, thash, lhash, idmin, idmax, locale, flags, idindex, total, bpoff, lookups,
     fsize, csize, psize, nsec) = struct.unpack_from("<9I2H7I", raw, o)
    o += 4 * 9 + 4 + 4 * 7
    secs = [struct.unpack_from("<Q8I", raw, o + 40 * i) for i in range(nsec)]
    o += 40 * nsec
    fields = [struct.unpack_from("<hH", raw, o + 4 * i) for i in range(total)]
    o += 4 * total
    store = [struct.unpack_from("<HHIIIII", raw, o + 24 * i) for i in range(fsize // 24)]
    o += fsize
    pallet, common = [], []
    for s in store:
        if s[3] in (3, 4):
            pallet.append(struct.unpack_from("<%dI" % (s[2] // 4), raw, o))
            o += s[2]
        else:
            pallet.append(None)
    for s in store:
        if s[3] == 2:
            common.append(dict(struct.unpack_from("<II", raw, o + 8 * i) for i in range(s[2] // 8)))
            o += s[2]
        else:
            common.append(None)
    for key, off, n, strs, oend, idsize, relsize, omap, copies in secs:
        if flags & 1:
            return
        p = off + n * rsize + strs
        ids = struct.unpack_from("<%dI" % (idsize // 4), raw, p) if idsize else None
        p += idsize
        copy = [struct.unpack_from("<II", raw, p + 8 * i) for i in range(copies)]
        p += 8 * copies + 12 * 0 + 6 * omap
        rel = {}
        if relsize:
            m = struct.unpack_from("<3I", raw, p)[0]
            rel = {i: v for v, i in (struct.unpack_from("<II", raw, p + 12 + 8 * k) for k in range(m))}
        if key and not any(raw[off:off + min(n * rsize, 64)]):
            continue
        out = {}
        for r in range(n):
            rec = int.from_bytes(raw[off + r * rsize:off + (r + 1) * rsize], "little")
            rid, vals = ids[r] if ids else None, []
            for f, s in enumerate(store):
                at, bits, _, kind, x, y, z = s
                got = rec >> at & ((1 << bits) - 1)
                if kind == 0:
                    size = 32 - fields[f][0]
                    if bits > size > 0:
                        got = [got >> (size * k) & ((1 << size) - 1) for k in range(bits // size)]
                elif kind == 2:
                    got = None
                elif kind == 3:
                    got = pallet[f][got]
                elif kind == 4:
                    got = list(pallet[f][got * z:(got + 1) * z])
                elif kind == 5 and got >> (bits - 1):
                    got -= 1 << bits
                vals.append(got)
            if rid is None:
                rid = vals[idindex]
            for f, s in enumerate(store):
                if s[3] == 2:
                    vals[f] = common[f].get(rid, s[4])
            out[rid] = vals
            yield rid, vals, rel.get(r)
        for new, old in copy:
            if old in out:
                yield new, out[old], None
