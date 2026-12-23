# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# usage: hook-types.py <binary> [<src dir>]: every %hook method of the mod against the real argument types in TikTok's code.
# 23.12: a number taken for an object is retained by ARC before any check and the app falls (colorWithHex:, 2.1.183-2.1.184).
import sys, os, re, mmap, struct
path = sys.argv[1]; src = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser('~/SkyTok/src')
# --- the mod's side
hooks = []   # file, line, class, +/-, selector, return type, [argument types]
names = {}   # group alias -> real class: %init(G, Alias = objc_getClass("Real"))
SIG = re.compile(r'^\s*([+-])\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)\s*(.+?)\s*(\{.*)?$')
def split(sig):
    if ':' not in sig: return sig.strip().split()[0].rstrip(';'), []
    sel, args, i = '', [], 0
    for m in re.finditer(r'([A-Za-z_$][\w$]*)?\s*:\s*\(((?:[^()]|\((?:[^()]|\([^()]*\))*\))*)\)\s*(?:__unused\s+)?[A-Za-z_]\w*', sig):
        sel += (m.group(1) or '') + ':'; args.append(m.group(2).strip())
    return sel, args
for d, _, fs in os.walk(src):
    if '.theos' in d or '.build' in d: continue
    for f in fs:
        if not f.endswith(('.x', '.xm')): continue
        t = open(os.path.join(d, f), encoding='utf-8').read()
        for m in re.finditer(r'([\w$]+)\s*=\s*(?:\(Class\)\s*)?(?:objc_getClass|NSClassFromString|objc_lookUpClass)\(@?"([^"]+)"\)', t): names.setdefault((f, m.group(1)), m.group(2))
        cls = None; new = False
        for n, line in enumerate(t.split('\n'), 1):
            s = line.strip()
            if s.startswith('%hook '): cls = s.split()[1]; continue
            if s == '%end' or s.startswith('%end '): cls = None; continue
            if s.startswith('%new'): new = True; s = re.sub(r'^%new(\([^)]*\))?\s*', '', s); line = s
            if cls and re.match(r'^[+-]\s*\(', s):
                if not new:
                    m = SIG.match(line)
                    if m: sel, a = split(m.group(3)); hooks.append((f, n, cls, m.group(1), sel, m.group(2).strip(), a))
                new = False
want = {h[4].encode() for h in hooks}
# --- TikTok's side
fo_ = open(path, 'rb'); m = mmap.mmap(fo_.fileno(), 0, prot=mmap.PROT_READ)
u32 = lambda o: struct.unpack_from('<I', m, o)[0]; i32 = lambda o: struct.unpack_from('<i', m, o)[0]; u64 = lambda o: struct.unpack_from('<Q', m, o)[0]
segs, secs, o = [], {}, 32
for _ in range(u32(16)):
    c, sz = u32(o), u32(o + 4)
    if c == 0x19:
        va, vs, fo, fs = struct.unpack_from('<QQQQ', m, o + 24); segs.append((va, vs, fo))
        for i in range(u32(o + 64)):
            q = o + 72 + i * 80; secs[m[q:q+16].rstrip(b'\0').decode()] = struct.unpack_from('<QQI', m, q + 32)
    o += sz
def off(va):
    for a, s, fo in segs:
        if a <= va < a + s: return fo + va - a
ptr = lambda raw: raw & 0xFFFFFFFFF
memo = {}
def cstr(va):
    if va not in memo: a = off(va); memo[va] = m[a:m.find(b'\0', a)] if a is not None else b''
    return memo[va]
real = {}    # (class, +/-, selector) -> types
def methods(ml, who, sign):
    a = off(ml)
    if not ml or a is None: return
    flags, n = u32(a), u32(a + 4)
    if n > 20000: return
    for k in range(n):
        if flags & 0x80000000:
            e = ml + 8 + k * 12; x = off(e); s = off(e + i32(x))
            nm = cstr(ptr(u64(s))) if s is not None else b''
            if nm in want: real[(who, sign, nm.decode())] = cstr(e + 4 + i32(x + 4)).decode('utf8', 'replace')
        else:
            x = off(ml + 8 + k * 24); nm = cstr(ptr(u64(x)))
            if nm in want: real[(who, sign, nm.decode())] = cstr(ptr(u64(x + 8))).decode('utf8', 'replace')
