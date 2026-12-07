import struct, numpy as np
def fields(path, seqwant, names):
    f=open(path,"rb"); seq=None; out={}
    while True:
        h=f.read(4)
        if not h: break
        (hl,)=struct.unpack(">i",h); kw,cnt,typ=struct.unpack(">8si4s",f.read(hl)); f.read(4)
        kw=kw.decode().strip(); typ=typ.decode()
        size={"INTE":4,"REAL":4,"DOUB":8,"LOGI":4,"CHAR":8,"MESS":0}.get(typ) or (int(typ[1:]) if typ.startswith("C0") else 0)
        need=cnt*size; buf=bytearray() if (seq==seqwant and kw in names) else None; got=0; first=None
        while got<need:
            (bl,)=struct.unpack(">i",f.read(4)); b=f.read(bl); f.read(4)
            if first is None: first=b
            if buf is not None: buf+=b
            got+=bl
        if kw=="SEQNUM":
            seq=struct.unpack(">i",first[:4])[0]
            if seq>seqwant: break
        if buf is not None:
            out[kw]=np.frombuffer(bytes(buf),dtype=">f4" if typ=="REAL" else ">f8").astype(float)
    return out
