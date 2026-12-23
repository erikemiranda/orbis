#!/usr/bin/env python3
"""Build a portable x64 Windows Ruby/wxRuby bundle without browser modules.

Requires pinned upstream archives; no unverified or user-specific runtime files
are ever added. --prepare-only stages isolated runtime files and reports closure;
normal mode additionally requires all dependencies and the final app.rb source.
"""
from argparse import ArgumentParser
from pathlib import Path, PurePosixPath
import ctypes as C
import hashlib, json, os, re, shutil, struct, subprocess, sys, tempfile, zlib, tarfile, io, zipfile
from relaunch_resource import add_display_name
PINS={
 'rubywin.7z':'0d8f693bb4027378d2c92c285c0bb405f9825623bfbf2caad0d52acabbd4978c',
 'wxwin.pkg':'7c4f288222cff5cf1fbdb047c5ccd01f742b3007353fc6fa522500b5426fd290',
 'wxruby3.gem':'36f2778ce24e5b9349218134fa1ddc04c06804b58be7c23d912074d057069c06',
 'gcc-runtime.pkg.tar.zst':'bc0ae31c582e0847964b4c8c4b55bb2404a9b7ddce7ebf0b176b6693b76e0c62',
 'cpp-runtime.pkg.tar.zst':'4dd4b216b0e92ffa160127dd50620372609e98cb219ff1c5dcb9b3fbfe153253',
 'wxwidgets-licence.txt':'7132837c2af55bd7ce8bfc72ef837e0caafee6b1e5eefb9cecdee713c29f57cc',
 'wxwidgets-lgpl.txt':'cc535c21133c895b56b374c8a1dc1eb948d99003ed2b47372069456b62f42b24'
}
HOST_SHA='79a7ed68a90f01a30619aa071da68ae7e47485ed4543699d60574fa7cbcb1e29'
BRIDGE_PINS={'orbis':'44679e9c408978551cee7f578b5bf1aff64d13c4f6162379b8de92c78c65eb5f','mirandesk':'9b10e4561577a903c85bfb77306f0ba5322ebaa57204f7b6ef2d30099709608a'}
HERE=Path(__file__).resolve().parent
PROJECT=HERE.parent
WORKSPACE=PROJECT.parent
SYSTEM_DLLS=set('advapi32.dll bcrypt.dll comctl32.dll comdlg32.dll crypt32.dll gdi32.dll gdiplus.dll imagehlp.dll iphlpapi.dll kernel32.dll msimg32.dll ole32.dll oleacc.dll oleaut32.dll opengl32.dll rpcrt4.dll shell32.dll shlwapi.dll user32.dll uxtheme.dll version.dll winmm.dll winspool.drv ws2_32.dll msvcrt.dll ntdll.dll ucrtbase.dll'.split())
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def require_pin(p):
 if not p.is_file() or sha(p)!=PINS[p.name]:raise RuntimeError(f'Archive missing or SHA256 does not match: {p.name}')
def safe_member(name):
 p=PurePosixPath(name)
 if p.is_absolute() or '..' in p.parts or any(':' in x or '\\' in x for x in p.parts):raise RuntimeError('Unsafe archive member')
 return p
