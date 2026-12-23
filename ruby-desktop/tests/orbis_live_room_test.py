"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ['ORBIS_TEST_ROOT']);ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'original.php').write_bytes((root/'orbis-public/server/public/api.php').read_bytes());(public/'api.php').write_text("<?php if (is_file(__DIR__.'/../delay-message') && ($_GET['action'] ?? '') === 'mutate') { $body=json_decode(file_get_contents('php://input'),true); if (($body['entity'] ?? '') === 'message') usleep(1600000); } if (is_file(__DIR__.'/../fail-message') && ($_GET['action'] ?? '') === 'mutate') { $body=json_decode(file_get_contents('php://input'),true); if (($body['entity'] ?? '') === 'message') { http_response_code(503);header('Content-Type: application/json');echo json_encode(['error'=>'Falha sintetica de mensagem']);exit; } } require __DIR__.'/original.php';");data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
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
  member=post('space_token',{'spaceId':sp,'label':'Editor de teste','role':'write'})
  def grant(allowed):
   return post('chat_channels',{'channels':[{'id':'general','title':'Geral','restricted':False,'memberIds':[]},{'id':restricted,'title':'Diretoria','restricted':True,'memberIds':[member['id']] if allowed else []}]},sp)
  grant(True)
  (d/'language.json').write_text('{"locale":"pt"}');geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:341','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':member['token'],'TEST_FLAVOR':'orbis','DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':341','-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open('/tmp/ruby-orbis-live-room-gui.log','wb') as log:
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
     wait_pred(lambda:restricted in read().get('chatRooms',{}),'private room visible to member')
     assert read()['chatRoom']=='general'
     (d/'delay-message').touch()
     fill(read()['chatInput'],'Mensagem unica com duplo clique')
     r=next(r for n,r in read()['buttons'] if n=='Enviar ↗');x('mousemove',*center(r),'click','--repeat',2,1)
     fill(read()['chatInput'],'Proxima mensagem ainda em rascunho')
     wait_pred(lambda:any(m['text']=='Mensagem unica com duplo clique' for m in state()['messages']),'first delayed send')
     (d/'delay-message').unlink();wait_pred(lambda:read().get('chatDraft')=='Proxima mensagem ainda em rascunho','next draft retained')
     assert sum(m['text']=='Mensagem unica com duplo clique' for m in state()['messages'])==1
     assert not any(m['text']=='Proxima mensagem ainda em rascunho' for m in state()['messages'])
     print('PASS double-click cannot queue duplicate and next draft stays after delayed acknowledgement',flush=True)
     fill(read()['chatInput'],'Rascunho de envio com falha')
     (d/'fail-message').touch();bclick('Enviar ↗')
     wait_pred(lambda:subprocess.run([xdotool,'search','--onlyvisible','--name','^Orbis$'],env=env,capture_output=True).returncode==0,'actual send-failure dialog')
     err=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Orbis$'],env=env,text=True).splitlines()[0];x('windowfocus',err,'key','Return');time.sleep(.7)
     (d/'fail-message').unlink()
     wait_pred(lambda:read().get('chatDraft')=='Rascunho de envio com falha','send failure draft preserved')
     assert not any(m['text']=='Rascunho de envio com falha' for m in state()['messages'])
     x('windowfocus',win);bclick('Enviar ↗');wait_pred(lambda:sum(m['text']=='Rascunho de envio com falha' for m in state()['messages'])==1,'retry succeeds exactly once')
     print('PASS send failure preserves draft and actual retry uploads one message',flush=True)
     time.sleep(.9);fill(read()['chatInput'],'Rascunho geral independente')
     grant(False)
     wait_pred(lambda:restricted not in read().get('chatRooms',{}),'room revoked while editing general')
     assert read()['chatRoom']=='general' and read().get('chatDraft')=='Rascunho geral independente',read()
     bclick('Enviar ↗');wait_pred(lambda:any(m['text']=='Rascunho geral independente' for m in state()['messages']),'preserved general draft sent')
     print('PASS live private-room removal preserves unrelated general draft, actually sent',flush=True)
     grant(True);wait_pred(lambda:restricted in read().get('chatRooms',{}),'restored access')
     time.sleep(.6);click(read()['chatRooms'][restricted]);wait_pred(lambda:read().get('chatRoom')==restricted,'private room switch')
     fill(read()['chatInput'],'Rascunho privado que nao deve vazar')
     grant(False)
     wait_pred(lambda:restricted not in read().get('chatRooms',{}),'current room revoked')
     assert read()['chatRoom']=='general' and read().get('chatDraft')=='' and read().get('chatFiles')==[],read()
     actual=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=state&space='+space,headers={'Authorization':'Bearer '+member['token']})))
     assert not any(c['id']==restricted for c in actual['chatChannels'])
     assert not any(m['text']=='Rascunho privado que nao deve vazar' for m in state()['messages'])
     print('PASS live current-room removal purges its private draft and returns to general without send',flush=True)
    finally:
     if app.poll() is None:
      app.terminate()
      try:app.wait(timeout=3)
      except subprocess.TimeoutExpired:app.kill();app.wait(timeout=3)
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
