import os,tempfile,pathlib,subprocess,hashlib,secrets,socket,time,urllib.request,json,shutil
root=pathlib.Path(__file__).resolve().parents[2];php=pathlib.Path(os.environ.get('ORBIS_PHP',shutil.which('php') or 'php'));lib=os.environ.get('ORBIS_PHP_LIB','');out=pathlib.Path(os.environ.get('THEME_CAPTURE_DIR','/tmp/orbis-themes-native'));out.mkdir(exist_ok=True);display=os.environ.get('THEME_DISPLAY','98')
with tempfile.TemporaryDirectory() as temp:
 d=pathlib.Path(temp);(d/'public').mkdir();(d/'data').mkdir();shutil.copy(root/'server/public/api.php',d/'public/api.php');token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sk:sk.bind(('127.0.0.1',0));port=sk.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';srv=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(d/'public')],env={**os.environ,'LD_LIBRARY_PATH':str(lib),'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,body=None):return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action,headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=json.dumps(body).encode() if body else None),timeout=3))
  for _ in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'sun'});subprocess.run([os.environ['RUBY_BIN'],str(root/'ruby-desktop/tests/api_test.rb'),url,token,'orbis'],env={**os.environ,'TEST_GUI':'1'},check=True)
  env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'DOCK_PREF':str(d/'layout.json'),'DOCK_DEBUG':str(d/'geo.json'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','THEME_CAPTURE_DIR':str(out),'WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1440x900x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5);subprocess.run([os.environ['RUBY_BIN'],str(root/'ruby-desktop/tests/orbis_theme_fixture.rb')],env=env,check=True,timeout=100)
  finally:xvfb.terminate();xvfb.wait()
 finally:srv.terminate();srv.wait()
