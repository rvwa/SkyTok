# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# which ObjC method an address belongs to
import sys, mmap, struct, bisect
path=sys.argv[1]; want=[int(x,16) for x in sys.argv[2:]]
f=open(path,'rb'); m=mmap.mmap(f.fileno(),0,prot=mmap.PROT_READ)
u32=lambda o: struct.unpack_from('<I',m,o)[0]; i32=lambda o: struct.unpack_from('<i',m,o)[0]; u64=lambda o: struct.unpack_from('<Q',m,o)[0]
segs,secs,o=[],{},32
for _ in range(u32(16)):
    c,sz=u32(o),u32(o+4)
    if c==0x19:
        va,vs,fo,fs=struct.unpack_from('<QQQQ',m,o+24); segs.append((va,vs,fo))
        for i in range(u32(o+64)):
            q=o+72+i*80; secs[m[q:q+16].rstrip(b'\0').decode()]=struct.unpack_from('<QQI',m,q+32)
    o+=sz
off=lambda va: next((fo+va-a for a,s,fo in segs if a<=va<a+s),None)
ptr=lambda r:r&0xFFFFFFFFF
def cstr(va):
    a=off(va); return m[a:m.find(b'\0',a)].decode('utf8','replace') if a is not None else ''
best={w:(0,'') for w in want}
def methods(ml,who):
    a=off(ml)
    if not ml or a is None: return
    fl,n=u32(a),u32(a+4)
    if n>20000: return
    for k in range(n):
        if fl&0x80000000:
            e=ml+8+k*12; x=off(e); imp=e+8+i32(x+8)
        else:
            x=off(ml+8+k*24); imp=ptr(u64(x+16)); e=None
        for w in want:
            if best[w][0]<imp<=w:
                if e is not None:
                    s=off(e+i32(x)); nm=cstr(ptr(u64(s))) if s is not None else '?'
                else: nm=cstr(ptr(u64(x)))
                best[w]=(imp,who()+' '+nm)
for sec in ('__objc_catlist','__objc_catlist2'):
    if sec in secs:
        va,sz,fo=secs[sec]
        for i in range(sz//8):
            c=off(ptr(u64(fo+i*8)))
            if c is None: continue
            for d in (16,24): methods(ptr(u64(c+d)),lambda c=c:'cat '+cstr(ptr(u64(c))))
va,sz,fo=secs['__objc_classlist']
for i in range(sz//8):
    cv=ptr(u64(fo+i*8)); c=off(cv)
    if c is None: continue
    ro=off(ptr(u64(c+32))&~7)
    if ro is None: continue
    methods(ptr(u64(ro+32)),lambda ro=ro:cstr(ptr(u64(ro+24))))
    mc=off(ptr(u64(c)))
    if mc:
        mro=off(ptr(u64(mc+32))&~7)
        if mro: methods(ptr(u64(mro+32)),lambda ro=ro:'+'+cstr(ptr(u64(ro+24))))
for w in want: print(hex(w),hex(best[w][0]),best[w][1])