def archive_extract(path,out,wanted=None):
 lib=C.CDLL('libarchive.so.13')
 def fn(n,res,args):
  f=getattr(lib,n);f.restype=res;f.argtypes=args;return f
 ptr=C.c_void_p;num=C.c_int
 a=fn('archive_read_new',ptr,[])()
 fn('archive_read_support_format_all',num,[ptr])(a)
 fn('archive_read_support_filter_all',num,[ptr])(a)
 op=fn('archive_read_open_filename',num,[ptr,C.c_char_p,C.c_size_t])
 nxt=fn('archive_read_next_header',num,[ptr,C.POINTER(ptr)])
 pathname=fn('archive_entry_pathname_utf8',C.c_char_p,[ptr])
 typ=fn('archive_entry_filetype',num,[ptr]);size=fn('archive_entry_size',C.c_longlong,[ptr])
 read=fn('archive_read_data',C.c_ssize_t,[ptr,ptr,C.c_size_t])
 free=fn('archive_read_free',num,[ptr]);err=fn('archive_error_string',C.c_char_p,[ptr])
 if op(a,os.fsencode(path),10240)!=0:raise RuntimeError(err(a))
 ent=ptr();buf=C.create_string_buffer(65536);total=0
 try:
  while True:
   rc=nxt(a,C.byref(ent))
   if rc==1:break
   if rc!=0:raise RuntimeError(err(a))
   p=safe_member(pathname(ent).decode())
   if wanted and not wanted(p):continue
   dest=out.joinpath(*p.parts)
   if typ(ent)==0o040000:dest.mkdir(parents=True,exist_ok=True);continue
   if typ(ent)!=0o100000:raise RuntimeError('Non-regular archive entry: '+str(p))
   expected=size(ent);total+=expected
   if expected<0 or total>512*1024**2:raise RuntimeError('Archive too large')
   dest.parent.mkdir(parents=True,exist_ok=True)
   got=0
   with dest.open('xb') as f:
    while True:
     n=read(a,buf,len(buf))
     if n<0:raise RuntimeError(err(a))
     if n==0:break
     f.write(buf.raw[:n]);got+=n
   if got!=expected:raise RuntimeError('Archive member truncated')
 finally:free(a)
def gem_extract(path,out):
 require_pin(path)
 with tarfile.open(path,'r') as outer:
  member=outer.extractfile('data.tar.gz')
  if member is None:raise RuntimeError('Ruby gem data missing')
  packed=member.read(32*1024**2+1)
  if len(packed)>32*1024**2:raise RuntimeError('Ruby gem data too large')
  with tarfile.open(fileobj=io.BytesIO(packed),mode='r:gz') as inner:
   for m in inner:
    p=safe_member(m.name)
    if not(p.parts and p.parts[0]=='lib' or str(p) in ('LICENSE','CREDITS.md')):continue
    dest=out.joinpath(*p.parts)
    if m.isdir():dest.mkdir(parents=True,exist_ok=True);continue
    if not m.isfile() or m.size>64*1024**2:raise RuntimeError('Unsafe Ruby gem entry')
    dest.parent.mkdir(parents=True,exist_ok=True)
    with inner.extractfile(m) as f:dest.write_bytes(f.read())
def wx_extract(path,out):
 def inflate(f,n,maxlen):
  if not 0<n<=512*1024**2:raise RuntimeError('Invalid wx package length')
  packed=f.read(n)
  if len(packed)!=n:raise RuntimeError('Truncated wx package')
  d=zlib.decompressobj();data=d.decompress(packed,maxlen+1)
  if len(data)>maxlen or d.unconsumed_tail or not d.eof:raise RuntimeError('Oversized or invalid wx entry')
  return data
 def block(f,maxlen):
  b=f.read(8)
  if len(b)!=8:raise RuntimeError('Truncated wx package')
  return inflate(f,struct.unpack('<Q',b)[0],maxlen)
 with path.open('rb') as f:
  config=json.loads(block(f,65536))
  registry=json.loads(block(f,2*1024**2))
  if config.get('with-wxwin') not in (True,False,None):raise RuntimeError('Unexpected wx package')
  for entry in registry:
   if len(entry)!=3:raise RuntimeError('Symlink unexpected in Windows wx package')
   p=safe_member(entry[0]);dest=out.joinpath(*p.parts)
   dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(inflate(f,int(entry[2]),128*1024**2))
  if f.read(1):raise RuntimeError('Unexpected extra wx package data')
