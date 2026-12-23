"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));flavor=os.environ.get('FILE_FLAVOR','mirandesk');brand='Orbis' if flavor=='orbis' else 'Mirandesk';repo='orbis-public' if flavor=='orbis' else 'mirandesk';display=os.environ.get('FILE_DISPLAY','105');ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],env={**os.environ,'TEST_GUI':'1'},check=True)
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-files-{flavor}-native-gui.log','wb') as log:
    app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
    try:
     def x(*args):subprocess.run([xdotool,*map(str,args)],env=env,check=True)
     def read(path=geo):return json.loads(path.read_text())
     def drag(src,dst):
      x('mousemove',*src,'mousedown',1);time.sleep(.2)
      for j in range(1,13):x('mousemove',src[0]+(dst[0]-src[0])*j//12,src[1]+(dst[1]-src[1])*j//12);time.sleep(.04)
      time.sleep(.25);x('mouseup',1);time.sleep(1.3)
     def center(r):return (r[0]+r[2]//2,r[1]+r[3]//2)
     for _ in range(60):
      if geo.exists():break
      if app.poll() is not None:raise RuntimeError('Native startup failed')
      time.sleep(.2)
     time.sleep(.5)
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name',f'^{brand} · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines()[0]
     x('windowfocus',win)
     def api(action,space=''):
      return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token})))
     space=api('session')['spaces'][0]['id']
     def state():return api('state',space)
     def click(rect):x('mousemove',*center(rect),'click',1);time.sleep(.4)
     def nav(view):click(read()['nav'][view]);time.sleep(.7)
     def bclick(label,last=False):
      bs=[r for n,r in read().get('buttons',[]) if n==label]
      assert bs,('button unavailable',label,read());click(bs[-1] if last else bs[0])
     def fill(rect,value):
      click(rect);x('key','ctrl+a');x('type','--clearmodifiers',value);time.sleep(.25)
     def wait_pred(fn,msg):
      for _ in range(40):
       if fn():return
       time.sleep(.15)
      raise AssertionError(msg)




     x('windowsize',win,1500,1300);time.sleep(1)
     nav('files');wait_pred(lambda:read().get('fileView')=='list','initial list mode')
     image_ids=[f['id'] for f in state()['files'] if f['mime'].startswith('image/')]
     binary=next(f['id'] for f in state()['files'] if not f['mime'].startswith('image/'))
     assert len(image_ids)>=6
     bclick('Grade')
     for _ in range(100):
      if read().get('fileView')=='grid' and all(read().get('fileTiles',{}).get(i,{}).get('preview') for i in image_ids):break
      time.sleep(.15)
     else:raise AssertionError(('grid previews',read()))
     assert not read()['fileTiles'][binary]['preview'] and read()['fileTiles'][binary]['icon']=='BIN'
     assert 'Baixar original' in read()['fileRows'][binary] and 'Mover' in read()['fileRows'][binary] and 'Mover à lixeira' in read()['fileRows'][binary]
     print('PASS thumbnail grid renders actual six verified images, file type fallback and existing actions',flush=True)
     assert json.loads((d/'files-view.json').read_text())['mode']=='grid'
     x('windowsize',win,560,950);time.sleep(1.5)
     snap=read();pane=snap['panels']['files'];xs=[r['thumbnail'][0] for r in snap['fileRows'].values()];ys=[r['thumbnail'][1] for r in snap['fileRows'].values()]
     assert len(set(xs))<len(xs) and len(set(ys))>1,(pane,xs,ys)
     assert all(pane[0]<=r['thumbnail'][0] and r['thumbnail'][0]+r['thumbnail'][2]<=pane[0]+pane[2] for r in snap['fileRows'].values()),(pane,snap['fileRows'])
     print('PASS narrow pane wraps grid without horizontal overflow',flush=True)
     x('windowsize',win,1500,1300);time.sleep(1)
     bclick('Lista');wait_pred(lambda:read().get('fileView')=='list','switch list')
     assert not read()['fileTiles']
     assert all(i in read()['fileRows'] for i in image_ids)
     assert json.loads((d/'files-view.json').read_text())['mode']=='list'
     print('PASS restore list mode and persistence',flush=True)
    finally:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
