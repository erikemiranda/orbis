import os, sys, subprocess,tempfile,pathlib,hashlib,secrets,socket,time,urllib.request,json
root=pathlib.Path(__file__).resolve().parents[2]
ruby=os.environ['RUBY_BIN'];p=root/'mandelbind-player/web/testing/php-local/local';php=str(p/'usr/bin/php8.4');lib=str(p/'usr/lib/x86_64-linux-gnu')
for flavor in ('mirandesk','orbis'):
 with tempfile.TemporaryDirectory() as temp:
  d=pathlib.Path(temp);(d/'server').mkdir();(d/'data').mkdir()
  source=root/('mirandesk' if flavor=='mirandesk' else 'orbis-public')/'server/public/api.php'
  (d/'server/api.php').write_bytes(source.read_bytes())
  token=secrets.token_urlsafe(32)
  cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  with socket.socket() as sk:sk.bind(('127.0.0.1',0));port=sk.getsockname()[1]
  url=f'http://127.0.0.1:{port}/'
  srv=subprocess.Popen([php,'-n','-S',f'127.0.0.1:{port}','-t',str(d/'server')],env={**os.environ,'LD_LIBRARY_PATH':lib,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   for _ in range(50):
    try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
    except OSError:time.sleep(.1)
   print('Testing',flavor,flush=True)
   subprocess.run([ruby,str(root/'ruby-desktop/tests/api_test.rb'),url,token,flavor],check=True)
   if os.environ.get('TEST_GUI')=='1' and flavor=='mirandesk':
    env={**os.environ,'DISPLAY':'127.0.0.1:93','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(d/'geometry.json'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_GUI_SMOKE':'1','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/mirandesk-logo.png')}
    xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':93','-screen','0','1440x900x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
     time.sleep(.5)
     with open('/tmp/ruby-real-gui.log','wb') as log:
      app=subprocess.Popen([ruby,str(root/'ruby-desktop/tests/real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
      try:
       for _ in range(60):
        if (d/'geometry.json').exists():break
        if app.poll() is not None:raise RuntimeError('GUI startup exited')
        time.sleep(.15)
       time.sleep(1);subprocess.run([sys.executable,str(root/'ruby-desktop/tests/gesture_test.py')],env=env,check=True)
      finally:app.terminate();app.wait()
     (d/'dock.json').write_text(json.dumps({'tree':{'view':'kanban'},'focus':'kanban'}));(d/'geometry.json').unlink(missing_ok=True)
     with open('/tmp/ruby-kanban-gui.log','wb') as log:
      app=subprocess.Popen([ruby,str(root/'ruby-desktop/tests/real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
      try:
       for _ in range(60):
        if (d/'geometry.json').exists():break
        if app.poll() is not None:raise RuntimeError('Kanban fixture exited')
        time.sleep(.15)
       time.sleep(1);subprocess.run([sys.executable,str(root/'ruby-desktop/tests/kanban_test.py')],env=env,check=True)
      finally:app.terminate();app.wait()
    finally:xvfb.terminate();xvfb.wait()
  finally:srv.terminate();srv.wait()
