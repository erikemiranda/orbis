"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ['ORBIS_TEST_ROOT']);ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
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
  def get(action,space='',code=token):
   return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code})))
  initial=get('state',sp)['kanbanColumns']
  first={'id':'11111111111111111111111111111111','title':'Backlog','kind':'todo'};second={'id':'22222222222222222222222222222222','title':'Sprint','kind':'todo'}
  seed=initial+[first,second]
  post('kanban_columns',{'columns':seed,'expectedColumns':initial,'moves':{}},sp)
  def task(title,c):
   return post('mutate',{'entity':'task','op':'upsert','item':{'title':title,'status':'todo','kanbanColumnId':c}},sp)['item']
  card1=task('Card backlog','11111111111111111111111111111111');card2=task('Card sprint','22222222222222222222222222222222');trashed=task('Card archived','11111111111111111111111111111111')
  post('mutate',{'entity':'task','op':'delete','item':{'id':trashed['id']}},sp)
  editor=post('space_token',{'spaceId':sp,'label':'Editor','role':'write'})
  try:post('kanban_columns',{'columns':seed,'expectedColumns':seed,'moves':{}},sp,editor['token']);raise AssertionError('editor must not configure')
  except urllib.error.HTTPError as e:assert e.code==403,e
  print('PASS server rejects non-owner Kanban config',flush=True)
  (d/'language.json').write_text('{"locale":"pt"}');geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:321','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':'orbis','TEST_EXPORT_DIR':str(d),'DOCK_TRACE':'1','DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':321','-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open('/tmp/ruby-kanban-config-gui.log','wb') as log:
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
      raise AssertionError((msg,read()))



     x('windowsize',win,1500,1300);time.sleep(1);nav('kanban')
     def config():return read().get('kanbanConfig',{})
     def focus_config():
      wins=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Configurar colunas$'],env=env,text=True).splitlines()
      x('windowfocus',wins[-1]);time.sleep(.3)
     def open_config():
      x('windowfocus',win)
      for attempt in range(3):
       bclick('Configurar colunas')
       for _ in range(12):
        if config().get('rows'):focus_config();return
        time.sleep(.2)
      wait_pred(lambda:config().get('rows'),'Kanban configuration dialog')
      focus_config()
     def reveal(key,col=None):
      for _ in range(40):
       time.sleep(.25)
       g=config();r=g['rows'][col][key] if col else g[key];v=g['viewport']
       if v[1]+5<=r[1]+r[3]//2<=v[1]+v[3]-5:return r
       x('mousemove',v[0]+v[2]//2,v[1]+v[3]//2,'click','--repeat',max(1,min(5,abs(r[1]-v[1])//120)),5 if r[1]>=v[1] else 4);time.sleep(.5)
      raise AssertionError(('control not visible',key,col,config()))
     def choose(rect,steps):
      x('mousemove',*center(rect),'click',1);time.sleep(.35);x('key','Home')
      for _ in range(steps):x('key','Down')
      x('key','Return');time.sleep(.6)
      assert config().get('rows'),'choice unexpectedly dismissed configuration dialog'
     def confirm_remove(col):
      click(reveal('remove',col))
      wait_pred(lambda:any(n=='Confirmar' for n,r in read().get('buttons',[])),'remove confirmation')
      bclick('Confirmar',True)
      wait_pred(lambda:bool(config().get('rows')) and col not in config()['rows'],'removed in local draft before continuing');focus_config()
     open_config()
     assert config()['rows']['11111111111111111111111111111111']['count']==2,config()
     fill(reveal('name','11111111111111111111111111111111'),'Cancelar mudanca');click(config()['cancel']);wait_pred(lambda:not config(),'cancel')
     assert state()['kanbanColumns']==seed
     print('PASS actual Cancel leaves columns and deleted card count intact',flush=True)
     open_config()
     fill(reveal('newTitle'),'Destino final');click(reveal('add'))
     wait_pred(lambda:len(config()['rows'])==len(seed)+1,'added column')
     new_id=next(i for i in config()['rows'] if i not in {c['id'] for c in seed})
     for _ in range(3):
      if list(config()['rows']).index(new_id)==len(seed)-1:break
      click(reveal('up',new_id));time.sleep(.7)
     wait_pred(lambda:list(config()['rows']).index(new_id)==len(seed)-1,'reordered new column')
     fill(reveal('name',new_id),'Destino revisado')
     # Backlog's destinations now default, newly reordered column, sprint.
     choose(reveal('dest','11111111111111111111111111111111'),2);confirm_remove('11111111111111111111111111111111')
     assert config()['rows']['22222222222222222222222222222222']['count']==3,config()
     # Now migrate all three via Sprint to the new column, not first default.
     choose(reveal('dest','22222222222222222222222222222222'),1);confirm_remove('22222222222222222222222222222222')
     assert config()['rows'][new_id]['count']==3,config()
     click(config()['save'])
     wait_pred(lambda:any(c['id']==new_id for c in state()['kanbanColumns']),'saved configuration')
     actual=state();assert actual['kanbanColumns']==initial+[{'id':new_id,'title':'Destino revisado','kind':'todo'}],actual['kanbanColumns']
     for c in [card1,card2,trashed]:
      t=next(t for t in actual['tasks'] if t['id']==c['id'])
      assert t['kanbanColumnId']==new_id and t['status']=='todo',t
      if c is trashed:assert t.get('deletedAt'),t
     print('PASS native add/reorder/rename, explicit non-first card destination, chained migration with soft-deleted task preserved',flush=True)
     time.sleep(.8);open_config()
     fill(reveal('name',new_id),'Stale override')
     current=state()['kanbanColumns'];changed=[{**c,'title':'External change'} if c['id']==new_id else c for c in current]
     post('kanban_columns',{'columns':changed,'expectedColumns':current,'moves':{}},space)
     click(config()['save']);time.sleep(1.5)
     # Actual conflict should open the native error message, not overwrite.
     wait_pred(lambda:'quadro mudou' in config().get('errorText',''),'stale conflict displayed in still-open dialog')
     assert state()['kanbanColumns']==changed,state()['kanbanColumns']
     print('PASS stale native save rejected without external overwrite',flush=True)
     click(config()['cancel']);wait_pred(lambda:not config(),'conflict cancellation')
     time.sleep(.8)
     click(read()['kanbanActions'][card1['id']]['move'])
     wait_pred(lambda:next(t for t in state()['tasks'] if t['id']==card1['id'])['kanbanColumnId']==initial[0]['id'],'last column advances to first')
     time.sleep(1);click(read()['kanbanActions'][card1['id']]['move'])
     wait_pred(lambda:next(t for t in state()['tasks'] if t['id']==card1['id'])['status']=='doing','next column advances')
     print('PASS direct next-column action matches original and wraps to first',flush=True)
    finally:
     if app.poll() is None:
      app.terminate()
      try:app.wait(timeout=3)
      except subprocess.TimeoutExpired:app.kill();app.wait(timeout=3)
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
