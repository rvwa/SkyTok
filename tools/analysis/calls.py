# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# calls.py <binary> <start hex> <stop hex>: selector stubs / imports called in a code range, thunks followed
import sys, mmap, struct, collections
path, a0, a1 = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3], 16)
f = open(path, 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]; u64 = lambda o: struct.unpack_from('<Q', m, o)[0]
segs, secs, o = [], {}, 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        segs.append(struct.unpack_from('<QQQ', m, o + 24))
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; secs[m[q:q+16].rstrip(b'\0').decode()] = struct.unpack_from('<QQI', m, q + 32)
    o += sz
off = lambda va: next((fo + va - a for a, s, fo in segs if a <= va < a + s), None)
def cstr(va):
    a = off(va); return m[a:m.find(b'\0', a)].decode('utf8', 'replace') if a is not None else '?'
def imm26(w, pc):
    v = w & 0x3FFFFFF; v -= (v & 0x2000000) << 1; return pc + v * 4
def adrp(w, pc):
    v = ((w >> 5) & 0x7FFFF) << 2 | (w >> 29) & 3; v -= (v & 0x100000) << 1; return (pc & ~0xFFF) + (v << 12)
sa, ss, sf = secs['__objc_stubs']
def name(t, d=0):
    o = off(t)
    if o is None or d > 14: return None
    for k in range(6):
        w = u32(o + k * 4); pc = t + k * 4
        if (w >> 24) & 0x9F == 0x90:
            for j in range(k + 1, k + 4):
                x = u32(o + j * 4)
                if x >> 22 == 0x3E5 and (x >> 5) & 31 == w & 31 and x & 31 == 1:
                    r = off(adrp(w, pc) + ((x >> 10) & 0xFFF) * 8)
                    if r is not None: return cstr(u64(r) & 0xFFFFFFFFF)
        if w >> 26 == 5: return name(imm26(w, pc), d + 1)
        if w >> 26 == 0x25 or w == 0xd65f03c0: break
    return None
seen = collections.OrderedDict()
for pc in range(a0, a1, 4):
    w = u32(off(pc))
    if w >> 26 in (0x25, 5):
        n = name(imm26(w, pc))
        if n: seen.setdefault(n, []).append(hex(pc))
for n, p in seen.items(): print(len(p), n, ' '.join(p[:4]))
