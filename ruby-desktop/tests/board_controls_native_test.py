"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));flavor=os.environ.get('FILE_FLAVOR','mirandesk');brand='Orbis' if flavor=='orbis' else 'Mirandesk';repo='orbis-public' if flavor=='orbis' else 'mirandesk';display=os.environ.get('FILE_DISPLAY','197');ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],env={**os.environ,'TEST_GUI':'1'},check=True)
  read_only=os.environ.get('BOARD_READ_ONLY')=='1'
  login_token=token
  if read_only:
   sess=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token})))
   sid=sess['spaces'][0]['id'];body={'spaceId':sid,'label':'Reader fixture','role':'read'}
   login_token=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=space_token',headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=json.dumps(body).encode())))['token']
  (d/'language.json').write_text('{"locale":"pt"}');geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':login_token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-board-controls-{flavor}.log','wb') as log:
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
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name',(f'^{brand} · 2[.]0[.]5$' if flavor=='orbis' else f'^{brand} · 2[.]0[.]0-preview[.][0-9]+$')],env=env,text=True).splitlines()[0]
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
      for _ in range(75):
       if fn():return
       time.sleep(.15)
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root',f'/tmp/board-control-{flavor}-failure.png'],check=False);print('DEBUG',read(),flush=True);raise AssertionError(msg)
     x('windowsize',win,1600,1300);time.sleep(1)
     if read_only:
      nav('boards');wait_pred(lambda:len(read().get('boardItems',{}))>=2,'reader board visible')
      image=next(i for i in state()['boardItems'] if i['kind']=='image')
      r=read()['boardItems'][image['id']];c=center(r);drag(c,(c[0]+80,c[1]+55))
      assert next(i for i in state()['boardItems'] if i['id']==image['id'])==image
      assert read().get('boardHandles')=={},read().get('boardHandles')
      pan0=read()['boardPan'];x('keydown','space');time.sleep(.2)
      try:drag(c,(c[0]+60,c[1]+40))
      finally:x('keyup','space')
      wait_pred(lambda:read()['boardPan']!=pan0,'reader canvas pan')
      assert next(i for i in state()['boardItems'] if i['id']==image['id'])==image
      print('PASS read-only member cannot resize or move item, but can pan canvas',flush=True)
      raise SystemExit(0)
     notes=state()['notes'];target=next(n for n in notes if n['title']=='Pesquisa de mapas')
     nav('graph');wait_pred(lambda:len(read().get('graphNodes',{}))>=2,'graph nodes rendered')
     fill(read()['graphSearch'],'Pesquisa');wait_pred(lambda:set(read().get('graphNodes',{}))=={target['id']},'graph filtered')
     zoom0=read()['graphZoom'];r=read()['graphPanel'];x('mousemove',r[0]+r[2]//2,r[1]+r[3]//2,'click',4);wait_pred(lambda:read()['graphZoom']>zoom0,'graph wheel zoom')
     pan0=read()['graphPan'];drag((r[0]+r[2]-100,r[1]+r[3]-100),(r[0]+r[2]-145,r[1]+r[3]-130));wait_pred(lambda:read()['graphPan']!=pan0,'graph background drag')
     bclick('Centralizar');wait_pred(lambda:read()['graphZoom']==1.0,'graph center reset')
     click(read()['graphNodes'][target['id']]);wait_pred(lambda:read().get('noteEditor',{}).get('title')==target['title'],'graph node opens actual note')
     print('PASS graph filter, wheel zoom, pan, reset and navigation',flush=True)
     nav('boards');wait_pred(lambda:len(read().get('boardItems',{}))>=2,'board items drawn')
     items=state()['boardItems'];image=next(i for i in items if i['kind']=='image');text_item=next(i for i in items if i['kind']=='text')
     r=read()['boardItems'][image['id']];c=center(r);drag(c,(c[0]+105,c[1]+75))
     wait_pred(lambda:any(i['id']==image['id'] and abs(i['x']-image['x']-105)<=2 and abs(i['y']-image['y']-75)<=2 for i in state()['boardItems']),'board move persisted')
     wait_pred(lambda:set(read().get('boardHandles',{}))=={'nw','ne','sw','se'},'four image handles')
     def live(id):return next(i for i in state()['boardItems'] if i['id']==id)
     def geom(i):return {k:i[k] for k in ('x','y','w','h')}
     for corner,(sx,sy) in [('nw',(-1,-1)),('ne',(1,-1)),('sw',(-1,1)),('se',(1,1))]:
      old=live(image['id']);time.sleep(.6);handle=read()['boardHandles'][corner];drag(handle,(handle[0]+sx*28,handle[1]+sy*19))
      wait_pred(lambda:geom(live(image['id']))!=geom(old),'resize '+corner)
      now=live(image['id']);assert abs(now['w']/now['h']-old['w']/old['h'])<.035,(corner,old,now)
      assert (abs(now['x']+now['w']-old['x']-old['w'])<=1 if sx<0 else now['x']==old['x']), (corner,old,now)
      assert (abs(now['y']+now['h']-old['y']-old['h'])<=1 if sy<0 else now['y']==old['y']), (corner,old,now)
     print('PASS four image corners, opposite anchor and aspect persisted in real API',flush=True)
     time.sleep(.7);old=live(image['id']);pan0=read()['boardPan'];r=read()['boardItems'][image['id']];c=center(r)
     x('keydown','space');time.sleep(.2)
     try:drag(c,(c[0]+65,c[1]+45))
     finally:x('keyup','space')
     wait_pred(lambda:read()['boardPan']!=pan0,'space pan canvas over actual image')
     assert geom(live(image['id']))==geom(old),('space drag changed item',old,live(image['id']))
     print('PASS Space + drag pans canvas over image, no server item movement',flush=True)
     z=read()['boardZoom'];x('key','ctrl+equal');wait_pred(lambda:read()['boardZoom']>z,'Ctrl plus zoom')
     x('key','ctrl+minus');wait_pred(lambda:abs(read()['boardZoom']-z)<.001,'Ctrl minus zoom')
     print('PASS Ctrl + and Ctrl - canvas zoom',flush=True)
     time.sleep(1.2);bclick('Trazer à frente');wait_pred(lambda:next(i for i in state()['boardItems'] if i['id']==image['id'])['z']>text_item['z'],'board front persisted')
     time.sleep(.8);r=read()['boardItems'][text_item['id']];click([r[0]+r[2]-18,r[1]+15,12,12]);wait_pred(lambda:read().get('boardSelected')==text_item['id'],'select text item')
     old=live(text_item['id']);handle=read()['boardHandles']['ne'];drag(handle,(handle[0]+65,handle[1]-10));wait_pred(lambda:live(text_item['id'])['w']>old['w']+50,'text free resize')
     now=live(text_item['id']);assert now['h']<=old['h']+15 and now['x']==old['x'] and now['y']+now['h']==old['y']+old['h'],(old,now)
     print('PASS text item four-handle free resize',flush=True)
     time.sleep(1.4);r=read()['boardPanel'];z0=read()['boardZoom'];bottom=min(r[1]+r[3],read()['panels']['boards'][1]+read()['panels']['boards'][3])
     x('mousemove',r[0]+r[2]-100,bottom-100,'click',4);time.sleep(.6)
     if read()['boardZoom']<=z0:
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root','/tmp/ruby-board-wheel-failure.png'],check=True);print('DEBUG wheel',read(),flush=True)
     wait_pred(lambda:read()['boardZoom']>z0,'board wheel zoom')
     bclick('Reset');time.sleep(.8)
     if read()['boardZoom']!=1.0:
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root','/tmp/ruby-board-reset-failure.png'],check=True);print('DEBUG reset',read(),flush=True)
     wait_pred(lambda:read()['boardZoom']==1.0,'board reset')
     print('PASS board move, resize, layer, zoom and reset',flush=True)
     r=read()['boardPanel'];bottom=min(r[1]+r[3],read()['panels']['boards'][1]+read()['panels']['boards'][3]);x('mousemove',r[0]+r[2]-120,bottom-100);bclick('＋ Texto')
     wait_pred(lambda:'text' in read().get('formFields',{}),'board text form')
     dialog=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Adicionar texto$'],env=env,text=True).splitlines()[0];x('windowfocus',dialog);fill(read()['formFields']['text'],'Nova anotacao no quadro');bclick('Salvar',True)
     wait_pred(lambda:any(i.get('text')=='Nova anotacao no quadro' for i in state()['boardItems']),'board text added')
     print('PASS board text add',flush=True)
     # Real clipboard ownership through a second wx app on the synthetic display.
     from PIL import Image
     png=d/'clip.png';Image.new('RGB',(128,64),(200,55,35)).save(png)
     clip=d/'clipboard.rb';clip.write_text("require 'wx/core'; Wx::App.run do; @f=Wx::Frame.new(nil,Wx::ID_ANY,'Clipboard fixture'); @f.set_size(1750,20,100,100); @f.show(true); Wx::Clipboard.open{|cb| puts cb.set_data(Wx::BitmapDataObject.new(Wx::Bitmap.new(Wx::Image.new(ENV.fetch('CLIPBOARD_FIXTURE_IMAGE')))))}; true; end")
     cb_log=open('/tmp/ruby-clipboard-provider.log','wb');cb=subprocess.Popen([ruby,str(clip)],env={**env,'CLIPBOARD_FIXTURE_IMAGE':str(png)},stdout=cb_log,stderr=cb_log)
     try:
      time.sleep(.8);assert cb.poll() is None,'clipboard provider exited';x('windowfocus',win);r=read()['boardPanel'];bottom=min(r[1]+r[3],read()['panels']['boards'][1]+read()['panels']['boards'][3]);x('mousemove',r[0]+r[2]-150,bottom-100,'click',1,'key','ctrl+v')
      wait_pred(lambda:len([i for i in state()['boardItems'] if i['kind']=='image'])>=2,'real clipboard image')
      created=max([i for i in state()['boardItems'] if i['kind']=='image'],key=lambda i:i['z']);assert [created['w'],created['h']]==[128,64],created
      print('PASS board clipboard image and aspect',flush=True)
     finally:
      if cb.poll() is None:cb.terminate();cb.wait()
      cb_log.close()
    finally:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
