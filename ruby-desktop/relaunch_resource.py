"""Add an indirect display-name RT_STRING to the verified original x64 COFF resource object.

No new toolchain dependency. All original integer-named resources are preserved
byte-for-byte; only resource directory layout and ADDR32NB relocations change.
"""
from pathlib import Path
import struct as st


def read_resources(blob):
    machine,nsections,_,sympos,nsyms,opt,flags=st.unpack_from('<HHIIIHH',blob)
    assert machine==0x8664 and nsections==1 and opt==0 and nsyms==1
    name,vs,va,size,offset,reloc,lin,nreloc,nlin,chars=st.unpack_from('<8sIIIIIIHHI',blob,20)
    assert name.rstrip(b'\0')==b'.rsrc' and vs==va==lin==nlin==0
    data=blob[offset:offset+size];items={};leaves=[]
    def walk(at,path=()):
        named,ids=st.unpack_from('<HH',data,at+12);assert named==0
        for i in range(ids):
            key,point=st.unpack_from('<II',data,at+16+i*8);assert not key&0x80000000
            trail=path+(key,)
            if point&0x80000000:walk(point&0x7fffffff,trail)
            else:
                assert len(trail)==3
                off,n,cp,res=st.unpack_from('<IIII',data,point);assert res==0 and off+n<=len(data)
                items[trail]=(data[off:off+n],cp);leaves.append(point)
    walk(0)
    entries=[st.unpack_from('<IIH',blob,reloc+i*10) for i in range(nreloc)]
    assert set(entries)=={(off,0,3) for off in leaves} and len(items)==nreloc
    return items,blob[sympos:],flags,chars


def add_display_name(source:Path,dest:Path,brand:str):
    assert brand in ('Orbis','Mirandesk')
    original=source.read_bytes();items,symbols,flags,chars=read_resources(original);key=(6,1000//16+1,0x409)
    assert key not in items
    value=brand.encode('utf-16le');table=b''.join((st.pack('<H',len(value)//2)+value) if i==1000%16 else b'\0\0' for i in range(16));items[key]=(table,0)
    tree={}
    for (a,b,c),value in sorted(items.items()):tree.setdefault(a,{}).setdefault(b,{})[c]=value
    data=bytearray();leaf_offsets={};relocs=[]
    def allocate(n):off=len(data);data.extend(b'\0'*n);return off
    def build_directory(node):
        off=allocate(16+len(node)*8);st.pack_into('<HH',data,off+12,0,len(node))
        for i,(num,value) in enumerate(sorted(node.items())):
            if isinstance(value,dict):entry=build_directory(value)|0x80000000
            else:entry=allocate(16);leaf_offsets[entry]=value;relocs.append(entry)
            st.pack_into('<II',data,off+16+i*8,num,entry)
        return off
    assert build_directory(tree)==0
    for leaf,(value,cp) in leaf_offsets.items():
        while len(data)%8:data.append(0)
        off=allocate(len(value));data[off:off+len(value)]=value;st.pack_into('<IIII',data,leaf,off,len(value),cp,0)
    while len(data)%4:data.append(0)
    reloc_start=60+len(data);reloc_bytes=b''.join(st.pack('<IIH',off,0,3) for off in relocs);sympos=reloc_start+len(reloc_bytes)
    header=st.pack('<HHIIIHH',0x8664,1,0,sympos,1,0,flags)
    sect=st.pack('<8sIIIIIIHHI',b'.rsrc',0,0,len(data),60,reloc_start,0,len(relocs),0,chars)
    output=header+sect+data+reloc_bytes+symbols
    actual,_,_,_=read_resources(output);assert actual==items
    dest.write_bytes(output)