sup, known = {}, set()
va, sz, fo = secs['__objc_classlist']
for i in range(sz // 8):
    cv = ptr(u64(fo + i * 8)); c = off(cv)
    if c is None: continue
    ro = off(ptr(u64(c + 32)) & ~7)
    if ro is None: continue
    who = cstr(ptr(u64(ro + 24))).decode('utf8', 'replace'); known.add(who)
    methods(ptr(u64(ro + 32)), who, '-')
    s = off(ptr(u64(c + 8)))
    if s is not None:
        sr = off(ptr(u64(s + 32)) & ~7)
        if sr is not None: sup[who] = cstr(ptr(u64(sr + 24))).decode('utf8', 'replace')
    mt = off(ptr(u64(c)))
    if mt is not None:
        mr = off(ptr(u64(mt + 32)) & ~7)
        if mr is not None: methods(ptr(u64(mr + 32)), who, '+')
for sec in ('__objc_catlist', '__objc_catlist2'):
    if sec not in secs: continue
    va, sz, fo = secs[sec]
    for i in range(sz // 8):
        c = off(ptr(u64(fo + i * 8)))
        if c is None: continue
        t = off(ptr(u64(c + 8))); who = None
        if t is not None:
            r = off(ptr(u64(t + 32)) & ~7)
            if r is not None: who = cstr(ptr(u64(r + 24))).decode('utf8', 'replace')
        if who: methods(ptr(u64(c + 16)), who, '-'); methods(ptr(u64(c + 24)), who, '+')
def parts(t):   # an encoding cut into types
    out, i = [], 0
    while i < len(t):
        j = i
        while j < len(t) and t[j] in 'rnNoORVA': j += 1
        while j < len(t) and t[j] == '^': j += 1
        if j < len(t) and t[j] in '{([':
            z = {'{': '}', '(': ')', '[': ']'}[t[j]]; q = t[j]; dp = 0
            while j < len(t):
                dp += (t[j] == q) - (t[j] == z); j += 1
                if dp == 0: break
        elif j < len(t) and t[j] == '@':
            j += 1
            if t[j:j+1] == '?':
                j += 1
                if t[j:j+1] == '<':
                    dp = 0
                    while j < len(t):
                        dp += (t[j] == '<') - (t[j] == '>'); j += 1
                        if dp == 0: break
            elif t[j:j+1] == '"': j = t.index('"', j + 1) + 1
        else: j += 1
        out.append(t[i:j]); i = j
        while i < len(t) and (t[i].isdigit() or t[i] == '-'): i += 1
    return out
def kind(e):
    e = e.lstrip('rnNoORVA')
    return 'obj' if e[:1] in '@#' else 'ptr' if e[:1] in '^*:' else 'fp' if e[:1] in 'df' else 'struct' if e[:1] in '{([' else 'void' if e[:1] == 'v' else 'int'
STRUCTS = ('CGRect', 'CGPoint', 'CGSize', 'UIEdgeInsets', 'CGAffineTransform', 'NSRange', 'CGVector', 'CATransform3D', 'UIOffset', 'CMTime', 'CMTimeRange', 'NSDirectionalEdgeInsets')
def mine(t):
    t = re.sub(r'\b(const|__unused|nullable|nonnull|_Nullable|_Nonnull|__kindof|__strong|__weak|__autoreleasing|__unsafe_unretained)\b', '', t).strip()
    if '(^' in t or re.match(r'^(id|Class|instancetype|dispatch_block_t)\b', t) and '*' not in t: return 'obj'
    if t == 'void': return 'void'
    if t.count('*') == 1 and re.match(r'^(NS|UI|CA|AV|WK|PH|AWE|TTK|TIM|TUX|CLD|YY|BD|IES|CK|SK|CN|CI|MK|_)\w*', t) and not re.match(r'^(NSInteger|NSUInteger|NSRange|NSTimeInterval)', t): return 'obj'
    if '*' in t or t in ('SEL', 'IMP') or re.match(r'^C[GTFM]\w+Ref$', t): return 'ptr'
    if t in ('CGFloat', 'double', 'float', 'NSTimeInterval', 'CFTimeInterval', 'CFAbsoluteTime', 'UILayoutPriority', 'UIWindowLevel', 'UIFontWeight'): return 'fp'
    if t in STRUCTS: return 'struct'
    return 'int'
bad = seen = 0; miss = []
for f, n, cls, sign, sel, ret, args in hooks:
    c = names.get((f, cls), cls); t = None; k = c
    for _ in range(30):
        t = real.get((k, sign, sel))
        if t or k not in sup: break
        k = sup[k]
    if not t: miss.append((f, n, c, sign, sel, c in known)); continue
    p = parts(t); r = [p[0]] + p[3:]; h = [ret] + args; seen += 1
    if len(r) != len(h): bad += 1; print('COUNT', f, n, c, sign + sel, t); continue
    for i, (x, y) in enumerate(zip(h, r)):
        a, b = mine(x), kind(y)
        if a != b and not {a, b} <= {'obj', 'ptr'}: bad += 1; print('TYPE ', f'{f}:{n}', c, sign + sel, 'return' if i == 0 else f'arg {i}', f'ours «{x}» theirs «{y[:60]}»')
print(f'{len(hooks)} hooks, {seen} compared, {bad} wrong, {len(miss)} not in this binary (system classes or absent)')
if '-v' in sys.argv: [print('  ?', *x) for x in miss if x[5]]
