# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: objc_addr.py <binary> <class name> [selector substring]: method addresses of a class (relative or absolute lists)  [class methods: the metaclass of the same class]
import sys, mmap, struct
path, cls = sys.argv[1], sys.argv[2].encode(); want = sys.argv[3] if len(sys.argv) > 3 else ''
f = open(path, 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]; i32 = lambda o: struct.unpack_from('<i', m, o)[0]; u64 = lambda o: struct.unpack_from('<Q', m, o)[0]
segs, secs, o = [], {}, 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        va, vs, fo, fs = struct.unpack_from('<QQQQ', m, o + 24); segs.append((va, vs, fo))
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; secs[m[q:q+16].rstrip(b'\0').decode()] = struct.unpack_from('<QQI', m, q + 32)
    o += sz
off = lambda va: next((fo + va - a for a, s, fo in segs if a <= va < a + s), None)
ptr = lambda raw: raw & 0xFFFFFFFFF
def cstr(va):
    a = off(va); return m[a:m.find(b'\0', a)] if a is not None else b''
va, sz, fo = secs['__objc_classlist']
for i in range(sz // 8):
    c = off(ptr(u64(fo + i * 8)))
    if c is None: continue
    ro = off(ptr(u64(c + 32)) & ~7); mc = off(ptr(u64(c))); mro = off(ptr(u64(mc + 32)) & ~7) if mc is not None else None
    if ro is None or cstr(ptr(u64(ro + 24))) != cls: continue
    ml = ptr(u64(mro + 32)); a = off(ml); flags, n = u32(a), u32(a + 4)
    for k in range(n):
        if flags & 0x80000000:
            e = ml + 8 + k * 12; eo = off(e)
            sref = e + i32(eo); name = cstr(ptr(u64(off(sref)))); imp = e + 8 + i32(eo + 8); ty = cstr(e + 4 + i32(eo + 4))
        else:
            eo = a + 8 + k * 24; name = cstr(ptr(u64(eo))); imp = ptr(u64(eo + 16)); ty = cstr(ptr(u64(eo + 8)))
        if want in name.decode('utf8', 'replace'): print(hex(imp), name.decode('utf8', 'replace'), ty.decode('utf8', 'replace'))
    break
