"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=here.parents[2];ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/'orbis-public/server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,'orbis'],check=True)
  def post(action,body,space='',code=token):
   return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=json.dumps(body).encode())))
  sp=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token})))['spaces'][0]['id']
  restricted=secrets.token_hex(16);post('chat_channels',{'channels':[{'id':'general','title':'Geral','restricted':False,'memberIds':[]},{'id':restricted,'title':'Diretoria','restricted':True,'memberIds':[]}]},sp)
  reader=post('space_token',{'spaceId':sp,'label':'Leitor','role':'read'})['token']
  (d/'language.json').write_text('{"locale":"pt"}');geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:470','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':'orbis','DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':470','-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open('/tmp/ruby-orbis-chat-gui.log','wb') as log:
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
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Orbis · 2[.]0[.]5$'],env=env,text=True).splitlines()[0]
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



     x('windowsize',win,1500,1300);time.sleep(1);nav('chat')
     wait_pred(lambda:restricted in read().get('chatRooms',{}),'private room visible to owner')
     click(read()['chatRooms'][restricted]);wait_pred(lambda:read().get('chatRoom')==restricted,'room switch')
     fill(read()['chatInput'],'Mensagem privada sintetica');bclick('Enviar ↗')
     wait_pred(lambda:any(m['text']=='Mensagem privada sintetica' and m['channelId']==restricted for m in state()['messages']),'private send')
     time.sleep(.8);from PIL import Image
     png=d/'privada.png';Image.new('RGB',(80,55),(23,180,194)).save(png)
     bclick('+ Arquivo');time.sleep(.8);dlg=subprocess.check_output([xdotool,'search','--onlyvisible','--name','Escolher arquivos'],env=env,text=True).splitlines()[0];x('windowfocus',dlg,'key','ctrl+l');x('type','--clearmodifiers',str(png));x('key','Return');time.sleep(.8)
     if not any(f['filename']=='privada.png' for f in state()['files']):x('key','Return')
     wait_pred(lambda:any(f['filename']=='privada.png' for f in state()['files']),'private upload')
     f=next(f for f in state()['files'] if f['filename']=='privada.png');assert f['channelId']==restricted,f
     wait_pred(lambda:f['id'] in (read().get('chatFiles') or []),'attachment selection')
     x('windowfocus',win);fill(read()['chatInput'],'Anexo privado de teste');bclick('Enviar ↗')
     wait_pred(lambda:any(f['id'] in m.get('fileIds',[]) and m['channelId']==restricted for m in state()['messages']),'private attachment message')
     time.sleep(.9);click(read()['chatRooms']['general']);wait_pred(lambda:read().get('chatRoom')=='general','back to general')
     fill(read()['chatInput'],'Mensagem geral');bclick('Enviar ↗')
     wait_pred(lambda:any(m['text']=='Mensagem geral' and m['channelId']=='general' for m in state()['messages']),'general message')
     print('PASS private and general room switch, real image upload, send with scoped channel',flush=True)
     # Real compact selector, preserving an unsent draft on Cancel and
     # clearing only after separately confirmed room switch. No cross-send.
     x('windowsize',win,900,540);time.sleep(3)
     wait_pred(lambda:bool(read().get('chatSelector')),'compact native room selector')
     fill(read()['chatInput'],'Rascunho privado do teste');wait_pred(lambda:read().get('chatDraft')=='Rascunho privado do teste','native compact draft present')
     def select_private():
      click(read()['chatSelector']);time.sleep(.3);x('key','Escape');time.sleep(.15);x('key','Down');time.sleep(.6)
     select_private();print('COMPACT room/draft',read().get('chatRoom'),read().get('chatDraft'),flush=True);wait_pred(lambda:any(k=='Cancelar' for k,r in read().get('buttons',[])),'draft discard confirmation')
     bclick('Cancelar',True);wait_pred(lambda:read().get('chatRoom')=='general' and read().get('chatDraft')=='Rascunho privado do teste','cancel keeps room and exact draft')
     assert not any(m['text']=='Rascunho privado do teste' for m in state()['messages'])
     select_private();wait_pred(lambda:any(k=='Confirmar' for k,r in read().get('buttons',[])),'repeat discard confirmation')
     bclick('Confirmar',True);wait_pred(lambda:read().get('chatRoom')==restricted and read().get('chatDraft')=='','confirmed compact switch clears exact draft')
     fill(read()['chatInput'],'Mensagem seletor compacto');bclick('Enviar ↗');wait_pred(lambda:any(m['text']=='Mensagem seletor compacto' and m['channelId']==restricted for m in state()['messages']),'compact private send')
     assert not any(m['text']=='Rascunho privado do teste' for m in state()['messages'])
     print('PASS compact room selector preserves draft on cancel; confirmed switch and private send remain scoped',flush=True)

     member=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=state&space='+space,headers={'Authorization':'Bearer '+reader})))
     assert not any(c['id']==restricted for c in member['chatChannels']) and not any(m.get('channelId')==restricted for m in member['messages']) and not any(x['id']==f['id'] for x in member['files']),member
     assert any(m['text']=='Mensagem geral' for m in member['messages'])
     print('PASS isolated real read-only token cannot see private room, messages or attachments',flush=True)
    finally:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