def import_closure(rt):
 pe=[p for p in rt.rglob('*') if p.is_file() and p.suffix.lower() in ('.exe','.dll','.so')]
 names={p.name.lower() for p in pe}
 missing={};imports={};exports={};dll_hashes={}
 for p in pe:
  r=subprocess.run(['objdump','-p',str(p)],capture_output=True,text=True,check=True)
  if 'pei-x86-64' not in r.stdout:raise RuntimeError('Not Windows x64 PE: '+str(p))
  if p.suffix.lower()=='.dll':
   h=sha(p);old=dll_hashes.setdefault(p.name.lower(),h)
   if h!=old:raise RuntimeError('Duplicate differing DLL: '+p.name)
  if '[Ordinal/Name Pointer] Table' in r.stdout:
   table=r.stdout.split('[Ordinal/Name Pointer] Table',1)[1]
   ex=set(re.findall(r'^\s*\[\s*\d+\]\s+\+base\[\s*\d+\]\s+[0-9a-f]+\s+(\S+)',table,re.M))
   if ex:exports.setdefault(p.name.lower(),set()).update(ex)
  cur=None
  for line in r.stdout.splitlines():
   if 'DLL Name:' in line:
    cur=line.split('DLL Name:',1)[1].strip().lower()
    if cur not in names and cur not in SYSTEM_DLLS and not cur.startswith(('api-ms-win-','ext-ms-win-')):missing.setdefault(cur,[]).append(p.name)
    if 'webview' in cur:raise RuntimeError('Browser dependency unexpectedly present')
   elif cur and (m:=re.match(r'^\s*[0-9a-f]+\s+<none>\s+[0-9a-f]+\s+(\S+)',line)):
    imports.setdefault((p.name,cur),set()).add(m.group(1))
   elif cur and (not line.strip() or 'The Export Tables' in line):cur=None
 missing_symbols=[];symbol_count=0
 for (origin,dll),req in imports.items():
  if dll not in exports:continue
  symbol_count+=len(req)
  for sym in sorted(req-exports[dll]):missing_symbols.append((origin,dll,sym))
 return {'peFiles':len(pe),'missing':missing,'browserModules':False,'verifiedBundledImportSymbols':symbol_count,'missingBundledImportSymbols':missing_symbols}
