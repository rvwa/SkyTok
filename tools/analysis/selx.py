# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# users of a selref: adrp page + ldr offset, chunked (little memory)
import sys, mmap, struct
import numpy as np
path=sys.argv[1]; want=sys.argv[2:]
f=open(path,'rb'); m=mmap.mmap(f.fileno(),0,prot=mmap.PROT_READ)
u32=lambda o: struct.unpack_from('<I',m,o)[0]; u64=lambda o: struct.unpack_from('<Q',m,o)[0]
segs,secs,o=[],{},32
for _ in range(u32(16)):
    c,sz=u32(o),u32(o+4)
    if c==0x19:
        segs.append(struct.unpack_from('<QQQ',m,o+24))
        for i in range(u32(o+64)):
            q=o+72+i*80; secs[m[q:q+16].rstrip(b'\0').decode()]=struct.unpack_from('<QQI',m,q+32)
    o+=sz
off=lambda va: next((fo+va-a for a,s,fo in segs if a<=va<a+s),None)
def cstr(va):
    a=off(va); return m[a:m.find(b'\0',a)].decode('utf8','replace') if a is not None else ''
va,sz,fo=secs['__objc_selrefs']; refs={}
for i in range(sz//8):
    n=cstr(u64(fo+i*8)&0xFFFFFFFFF)
    if n in want: refs[va+i*8]=n
print(refs)
ta,ts,tf=secs['__text']; step=1<<24
for p in range(0,ts,step):
    n=min(step+16,ts-p)//4
    w=np.frombuffer(m,dtype='<u4',count=n,offset=tf+p)
    idx=np.nonzero((w&0x9F000000)==0x90000000)[0]
    a=w[idx].astype(np.int64); imm=(((a>>5)&0x7FFFF)<<2)|((a>>29)&3); imm=np.where(imm&(1<<20),imm-(1<<21),imm)<<12
    pc=ta+p+idx.astype(np.int64)*4; page=(pc&~0xFFF)+imm
    for r,nm in refs.items():
        for j in idx[page==(r&~0xFFF)]:
            rd=int(w[j])&31
            for k in range(j+1,min(j+12,n)):
                x=int(w[k])
                if x>>22==0x3E5 and (x>>5)&31==rd and ((x>>10)&0xFFF)*8==(r&0xFFF): print(hex(ta+p+int(k)*4),nm); break
