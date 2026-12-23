# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: dis.py <binary> <start hex> <stop hex>: calls only, selectors / classes / constants named (adrp + ldr/add followed)
import sys, mmap, struct
path, a0, a1 = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3], 16)
f = open(path, 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]; u64 = lambda o: struct.unpack_from('<Q', m, o)[0]
segs, secs, o = [], [], 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        segs.append(struct.unpack_from('<QQQ', m, o + 24))
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; secs.append((m[q:q+16].rstrip(b'\0').decode(),) + struct.unpack_from('<QQ', m, q + 32))
    o += sz
off = lambda va: next((fo + va - a for a, s, fo in segs if a <= va < a + s), None)
ptr = lambda raw: raw & 0xFFFFFFFFF
sec = lambda va: next((n for n, a, s in secs if a <= va < a + s), '?')
def cstr(va):
    a = off(va)
    if a is None: return '?'
    b = m[a:m.find(b'\0', a)][:90]; return b.decode('utf8', 'replace')
def cls(va):
    c = off(va)
    if c is None: return '?'
    ro = off(ptr(u64(c + 32)) & ~7); return cstr(ptr(u64(ro + 24))) if ro else '?'
def what(va, load):
    s = sec(va)
    if s == '__objc_selrefs' and load: return '@sel ' + cstr(ptr(u64(off(va))))
    if s in ('__objc_classrefs', '__objc_superrefs') and load: return 'class ' + (cls(ptr(u64(off(va)))) if u64(off(va)) >> 63 == 0 else 'import')
    if s in ('__cstring', '__objc_methname'): return repr(cstr(va))
    if s == '__cfstring': return '@' + repr(cstr(ptr(u64(off(va) + 16))))
    if load and s in ('__const', '__literal8') and off(va): return '%s %#x double %g' % (s, va, struct.unpack_from('<d', m, off(va))[0])
    if s == '__objc_ivar' and off(va): return 'ivar@%#x' % va
    return '%s %#x' % (s, va)
R = {}; pc = a0
while pc < a1:
    w = u32(off(pc))
    if (w >> 24) & 0x9F == 0x90:
        v = ((w >> 5) & 0x7FFFF) << 2 | (w >> 29) & 3; v -= (v & 0x100000) << 1; R[w & 31] = (pc & ~0xFFF) + (v << 12)
    elif w >> 22 in (0x3E5, 0x2E5, 0x3F5) and (w >> 5) & 31 in R:   # ldr x / w / d
        k = {0x3E5: 8, 0x2E5: 4, 0x3F5: 8}[w >> 22]; t = R[(w >> 5) & 31] + ((w >> 10) & 0xFFF) * k
        print('%x  %s%d <- %s' % (pc, 'd' if w >> 22 == 0x3F5 else 'x', w & 31, what(t, True)))
        if w >> 22 != 0x3F5: R.pop(w & 31, None)
    elif w >> 22 == 0x244 and (w >> 5) & 31 in R:
        t = R[(w >> 5) & 31] + ((w >> 10) & 0xFFF); print('%x  x%d = %s' % (pc, w & 31, what(t, False))); R.pop(w & 31, None)
    elif w >> 26 in (0x25, 0x05):
        v = w & 0x3FFFFFF; v -= (v & 0x2000000) << 1; print('%x  %s %x' % (pc, 'bl' if w >> 26 == 0x25 else 'b', pc + v * 4))
    elif w >> 25 == 0x1A or (w >> 24) & 0xFF == 0x54:
        v = (w >> 5) & 0x7FFFF; v -= (v & 0x40000) << 1; print('%x  if -> %x' % (pc, pc + v * 4))
    elif w >> 25 == 0x1B:
        v = (w >> 5) & 0x3FFF; v -= (v & 0x2000) << 1; print('%x  ifbit -> %x' % (pc, pc + v * 4))
    elif w == 0xD65F03C0: print('%x  ret' % pc)
    pc += 4
