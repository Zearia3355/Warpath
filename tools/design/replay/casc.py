"""Minimal read-only reader for a locally installed WoW client's CASC storage."""
import glob
import os
import struct
import zlib

BASE = os.environ.get("WOW_DIR", "C:/Program Files (x86)/World of Warcraft")


def rot(x, k):
    return ((x << k) | (x >> (32 - k))) & 0xFFFFFFFF


def jenkins(path):
    """lookup3 hashlittle2 of the upper-case, backslashed path -> (c << 32) | b"""
    s = path.replace("/", "\\").upper().encode()
    n = len(s)
    a = b = c = (0xDEADBEEF + n) & 0xFFFFFFFF
    if n == 0:
        return (c << 32) | b
    s += b"\0" * ((12 - n % 12) % 12)
    w = struct.unpack("<%dI" % (len(s) // 4), s)
    M = 0xFFFFFFFF
    i = 0
    while i < len(w) - 3:
        a, b, c = (a + w[i]) & M, (b + w[i + 1]) & M, (c + w[i + 2]) & M
        a = (a - c) & M; a ^= rot(c, 4); c = (c + b) & M
        b = (b - a) & M; b ^= rot(a, 6); a = (a + c) & M
        c = (c - b) & M; c ^= rot(b, 8); b = (b + a) & M
        a = (a - c) & M; a ^= rot(c, 16); c = (c + b) & M
        b = (b - a) & M; b ^= rot(a, 19); a = (a + c) & M
        c = (c - b) & M; c ^= rot(b, 4); b = (b + a) & M
        i += 3
    a, b, c = (a + w[i]) & M, (b + w[i + 1]) & M, (c + w[i + 2]) & M
    c ^= b; c = (c - rot(b, 14)) & M
    a ^= c; a = (a - rot(c, 11)) & M
    b ^= a; b = (b - rot(a, 25)) & M
    c ^= b; c = (c - rot(b, 16)) & M
    a ^= c; a = (a - rot(c, 4)) & M
    b ^= a; b = (b - rot(a, 14)) & M
    c ^= b; c = (c - rot(b, 24)) & M
    return (c << 32) | b


class Casc:
    def __init__(self, product="wowf"):
        rows = open(BASE + "/.build.info", encoding="utf-8").read().splitlines()
        head = [h.split("!")[0] for h in rows[0].split("|")]
        info = next(d for d in (dict(zip(head, r.split("|"))) for r in rows[1:]) if d["Product"] == product)
        self.version = info["Version"]
        key = info["Build Key"]
        self.cfg = {}
        for line in open(f"{BASE}/Data/config/{key[:2]}/{key[2:4]}/{key}", encoding="utf-8"):
            if " = " in line:
                k, v = line.rstrip("\n").split(" = ", 1)
                self.cfg[k] = v.split()
        self.index = {}
        newest = {}
        for f in glob.glob(BASE + "/Data/data/*.idx"):
            n = os.path.basename(f)
            if n[:2] not in newest or n > os.path.basename(newest[n[:2]]):
                newest[n[:2]] = f
        for f in newest.values():
            raw = open(f, "rb").read()
            size = struct.unpack_from("<I", raw, 0x20)[0]
            for o in range(0x28, 0x28 + size - 17, 18):
                ekey = raw[o:o + 9]
                hi = int.from_bytes(raw[o + 9:o + 14], "big")
                self.index.setdefault(ekey, (hi >> 30, hi & 0x3FFFFFFF, struct.unpack_from("<I", raw, o + 14)[0]))
        self.ckeys = self.encoding(self.read_ekey(bytes.fromhex(self.cfg["encoding"][1])))
        self.names, self.ids = {}, {}
        self.root(self.read_ckey(bytes.fromhex(self.cfg["root"][0])))

    def read_ekey(self, ekey):
        at = self.index.get(ekey[:9])
        if not at:
            return None
        with open(f"{BASE}/Data/data/data.{at[0]:03d}", "rb") as fh:
            fh.seek(at[1])
            return self.blte(fh.read(at[2])[30:])

    @staticmethod
    def blte(raw):
        assert raw[:4] == b"BLTE", raw[:8]
        hsize = struct.unpack(">I", raw[4:8])[0]
        if hsize:
            n = int.from_bytes(raw[9:12], "big")
            sizes = [struct.unpack_from(">I", raw, 12 + i * 24)[0] for i in range(n)]
            full = [struct.unpack_from(">I", raw, 16 + i * 24)[0] for i in range(n)]
            at = hsize
        else:
            sizes, full, at = [len(raw) - 8], [0], 8
        out = []
        for s, whole in zip(sizes, full):
            chunk = raw[at:at + s]
            at += s
            if chunk[:1] == b"N":
                out.append(chunk[1:])
            elif chunk[:1] == b"Z":
                out.append(zlib.decompress(chunk[1:]))
            else:
                out.append(bytes(whole))      # encrypted: left empty
        return b"".join(out)

    @staticmethod
    def encoding(raw):
        assert raw[:2] == b"EN"
        ck, ek = raw[3], raw[4]
        page = struct.unpack(">H", raw[5:7])[0] * 1024
        count = struct.unpack(">I", raw[9:13])[0]
        espec = struct.unpack(">I", raw[18:22])[0]
        start = 22 + espec + count * 32
        out = {}
        for p in range(count):
            o = start + p * page
            end = o + page
            while o < end and raw[o]:
                n = raw[o]
                out[raw[o + 6:o + 6 + ck]] = raw[o + 6 + ck:o + 6 + ck + ek]
                o += 6 + ck + ek * n
        return out

    def root(self, raw):
        o, version = 0, 0
        if raw[:4] == b"TSFM":
            head, version = struct.unpack_from("<II", raw, 4)
            if head not in (0x18, 0x1C, 0x20):
                head, version = 12, 0
            o = head
        while o < len(raw):
            if version >= 2:
                n, locale, f1, f2, f3 = struct.unpack_from("<IIIIB", raw, o)
                o += 17
                flags = f1 | f2 | (f3 << 17)
            else:
                n, flags, locale = struct.unpack_from("<III", raw, o)
                o += 12
            deltas = struct.unpack_from("<%di" % n, raw, o)
            o += 4 * n
            keys = o
            o += 16 * n
            hashed = not flags & 0x10000000
            hashes = struct.unpack_from("<%dQ" % n, raw, o) if hashed else None
            if hashed:
                o += 8 * n
            if not locale & 0x2 and locale != 0xFFFFFFFF:      # enUS
                continue
            fid = -1
            for i, d in enumerate(deltas):
                fid += d + 1
                ckey = raw[keys + 16 * i:keys + 16 * i + 16]
                self.ids.setdefault(fid, ckey)
                if hashes:
                    self.names.setdefault(hashes[i], fid)

    def read_ckey(self, ckey):
        e = self.ckeys.get(ckey)
        return self.read_ekey(e) if e else None

    def id_of(self, path):
        h = jenkins(path)
        return self.names.get(h) or self.names.get(((h & 0xFFFFFFFF) << 32) | (h >> 32))

    def get(self, what):
        fid = what if isinstance(what, int) else self.id_of(what)
        return self.read_ckey(self.ids[fid]) if fid in self.ids else None
