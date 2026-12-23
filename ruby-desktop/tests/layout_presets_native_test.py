"""Real native preset dialog persistence and restoring duplicate Chat windows."""
import json,os,pathlib,secrets,socket,subprocess,tempfile,time,urllib.request
from hashlib import sha256
here=pathlib.Path(__file__).resolve().parent
root=pathlib.Path(os.environ['ORBIS_TEST_ROOT']);ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];php_root=root/'mandelbind-player/web/testing/php-local/local'
php=php_root/'usr/bin/php8.4';lib=php_root/'usr/lib/x86_64-linux-gnu';display=os.environ.get('PRESET_TEST_DISPLAY','195')
def wait(fn,msg,steps=100):
  for _ in range(steps):
    try:
      if fn():return
    except (FileNotFoundError,KeyError,StopIteration,subprocess.CalledProcessError,json.JSONDecodeError):pass
    time.sleep(.1)
  raise AssertionError(msg)
with tempfile.TemporaryDirectory() as tmp:
  d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/'orbis-public/server/public/api.php').read_bytes());(d/'data').mkdir()
  token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
  url=f'http://127.0.0.1:{port}/'
  server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
    def request(action,space='',body=None):
      data=None if body is None else json.dumps(body).encode()
      return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=data)))
    for _ in range(60):
      try:request('session');break
      except OSError:time.sleep(.1)
    subprocess.run([ruby,str(here/'api_test.rb'),url,token,'orbis'],check=True)
    sp=request('session')['spaces'][0]['id'];room_a=secrets.token_hex(16);room_b=secrets.token_hex(16)
    request('chat_channels',sp,{'channels':[{'id':'general','title':'Geral','restricted':False,'memberIds':[]},{'id':room_a,'title':'Diretoria','restricted':True,'memberIds':[]},{'id':room_b,'title':'Produção','restricted':True,'memberIds':[]}]})
    geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':'orbis','DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'DOCK_LIFECYCLE':str(d/'close-request'),'DOCK_TRACE':'1','XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
    xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','2600x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
      time.sleep(.6)
      with open('/tmp/ruby-layout-presets-gui.log','wb') as log:
        app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
        try:
          def x(*args):subprocess.run([xdotool,*map(str,args)],env=env,check=True)
          def ids():return set(subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Orbis · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines())
          def read(path=geo):return json.loads(path.read_text())
          def center(r):return (r[0]+r[2]//2,r[1]+r[3]//2)
          def click(rect):x('mousemove',*center(rect),'click',1);time.sleep(.3)
          def kids():return sorted(d.glob('geometry.json.detached-*.json'))
          def button(path,label):return next(r for n,r in read(path)['buttons'] if n==label)
          def modal(title):return subprocess.check_output([xdotool,'search','--onlyvisible','--name','^'+title+'$'],env=env,text=True).splitlines()
          wait(lambda:geo.exists() and read().get('revision',-1)>=0,'app startup')
          win=next(iter(ids()));x('windowmove',win,0,0,'windowsize',win,850,900);time.sleep(.6)
          click(read()['nav']['chat']);wait(lambda:read().get('chatRoom')=='general','root Chat')
          paths=[geo];wins=[win]
          for i in range(2):
            previous=ids();old=set(kids());x('windowfocus',win);x('mousemove',*center(read()['nav']['chat']),'click',3);time.sleep(.4);x('key','Home','Return')
            wait(lambda:len(kids())==i+1,'new independent Chat frame created')
            child=next(iter(set(kids())-old));paths.append(child)
            wait(lambda:len(ids()-previous)==1,'new native window')
            wid=next(iter(ids()-previous));wins.append(wid);x('windowmove',wid,(i+1)*855,0,'windowsize',wid,850,900);time.sleep(.5)
            wait(lambda:read(child).get('chatRoom')=='general','fresh general room')
          for p,room in zip(paths,['general',room_a,room_b]):
            if room!='general':click(read(p)['chatRooms'][room]);wait(lambda:read(p).get('chatRoom')==room,'room selection')
          assert [read(p)['chatRoom'] for p in paths]==['general',room_a,room_b]
          # Actual button with the root, two child windows, and all three authorized rooms.
          x('windowfocus',win);click(button(geo,'▣ Layouts salvos'))
          wait(lambda:modal('Layouts salvos'),'layout dialog')
          wait(lambda:button(geo,'Salvar organização atual'),'save layout button')
          click(button(geo,'Salvar organização atual'))
          wait(lambda:modal('Salvar organização'),'naming modal')
          x('windowfocus',modal('Salvar organização')[0]);x('type','--clearmodifiers','Gestao exemplo');x('key','Return')
          wait(lambda:len(list(d.glob('layout-presets-v1/*/*/*.preset')))==1,'persisted encrypted named layout')
          x('windowfocus',modal('Layouts salvos')[0]);click(button(geo,'Fechar'));time.sleep(.5)
          # Reconfigure root, close one detached, then recall via the same button.
          x('windowfocus',win);click(read()['nav']['tasks']);wait(lambda:read()['panels'].keys()=={'tasks'},'root changed')
          (d/'close-request').write_text('detached');wait(lambda:len(ids())==2,'closed detached Chat')
          x('windowfocus',win);click(button(geo,'▣ Layouts salvos'));wait(lambda:modal('Layouts salvos'),'second layout dialog')
          wait(lambda:button(geo,'Aplicar'),'apply preset button');click(button(geo,'Aplicar'))
          wait(lambda:len(ids())==3 and read().get('chatRoom')=='general','restored main Chat and all 3 windows')
          def active_chat_rooms():
            paths=[geo]+list(d.glob('geometry.json.detached-*.json'))
            # Old debug files survive close; exclude inactive preference records.
            current=[]
            for p in paths:
              if p!=geo:
                pref=d/(p.name.split('geometry.json.')[1])
                if not pref.exists() or not json.loads(pref.read_text()).get('active'):continue
              state=read(p)
              if 'chatRoom' in state:current.append(state['chatRoom'])
            return sorted(current)
          wait(lambda:active_chat_rooms()==sorted(['general',room_a,room_b]),'three independent room selections restored')
          print('PASS real UI named save, dock change and restore of 3 distinct chat rooms and windows',flush=True)
        finally:
          app.terminate();app.wait(timeout=10)
    finally:
      xvfb.terminate();xvfb.wait(timeout=5)
  finally:
    server.terminate();server.wait(timeout=5)
