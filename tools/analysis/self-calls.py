# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# self-calls.py <binary with a symbol table (the dSYM's DWARF file is fine for the names)> [--code <dylib>] [--known <file>] [--save <file>]
# Functions that call themselves directly. Tree walks do so on purpose; a new one is looked at by a person before a release:
# 24.12 a macro turned NSStringFromClass inside CLDClassName into CLDClassName, and 2.4.1 fell at every launch.
import struct, sys, re
args = sys.argv[1:]
def opt(n):
    if n in args:
        i = args.index(n); v = args[i + 1]; del args[i:i + 2]; return v
known, save, code = opt('--known'), opt('--save'), opt('--code')
def load(p):
    b = open(p, 'rb').read(); u32 = lambda o: struct.unpack_from('<I', b, o)[0]
    o, secs, sym = 32, [], None
    for _ in range(u32(16)):
        c, sz = u32(o), u32(o + 4)
        if c == 0x19:
            for i in range(u32(o + 64)):
                q = o + 72 + i * 80
                secs.append((b[q:q+16].rstrip(b'\0').decode(), b[q+16:q+32].rstrip(b'\0').decode()) + struct.unpack_from('<QQI', b, q + 32))
        elif c == 2: sym = struct.unpack_from('<IIII', b, o + 8)
        o += sz
    return b, secs, sym
b, secs, sym = load(args[0])
text = next(s for s in secs if s[:2] == ('__text', '__TEXT'))
start, end = text[2], text[2] + text[3]
fun = {}
for i in range(sym[1]):
    x, t, s, d, v = struct.unpack_from('<IBBHQ', b, sym[0] + i * 16)
    if (t & 0xE0) or (t & 0x0E) != 0x0E or not start <= v < end: continue
    n = b[sym[2] + x:b.index(b'\0', sym[2] + x)].decode('utf8', 'replace')
    if n and not n.startswith('l'): fun.setdefault(v, n)
cb, csecs, _ = load(code or args[0])
ct = next(s for s in csecs if s[:2] == ('__text', '__TEXT'))
assert ct[2] == start and ct[4], 'the code and the names are of different builds'
a = sorted(fun); out = []
for i, f in enumerate(a):
    stop = a[i + 1] if i + 1 < len(a) else end
    for pc in range(f, stop, 4):
        w = struct.unpack_from('<I', cb, ct[4] + pc - start)[0]
        if w >> 26 == 0x25:   # bl
            d = w & 0x3FFFFFF; d -= (d & 0x2000000) << 1
            if pc + d * 4 == f: out.append(re.sub(r'\.\d+$', '', fun[f])); break
out = sorted(set(out))
if save: open(save, 'w').write('\n'.join(out) + '\n')
have = set(open(known).read().split('\n')) if known else set()
new = [n for n in out if n not in have]
print(f'{len(fun)} functions, {len(out)} call themselves' + (f', {len(new)} of them new' if known else ''))
for n in (new if known else []): print('  NEW', n)
sys.exit(1 if known and new else 0)