def prepare_runtime(toolchain,out):
 for name in ('rubywin.7z','wxwin.pkg'):require_pin(toolchain/name)
 tmp=Path(tempfile.mkdtemp(prefix='orbis-ruby-unpack-',dir=toolchain))
 try:
  # Extract freshly from the pin-verified originals.
  def runtime_member(p):
   x=p.parts[1:] if p.parts and p.parts[0]=='rubyinstaller-4.0.10-1-x64' else ()
   return bool(x) and (x[0] in ('bin','lib') or x==('LICENSE.txt',) or x[:3]==('share','doc','ruby') and x[-1] in ('COPYING.html','COPYING_ja.html','LEGAL.html'))
  archive_extract(toolchain/'rubywin.7z',tmp/'ruby',runtime_member)
  ruby=tmp/'ruby'/'rubyinstaller-4.0.10-1-x64'
  wx=tmp/'wx';wx.mkdir();gem_extract(toolchain/'wxruby3.gem',wx);wx_extract(toolchain/'wxwin.pkg',wx)
  out.mkdir(parents=True,exist_ok=True)
  rt=out/'runtime'
  if rt.exists():raise RuntimeError('Use an empty staging directory (runtime already exists)')
  (rt/'bin').mkdir(parents=True)
  for name in ('ruby.exe','rubyw.exe','x64-ucrt-ruby400.dll'):
   shutil.copy2(ruby/'bin'/name,rt/'bin'/name)
  shutil.copytree(ruby/'bin'/'ruby_builtin_dlls',rt/'bin'/'ruby_builtin_dlls')
  # Ruby native extensions sometimes resolve the bundled GMP/pthread and
  # OpenSSL DLLs through the executable directory. Place those exact upstream
  # DLLs there as well, without relying on global PATH/MSYS2 installation.
  for p in (ruby/'bin'/'ruby_builtin_dlls').glob('*.dll'):shutil.copy2(p,rt/'bin'/p.name)
  shutil.copytree(ruby/'lib'/'ruby',rt/'lib'/'ruby')
  for p in (ruby/'lib'/'ruby'/'4.0.0'/'x64-mingw-ucrt').glob('*.dll'):
   dest=rt/'bin'/p.name
   if not dest.exists():shutil.copy2(p,dest)
  shutil.copytree(wx/'lib',rt/'wx'/'lib',ignore=shutil.ignore_patterns('wxruby_web.so','web.rb','web','webview.rb'))
  loader=rt/'wx'/'lib'/'wx.rb'
  loader.write_text('\n'.join(x for x in loader.read_text().splitlines() if "require 'wx/web'" not in x)+'\n',encoding='utf-8')
  for p in (wx/'ext'/'lib').glob('*.dll'):
   if 'webview' not in p.name.lower():shutil.copy2(p,rt/'bin'/p.name)
  licenses=rt/'licenses';licenses.mkdir()
  shutil.copy2(ruby/'LICENSE.txt',licenses/'RubyInstaller-LICENSE.txt')
  for p in (ruby/'share'/'doc'/'ruby'/'html').glob('*.html'):shutil.copy2(p,licenses/('Ruby-'+p.name))
  shutil.copy2(wx/'LICENSE',licenses/'wxRuby-LICENSE.txt');shutil.copy2(wx/'CREDITS.md',licenses/'wxRuby-CREDITS.md')
  # Exact upstream wxWidgets 3.4.0 library license + LGPL notices.
  for name,dest in [('wxwidgets-licence.txt','wxWidgets-3.4.0-LICENCE.txt'),('wxwidgets-lgpl.txt','wxWidgets-3.4.0-LGPL.txt')]:
   require_pin(toolchain/name);shutil.copy2(toolchain/name,licenses/dest)
  for name,dll in [('gcc-runtime.pkg.tar.zst','libgcc_s_seh-1.dll'),('cpp-runtime.pkg.tar.zst','libstdc++-6.dll')]:
   package=toolchain/name
   if not package.exists():continue
   require_pin(package)
   dest=tmp/name;archive_extract(package,dest,lambda p: str(p)==f'ucrt64/bin/{dll}' or str(p).startswith('ucrt64/share/licenses/'))
   shutil.copy2(dest/'ucrt64'/'bin'/dll,rt/'bin'/dll)
   if (dest/'ucrt64'/'share'/'licenses').is_dir():shutil.copytree(dest/'ucrt64'/'share'/'licenses',licenses/'MSYS2',dirs_exist_ok=True)
  records={'RubyInstaller':'4.0.10-1 x64 UCRT','wxRuby':'2.1.0 Ruby 4.0 x64 UCRT','package_sha256':PINS,'sources':['https://github.com/oneclick/rubyinstaller2/releases','https://github.com/mcorino/wxRuby3/releases','https://github.com/wxWidgets/wxWidgets/releases','https://packages.msys2.org/packages/mingw-w64-ucrt-x86_64-libgcc','https://packages.msys2.org/packages/mingw-w64-ucrt-x86_64-libstdc%2B%2B','https://raw.githubusercontent.com/wxWidgets/wxWidgets/v3.4.0/docs/licence.txt','https://raw.githubusercontent.com/wxWidgets/wxWidgets/v3.4.0/docs/lgpl.txt']}
  (licenses/'PROVENANCE.json').write_text(json.dumps(records,indent=2),encoding='utf-8')
  report=import_closure(rt)
  (out/'runtime-audit.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
  return report
 finally:shutil.rmtree(tmp)
def stage_vendor(source,out):
 vendor=source.parent/'vendor'
 if not vendor.exists():return
 manifest=vendor/'VENDOR-MANIFEST.json'
 if not manifest.is_file() or manifest.is_symlink():raise RuntimeError('Verified vendor manifest missing')
 lock=json.loads(manifest.read_text())
 approved={'Ascii85','afm','hashery','pdf-reader','ttfunk'}
 names=set()
 for p in vendor.rglob('*'):
  if p.is_symlink():raise RuntimeError('Symlink in vendor')
  if not p.is_file():continue
  n=p.relative_to(vendor).as_posix()
  if n=='VENDOR-MANIFEST.json':continue
  parts=safe_member(n).parts
  if n!='PROVENANCE.json' and not (len(parts)>=2 and parts[0] in approved and (parts[1]=='lib' and len(parts)>2 or len(parts)==2 and parts[1] in ('LICENSE','LICENSE.txt','COPYING','MIT-LICENSE','NOTICE.txt'))):
   raise RuntimeError('Unapproved vendor payload: '+n)
  row=lock.get(n)
  if not row or row['bytes']!=p.stat().st_size or row['sha256']!=sha(p):raise RuntimeError('Vendor provenance mismatch: '+n)
  names.add(n)
 if names!=set(lock):raise RuntimeError('Vendor incomplete')
 dest=out/'vendor'
 shutil.copytree(vendor,dest,dirs_exist_ok=True)
 actual={p.relative_to(dest).as_posix() for p in dest.rglob('*') if p.is_file()}
 if actual!=names|{'VENDOR-MANIFEST.json'}:raise RuntimeError('Unexpected stale vendor payload; use clean stage')
def stage_ui(out,flavor,source,go):
 if not (source/'app.rb').is_file():raise RuntimeError('Final native app.rb not yet available')
 if flavor=='orbis' and any(out.glob('private_*.rb')):raise RuntimeError('Private flavor file found in Orbis staging; use a clean Orbis directory')
 report=import_closure(out/'runtime')
 if report['missing'] or report['missingBundledImportSymbols']:raise RuntimeError('Portable runtime dependencies incomplete')
 for p in source.glob('*.rb'):
  if p.is_file() and not p.is_symlink() and not (flavor=='orbis' and p.name.startswith('private_')):shutil.copy2(p,out/p.name)
 brand='Orbis' if flavor=='orbis' else 'Mirandesk'
 (out/'assets').mkdir(exist_ok=True)
 for old in ('monogram.png','monogram.svg'):
  p=out/'assets'/old
  if p.is_file():p.unlink()
 assets_project=PROJECT if flavor=='orbis' else WORKSPACE/'mirandesk'
 shared_assets=WORKSPACE/'ruby-desktop'/'assets'
 for name in ('JetBrainsMono-Regular.ttf','JetBrainsMono-LICENSE.txt',flavor+'-logo.png'):
  shutil.copy2(shared_assets/name,out/'assets'/name)
 shutil.copy2(shared_assets/(brand+'.ico'),out/'assets'/(brand+'.ico'))
 if flavor=='orbis':
  font_dir=shared_assets/'fonts';manifest=json.loads((font_dir/'FONT-MANIFEST.json').read_text());target=out/'assets'/'fonts';target.mkdir(exist_ok=True)
  for name,meta in manifest.items():
   src=font_dir/name
   if not re.fullmatch(r'[A-Za-z0-9-]+[.](?:ttf|txt)',name) or not src.is_file() or src.is_symlink() or src.stat().st_size!=meta['bytes'] or sha(src)!=meta['sha256']:raise RuntimeError('Unverified font asset '+name)
   shutil.copy2(src,target/name)
  shutil.copy2(font_dir/'FONT-MANIFEST.json',target/'FONT-MANIFEST.json')
 qr=source/'QRCode-LICENSE.txt'
 if not qr.is_file():raise RuntimeError('QRCode license missing from source')
 shutil.copy2(qr,out/'QRCode-LICENSE.txt')
 stage_vendor(source,out)
 # Independent optional WebView2 helper; the Ruby/wx runtime itself remains
 # native and browser-free. Include only the pinned helper payload.
 browser=HERE/'quick-browser';browser_lock=json.loads((browser/'LOCK.json').read_text())
 browser_out=out/'quick-browser';browser_out.mkdir(exist_ok=True)
 for name,meta in browser_lock.items():
  src=browser/'payload'/name
  if not re.fullmatch(r'[A-Za-z0-9_.-]+',name) or not src.is_file() or src.is_symlink() or src.stat().st_size!=meta['bytes'] or sha(src)!=meta['sha256']:raise RuntimeError('Unverified quick browser file '+name)
  shutil.copy2(src,browser_out/name)
 if {p.name for p in browser_out.iterdir()}!=set(browser_lock):raise RuntimeError('Unexpected quick browser payload')
 bridge=assets_project/'desktop'/'out'/(brand+'-AI-Bridge.exe')
 if not bridge.is_file() or sha(bridge)!=BRIDGE_PINS[flavor]:raise RuntimeError('Verified flavor-specific AI bridge missing or changed')
 shutil.copy2(bridge,out/bridge.name)
 if flavor=='orbis':
  companion=PROJECT/'native-desktop'/'staging'/'OrbisHost.exe'
  if not companion.is_file() or sha(companion)!=HOST_SHA:raise RuntimeError('Verified native 1.1.15 companion missing or hash changed')
  shutil.copy2(companion,out/'OrbisHost.exe')
  (out/'README.txt').write_text('Orbis nativo Ruby. Extraia a pasta inteira, depois execute Orbis.exe. O servidor local continua ativo ao fechar a interface; use a opção de encerramento para desligá-lo. A pasta de trabalho permanece no seu perfil Windows ou NAS configurado. Não desative os avisos de segurança do Windows.\n',encoding='utf-8')
 else:
  (out/'README.txt').write_text('Mirandesk nativo Ruby. Extraia a pasta inteira, depois execute Mirandesk.exe. Use sua configuração existente; não contém as credenciais do Orbis.\n',encoding='utf-8')
 manifest={p.relative_to(out).as_posix():sha(p) for p in sorted(out.rglob('*')) if p.is_file() and p.name not in ('package-manifest.json','Orbis.exe','Mirandesk.exe')}
 raw=json.dumps(manifest,separators=(',',':'),sort_keys=True).encode()
 (out/'package-manifest.json').write_bytes(raw)
 digest=hashlib.sha256(raw).hexdigest()
 env=dict(os.environ,GOOS='windows',GOARCH='amd64',CGO_ENABLED='0',GOTOOLCHAIN='local')
 with tempfile.TemporaryDirectory(prefix='orbis-ruby-launcher-') as builddir:
  builddir=Path(builddir)
  shutil.copy2(HERE/'go.mod',builddir/'go.mod')
  shutil.copy2(HERE/'cmd'/'launcher'/'main_windows.go',builddir/'main_windows.go')
  # Existing independently verified brand resource, no cross-flavor icon.
  resource=assets_project/'desktop'/'cmd'/'launcher'/'resource_windows_amd64.syso'
  if not resource.is_file():raise RuntimeError("Original launcher icon resource missing")
  add_display_name(resource,builddir/resource.name,brand)
  subprocess.run([go,'build','-buildvcs=false','-trimpath',f'-ldflags=-s -w -H windowsgui -X main.flavor={flavor} -X main.manifestSHA={digest}','-o',str(out/(brand+'.exe')),'.'],cwd=builddir,env=env,check=True)
 print('Launcher',out/(brand+'.exe'),sha(out/(brand+'.exe')))
def main():
 ap=ArgumentParser();ap.add_argument('--toolchain',type=Path,default=Path('/tmp/ruby-native-toolchain'));ap.add_argument('--output',type=Path);ap.add_argument('--flavor',choices=['orbis','mirandesk'],default='orbis');ap.add_argument('--source',type=Path,default=WORKSPACE/'ruby-desktop'/'src');ap.add_argument('--go',default=str(WORKSPACE/'mirandesk'/'desktop'/'toolchain'/'go'/'bin'/'go'));ap.add_argument('--prepare-only',action='store_true');ap.add_argument('--existing-runtime',action='store_true');ap.add_argument('--zip',type=Path,help='Create portable ZIP after final staging (never upload)')
 a=ap.parse_args();out=(a.output or HERE/'staging'/('Orbis' if a.flavor=='orbis' else 'Mirandesk')).resolve()
 report=import_closure(out/'runtime') if a.existing_runtime else prepare_runtime(a.toolchain,out)
 (out/'runtime-audit.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
 print(json.dumps(report,indent=2))
 if report['missing'] or report['missingBundledImportSymbols']:
  print('NOT A RUNNABLE PACKAGE: required signed runtime DLLs missing.',file=sys.stderr)
  if not a.prepare_only:sys.exit(2)
 if not a.prepare_only:
  stage_ui(out,a.flavor,a.source.resolve(),a.go)
  if a.zip:
   dest=a.zip.resolve()
   if dest==out or out in dest.parents:raise RuntimeError('ZIP must be outside package root')
   if dest.exists():raise RuntimeError('Refusing to overwrite existing ZIP')
   dest.parent.mkdir(parents=True,exist_ok=True)
   with zipfile.ZipFile(dest,'x',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for p in sorted(out.rglob('*')):
     if p.is_file():z.write(p,p.relative_to(out.parent).as_posix())
   print('Portable ZIP',dest,sha(dest))
if __name__=='__main__':main()
