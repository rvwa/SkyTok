# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: imports.py <binary> <start hex> <stop hex>: the calls of a range with the names of imported functions behind the stubs
import sys, mmap, struct
f = open(sys.argv[1], 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]; u64 = lambda o: struct.unpack_from('<Q', m, o)[0]
segs, secs, fix, o = [], [], None, 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        segs.append(struct.unpack_from('<QQQ', m, o + 24))
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; secs.append((m[q:q+16].rstrip(b'\0').decode(),) + struct.unpack_from('<QQ', m, q + 32))
    if c == 0x80000034: fix = u32(o + 8)
    o += sz
off = lambda va: next((x + va - a for a, s, x in segs if a <= va < a + s), None)
sec = lambda va: next((n for n, a, s in secs if a <= va < a + s), '?')
ver, starts, imps, syms, n, fmt = struct.unpack_from('<6I', m, fix)
def name(i):
    if i >= n: return '?%d' % i
    if fmt == 1: k = u32(fix + imps + 4 * i) >> 9
    elif fmt == 2: k = u32(fix + imps + 8 * i) >> 9
    else: k = u64(fix + imps + 16 * i) >> 32
    a = fix + syms + k; return m[a:m.find(b'\0', a)].decode('utf8', 'replace')
def slot(va, d=0):
    pg = {}
    for k in range(4):
        w = u32(off(va + 4 * k))
        if w & 0x9F000000 == 0x90000000:
            v = ((w >> 5) & 0x7FFFF) << 2 | (w >> 29) & 3; v -= (v & 0x100000) << 1; pg[w & 31] = ((va + 4 * k) & ~0xFFF) + (v << 12)
        elif w & 0xFFC00000 == 0xF9400000 and (w >> 5) & 31 in pg:
            t = pg[(w >> 5) & 31] + ((w >> 10) & 0xFFF) * 8; raw = u64(off(t))
            if raw >> 63: return name(raw & 0xFFFFFF)
            if sec(t) == '__objc_selrefs': return '@sel'
            to = raw & 0xFFFFFFFFF; return slot(to, d + 1) if d < 4 and off(to) else '-> %x' % to
        elif w >> 26 == 5 and d < 4:
            v = w & 0x3FFFFFF; v -= (v & 0x2000000) << 1; return slot(va + 4 * k + v * 4, d + 1)
    return '%x' % va
pc, end = int(sys.argv[2], 16), int(sys.argv[3], 16)
while pc < end:
    w = u32(off(pc))
    if w >> 26 in (0x25, 5):
        v = w & 0x3FFFFFF; v -= (v & 0x2000000) << 1; t = pc + v * 4
        print('%x  %s %s' % (pc, 'bl' if w >> 26 == 0x25 else 'b ', slot(t)))
    elif w == 0xD65F03C0: print('%x  ret' % pc)
    elif w & 0xFFE0FC00 == 0x1E601000 or w & 0xFF201FE0 == 0x1E201000:
        i8 = (w >> 13) & 0xFF; s = -1 if i8 >> 7 else 1
        b6 = (i8 >> 6) & 1; ex = ((0 if b6 else 1) << 10 | (0xFF if b6 else 0) << 2 | (i8 >> 4) & 3) - 1023; print('%x  fmov %g' % (pc, s * (1 + (i8 & 15) / 16) * 2.0 ** ex))
    pc += 4
