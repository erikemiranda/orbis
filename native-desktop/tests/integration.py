import os,sys,tempfile,subprocess,hashlib,time,pathlib,secrets,socket,urllib.request
root=pathlib.Path(__file__).resolve().parents[2]
php=os.environ['ORBIS_TEST_PHP'];lib=os.environ['ORBIS_TEST_PHP_LIB'];dotnet=os.environ['DOTNET_BIN']
sources=[('orbis',root/'server/public/api.php' if (root/'server/public/api.php').is_file() else root/'orbis-public/server/public/api.php')]
if (root/'mirandesk/server/public/api.php').is_file():sources.append(('mirandesk',root/'mirandesk/server/public/api.php'))
for flavor,api_source in sources:
 with tempfile.TemporaryDirectory() as directory:
  d=pathlib.Path(directory);p=d/'public';p.mkdir();(p/'api.php').write_bytes(api_source.read_bytes());(d/'data').mkdir()
  token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
  url=f'http://127.0.0.1:{port}/'
  env={**os.environ,'LD_LIBRARY_PATH':lib,'ORBIS_CONFIG':str(cfg),'MIRANDESK_CONFIG':str(cfg)}
  process=subprocess.Popen([php,'-n','-S',f'127.0.0.1:{port}','-t',str(p)],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   for _ in range(40):
    try:
     req=urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token});urllib.request.urlopen(req).close();break
    except OSError:time.sleep(.1)
   print(flavor,flush=True);subprocess.run([dotnet,'run','--project',str(root/'native-desktop/tests/NativeApiTests.csproj'),'--',url,token,flavor],check=True)
  finally:process.terminate();process.wait()
