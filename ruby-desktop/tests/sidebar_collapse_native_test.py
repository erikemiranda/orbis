"""Real UI clicks, persisted layout and sidebar state, native GTK test."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
root=pathlib.Path(os.environ['ORBIS_TEST_ROOT']);here=pathlib.Path(__file__).resolve().parent;ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
def wait(fn, msg):
 for _ in range(100):
  try:
   if fn():return
  except (FileNotFoundError,json.JSONDecodeError,KeyError,subprocess.CalledProcessError):pass
  time.sleep(.12)
 raise AssertionError(msg)
for idx,appname in enumerate(['mirandesk','orbis']):
 with tempfile.TemporaryDirectory() as tmp:
  d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/('orbis-public' if appname=='orbis' else appname)/'server/public/api.php').read_bytes());(d/'data').mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
  url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   def request():return urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1)
   for _ in range(60):
    try:request().close();break
    except OSError:time.sleep(.1)
   subprocess.run([ruby,str(here/'api_test.rb'),url,token,appname],check=True)
   geo=d/'geometry.json';prefs=d/'dock.json';display=str(205+idx)
   env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':appname,'DOCK_PREF':str(prefs),'DOCK_DEBUG':str(geo),'DOCK_LIFECYCLE':str(d/'close'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets'/f'{appname}-logo.png')}
   xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','2000x1100x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
   try:
    time.sleep(.6)
    with open('/tmp/sidebar-native-'+appname+'.log','wb') as log:
     def x(*args):subprocess.run([xdotool,*map(str,args)],env=env,check=True)
     def read():return json.loads(geo.read_text())
     def click(r):x('mousemove',r[0]+r[2]//2,r[1]+r[3]//2,'click',1);time.sleep(.4)
     def launch():
      if geo.exists():geo.unlink()
      process=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
      wait(lambda:geo.exists() and read().get('revision',-1)>=0,'native startup')
      return process
     def win():return subprocess.check_output([xdotool,'search','--onlyvisible','--name','^'+appname.capitalize()+' · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines()[0]
     app=launch()
     try:
      w=win();x('windowmove',w,0,0,'windowsize',w,1920,1080);wait(lambda:read()['workspaceRect'][2]>1600,'wide layout')
      initial=read();assert initial['sidebarVisible'] and initial['sidebarToggle']
      click(initial['nav']['tasks']);wait(lambda:read()['focus']=='tasks','focus tasks')
      r=read()['nav']['notes'];p=read()['workspaceRect'];sx,sy=r[0]+r[2]//2,r[1]+r[3]//2;ex,ey=p[0]+p[2]-10,p[1]+p[3]//2
      x('mousemove',sx,sy,'mousedown',1);time.sleep(.2)
      for j in range(1,16):x('mousemove',sx+(ex-sx)*j//15,sy+(ey-sy)*j//15);time.sleep(.035)
      x('mouseup',1);wait(lambda:set(read()['panels'])=={'tasks','notes'},'split actual panels')
      initial=read();click(initial['sidebarToggle']);wait(lambda:not read()['sidebarVisible'],'collapsed desktop')
      after=read();assert initial['focus']==after['focus'] and initial['tree']==after['tree'],(initial['tree'],after['tree']);assert after['workspaceRect'][2]-initial['workspaceRect'][2]>=200
      click(after['sidebarToggle']);wait(lambda:read()['sidebarVisible'],'reopened desktop');assert read()['tree']==initial['tree']
      click(read()['sidebarToggle']);wait(lambda:json.loads(prefs.read_text())['sidebar_collapsed'] is True,'persisted collapse')
      x('windowsize',w,640,700);wait(lambda:not read()['sidebarVisible'],'compact hidden')
      click(read()['sidebarToggle']);wait(lambda:read()['sidebarVisible'],'portrait overlay opens')
      click(read()['nav']['notes']);wait(lambda:not read()['sidebarVisible'],'portrait overlay closes after navigation')
      x('windowsize',w,960,540);wait(lambda:not read()['sidebarVisible'] and read()['workspaceRect'][2]>=930,'wide preference after return')
      (d/'close').write_text('root');app.wait(timeout=8)
      app=launch();wait(lambda:not read()['sidebarVisible'] and read()['sidebarToggle'],'restored collapsed on restart')
      print('PASS',appname,'real GUI collapse, split/tree/focus preserved, portrait overlay and local restart',flush=True)
     finally:
      if app.poll() is None:app.terminate();app.wait()
   finally:xvfb.terminate();xvfb.wait()
  finally:server.terminate();server.wait()
