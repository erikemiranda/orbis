#!/usr/bin/env python3
"""Fetch pinned pure-Ruby PDF dependencies. Verify every archive and retain license."""
import urllib.request, hashlib, tarfile, io, pathlib, json, concurrent.futures
root=pathlib.Path(__file__).resolve().parent/'vendor'
pins={
 'pdf-reader':('2.17.0','c11077c58e9b8ec198e35b455b159e9ecdd5e5820dcfd602d6759dc5632e1019'),
 'afm':('1.0.1','4fc98c6ea9cad60c25ae12bad517513b0d6fdbedc099e25be88bf47977b7d879'),
 'hashery':('2.2.2','786b64d98ecb889caa854c7dc916ee016a87c817a7af0dd8d0df66bb585f19e5'),
 'ttfunk':('1.8.0','a7cbc7e489cc46e979dde04d34b5b9e4f5c8f1ee5fc6b1a7be39b829919d20ca'),
 'Ascii85':('3.0.0','84b4fe7bf61e0ca1e24e03fac3fa3663c6e18bb96576d1101c0d27712f96925d')
}
def fetch(pair):
 name,(version,sha)=pair
 url=f'https://rubygems.org/downloads/{name}-{version}.gem'
 raw=urllib.request.urlopen(url,timeout=45).read()
 if hashlib.sha256(raw).hexdigest()!=sha:raise ValueError('Digest mismatch '+name)
 outer=tarfile.open(fileobj=io.BytesIO(raw));data=outer.extractfile('data.tar.gz').read()
 inner=tarfile.open(fileobj=io.BytesIO(data),mode='r:gz');dest=root/name;dest.mkdir(parents=True,exist_ok=True)
 for member in inner:
  p=pathlib.PurePosixPath(member.name)
  if not member.isfile() or p.is_absolute() or '..' in p.parts:continue
  if p.parts[0]=='lib' or (len(p.parts)==1 and any(x in p.name.lower() for x in ('license','copying','notice','copyright'))):
   out=dest.joinpath(*p.parts);out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(inner.extractfile(member).read())
 print('verified',name,version,flush=True)
with concurrent.futures.ThreadPoolExecutor(max_workers=5) as ex:list(ex.map(fetch,pins.items()))
(root/'PROVENANCE.json').write_text(json.dumps(pins,indent=2))

manifest={x.relative_to(root).as_posix():{"bytes":x.stat().st_size,"sha256":hashlib.sha256(x.read_bytes()).hexdigest()} for x in sorted(root.rglob("*")) if x.is_file() and x.name!="VENDOR-MANIFEST.json"}
(root/"VENDOR-MANIFEST.json").write_text(json.dumps(manifest,indent=2))
