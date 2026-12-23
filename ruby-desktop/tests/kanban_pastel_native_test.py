"""Real native GUI dialog, pastel applied to complete column, rename persisted."""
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
  d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((here.parents[1]/('orbis-public' if appname=='orbis' else appname)/'server/public/api.php').read_bytes());(d/'data').mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
  url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   def request(action='session',space=''):return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token}),timeout=1))
   for _ in range(60):
    try:request();break
    except OSError:time.sleep(.1)
   subprocess.run([ruby,str(here/'api_test.rb'),url,token,appname],check=True)
   geo=d/'geometry.json';prefs=d/'dock.json';display=str(209+idx)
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
      from PIL import Image
      w=win();x('windowmove',w,0,0,'windowsize',w,1440,900);wait(lambda:read()['workspaceRect'][2]>1000,'wide layout')
      click(read()['nav']['kanban']);wait(lambda:'todo' in read().get('kanbanTitles',{}),'kanban visible')
      click(read()['kanbanTitles']['todo']);wait(lambda:'rose' in read().get('kanbanSwatches',{}),'real color picker')
      click(read()['kanbanSwatches']['rose'])
      # Dialog has native name field. Use Tab traversal via direct focus already on name, or click its geometry.
      for _ in range(100):
       rects=[r for n,r in read().get('buttons',[]) if n=='Salvar coluna']
       if rects:break
       time.sleep(.1)
      assert rects,read()
      # Name field is immediately above the color palette, relative to swatch row.
      default=read()['kanbanSwatches']['default'];x('mousemove',default[0]+100,default[1]-59,'click',1,'key','ctrl+a');x('type','--clearmodifiers','Minha fila')
      click(rects[-1])
      space=request()['spaces'][0]['id']
      wait(lambda:request('state',space).get('kanbanColumnColors',{}).get('todo')=='rose','server persisted pastel')
      state=request('state',space)
      if appname=='orbis':assert next(c for c in state['kanbanColumns'] if c['id']=='todo')['title']=='Minha fila'
      else:assert state['kanbanColumnTitles']['todo']=='Minha fila'
      time.sleep(.7)
      # Sample the real native column away from its dark cards and rounded edges.
      col=read()['columns']['todo'];img=d/'capture.png';subprocess.run(['import','-display',env['DISPLAY'],'-window','root',str(img)],check=True)
      rgb=Image.open(img).convert('RGB').getpixel((col[0]+16,col[1]+col[3]-16));assert rgb==(246,203,212),rgb
      print('PASS',appname,'native title click, swatch selection, rename, pastel background and server persistence',flush=True)
     finally:
      if app.poll() is None:app.terminate();app.wait()
   finally:xvfb.terminate();xvfb.wait()
  finally:server.terminate();server.wait()
