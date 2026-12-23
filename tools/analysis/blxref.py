# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: blxref.py <binary> <hex va> ...: every plain bl / b to these addresses (functions called directly, no selector in between)
import sys, mmap, struct
import numpy as np
f = open(sys.argv[1], 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
want = [int(a, 16) for a in sys.argv[2:]]
u32 = lambda o: struct.unpack_from('<I', m, o)[0]
o = 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; n = m[q:q+16].rstrip(b'\0'); va, size = struct.unpack_from('<QQ', m, q + 32); fo = u32(q + 48)
            if n != b'__text' or not fo: continue
            step = 32 << 20
            for at in range(0, size, step):
                w = np.frombuffer(m, '<u4', min(step, size - at) // 4, fo + at)
                k = np.nonzero((w >> 26 == 5) | (w >> 26 == 0x25))[0]
                v = (w[k] & 0x3FFFFFF).astype(np.int64); v -= (v & 0x2000000) << 1
                pc = va + at + k * 4; t = pc + v * 4
                for x in want:
                    for h in pc[t == x]: print(hex(x), '<-', hex(int(h)))
    o += sz
