# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: asm.py <binary> <start hex> <stop hex> [<start> <stop> ...]: the plain arm64 text of short ranges, in a second
# (only these bytes are read from the file and given to llvm-mc; objdump walks the whole 1 GB section first)
import sys, mmap, struct, subprocess
f = open(sys.argv[1], 'rb'); m = mmap.mmap(f.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]
segs, o = [], 32
for _ in range(u32(16)):
    if u32(o) == 0x19: segs.append(struct.unpack_from('<QQQ', m, o + 24))
    o += u32(o + 4)
for i in range(2, len(sys.argv) - 1, 2):
    a, b = int(sys.argv[i], 16), int(sys.argv[i + 1], 16)
    fo = next(x + a - v for v, s, x in segs if v <= a < v + s)
    raw = m[fo:fo + b - a]
    out = subprocess.run(['llvm-mc', '--disassemble', '--triple=arm64-apple-ios', '--mattr=+v8.3a'], capture_output=True, text=True,
                         input='\n'.join(' '.join('0x%02x' % c for c in raw[k:k + 4]) for k in range(0, len(raw), 4))).stdout
    lines = [l.strip() for l in out.split('\n') if l.strip() and not l.strip().startswith('.')]
    print('== %x' % a)
    for k, l in enumerate(lines): print('%x  %s' % (a + 4 * k, l.replace('\t', ' ')))
