# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: stub.py <binary> <hex va> ...: what an objc_msgSend$ stub (or a small thunk) calls — its selector / class / constant, two hops deep
import sys, mmap, struct
f = open(sys.argv[1], 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]; u64 = lambda o: struct.unpack_from('<Q', m, o)[0]
segs, secs, o = [], [], 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        segs.append(struct.unpack_from('<QQQ', m, o + 24))
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; secs.append((m[q:q+16].rstrip(b'\0').decode(),) + struct.unpack_from('<QQ', m, q + 32))
    o += sz
off = lambda va: next((x + va - a for a, s, x in segs if a <= va < a + s), None)
sec = lambda va: next((n for n, a, s in secs if a <= va < a + s), '?')
def cstr(va):
    a = off(va)
    return '?' if a is None else m[a:m.find(b'\0', a)][:90].decode('utf8', 'replace')
def sx(v, b): return v - (1 << b) if v >> (b - 1) else v
def walk(va, depth=0, out=None):
    out = [] if out is None else out; page = {}
    for k in range(12):
        pc = va + 4 * k; a = off(pc)
        if a is None: break
        i = u32(a)
        if i & 0x9F000000 == 0x90000000: page[i & 31] = (pc & ~0xFFF) + (sx(((i >> 5 & 0x7FFFF) << 2) | (i >> 29 & 3), 21) << 12)
        elif i & 0xFFC00000 in (0xF9400000, 0x91000000) and (i >> 5 & 31) in page:
            ld = i & 0xFFC00000 == 0xF9400000; t = page[i >> 5 & 31] + ((i >> 10 & 0xFFF) << (3 if ld else 0)); s = sec(t)
            if s == '__objc_selrefs': out.append('@sel ' + cstr(u64(off(t)) & 0xFFFFFFFFF))
            elif s == '__cstring': out.append(repr(cstr(t)))
            else: out.append('%s %x' % (s, t))
        elif i & 0xFC000000 == 0x14000000:
            t = pc + (sx(i & 0x3FFFFFF, 26) << 2)
            if depth < 2: walk(t, depth + 1, out)
            break
        elif i in (0xD65F03C0, 0xD65F0FFF) or i & 0xFFFFFC1F == 0xD61F0000: break
    return out
for h in sys.argv[2:]:
    va = int(h, 16); print(h, sec(va), '|', '; '.join(walk(va))[:300])
