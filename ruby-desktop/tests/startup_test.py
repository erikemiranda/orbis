import os,subprocess,sys,tempfile,pathlib,hashlib,secrets,socket,time,urllib.request,json
root=pathlib.Path(__file__).resolve().parents[2]
ruby=os.environ['RUBY_BIN'];p=root/'mandelbind-player/web/testing/php-local/local';php=str(p/'usr/bin/php8.4');lib=str(p/'usr/lib/x86_64-linux-gnu')
for flavor in ('mirandesk','orbis'):
 with tempfile.TemporaryDirectory() as temp:
  d=pathlib.Path(temp);(d/'server').mkdir();(d/'data').mkdir();(d/'profile').mkdir()
  source=root/('mirandesk' if flavor=='mirandesk' else 'orbis-public')/'server/public/api.php'
  (d/'server/api.php').write_bytes(source.read_bytes())
  token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  with socket.socket() as sk:sk.bind(('127.0.0.1',0));port=sk.getsockname()[1]
  url=f'http://127.0.0.1:{port}/'
  srv=subprocess.Popen([php,'-n','-S',f'127.0.0.1:{port}','-t',str(d/'server')],env={**os.environ,'LD_LIBRARY_PATH':lib,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   for _ in range(50):
    try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
    except OSError:time.sleep(.1)
   subprocess.run([ruby,str(root/'ruby-desktop/tests/api_test.rb'),url,token,flavor],check=True)
   env={**os.environ,'DISPLAY':'127.0.0.1:96','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'ORBIS_FLAVOR':flavor,'LOCALAPPDATA':str(d/'profile'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
   xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':96','-screen','0','1440x900x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
   try:
    time.sleep(.5)
    with open(f'/tmp/ruby-startup-{flavor}.log','wb') as log:
     app=subprocess.Popen([ruby,str(root/'ruby-desktop/tests/startup_fixture.rb')],env=env,stdout=log,stderr=log)
     try:
      brand='Orbis' if flavor=='orbis' else 'Mirandesk'
      for i in range(60):
       res=subprocess.run([os.environ['XDOTOOL'],'search','--onlyvisible','--name',f'^{brand} · 2.0.0-preview.3$'],env=env,capture_output=True,text=True)
       if res.returncode==0 and res.stdout.strip():break
       if app.poll() is not None:raise RuntimeError(f'{flavor} app exited')
       time.sleep(.2)
      else:raise RuntimeError(f'{flavor} main frame not visible')
      time.sleep(4)
      main=res.stdout.strip().splitlines()[0]
      result=subprocess.run([os.environ['XDOTOOL'],'getwindowgeometry','--shell',main],env=env,capture_output=True,text=True,check=True)
      geom=dict(line.split('=',1) for line in result.stdout.splitlines() if '=' in line)
      assert int(geom['WIDTH'])>=900 and int(geom['HEIGHT'])>=600,geom
      for title in ['Tour do Orbis','Atualizações','Onde deseja salvar seus dados?']:
       q=subprocess.run([os.environ['XDOTOOL'],'search','--onlyvisible','--name',f'^{title}$'],env=env,capture_output=True)
       assert q.returncode!=0, f'Modal blocked first-run main frame: {title}'
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root',f'/tmp/startup-{flavor}.png'],check=True)
      print(f'PASS actual app.rb startup: {brand} visible {geom["WIDTH"]}×{geom["HEIGHT"]}; no blocking tour or update',flush=True)
     finally:app.terminate();app.wait()
   finally:xvfb.terminate();xvfb.wait()
  finally:srv.terminate();srv.wait()
