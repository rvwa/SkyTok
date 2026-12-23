# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: cat_addr.py <binary> <selector> [<selector> ...]: every method (class or category list) with that name and its address
import sys, mmap, struct
path, want = sys.argv[1], {s.encode() for s in sys.argv[2:]}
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
def methods(ml, who):
    a = off(ml)
    if not ml or a is None: return
    flags, n = u32(a), u32(a + 4)
    if n > 20000: return
    for k in range(n):
        if flags & 0x80000000:
            e = ml + 8 + k * 12; x = off(e); s = off(e + i32(x))
            nm = cstr(ptr(u64(s))) if s is not None else b''; imp = e + 8 + i32(x + 8)
        else:
            x = off(ml + 8 + k * 24); nm = cstr(ptr(u64(x))); imp = ptr(u64(x + 16))
        if nm in want: print(hex(imp), who, nm.decode())
for sec in ('__objc_catlist', '__objc_catlist2'):
    if sec not in secs: continue
    va, sz, fo = secs[sec]
    for i in range(sz // 8):
        c = off(ptr(u64(fo + i * 8)))
        if c is None: continue
        methods(ptr(u64(c + 16)), 'category ' + cstr(ptr(u64(c))).decode('utf8', 'replace'))
va, sz, fo = secs['__objc_classlist']
for i in range(sz // 8):
    c = off(ptr(u64(fo + i * 8)))
    if c is None: continue
    ro = off(ptr(u64(c + 32)) & ~7)
    if ro is None: continue
    methods(ptr(u64(ro + 32)), cstr(ptr(u64(ro + 24))).decode('utf8', 'replace'))
