"""Targeted GUI test for shared desktop refinements; isolated PHP and dummy identities."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request,sys
root=pathlib.Path(__file__).resolve().parents[2];ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu';flavor=sys.argv[1] if len(sys.argv)>1 else 'mirandesk';brand='Orbis' if flavor=='orbis' else 'Mirandesk';display=':181' if flavor=='orbis' else ':182'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();source=root/('orbis-public' if flavor=='orbis' else 'mirandesk')/'server/public/api.php';(public/'original.php').write_bytes(source.read_bytes());(public/'api.php').write_text("<?php if (is_file(__DIR__.'/../fail-note') && ($_GET['action'] ?? '') === 'mutate') {$b=json_decode(file_get_contents('php://input'),true);if (($b['entity']??'')==='note') {http_response_code(503);header('Content-Type: application/json');echo json_encode(['error'=>'Teste offline']);exit;}} require __DIR__.'/original.php';");data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data','initial_space_name'=>'Teste pessoal'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def req(action,space='',body=None):
   args='?action='+action+('&space='+space if space else '');headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'}
   return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php'+args,headers=headers,data=None if body is None else json.dumps(body).encode()),timeout=5))
  for _ in range(60):
   try:req('session');break
   except OSError:time.sleep(.1)
  if not req('session')['spaces']:req('space_create',body={'name':'Pessoal','kind':'personal'})
  space=req('session')['spaces'][0]['id'];state=lambda:req('state',space)
  seed=req('mutate',space,{'entity':'note','op':'upsert','item':{'title':'Nota inicial','body':'Texto original','links':[]}})['item'];req('mutate',space,{'entity':'board','op':'upsert','item':{'title':'Referencias teste'}})
  if flavor=='orbis':
   cols=state()['kanbanColumns'];extra=[{'id':secrets.token_hex(16),'title':n,'kind':'todo'} for n in ['Backlog','Sprint','Revisão']]
   req('kanban_columns',space,{'columns':cols+extra,'expectedColumns':cols,'moves':{}})
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets'/f'{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5);log=open('/tmp/refinement-'+flavor+'-gui.log','wb')
   def start():return subprocess.Popen([ruby,str(root/'ruby-desktop/tests/real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
   app=start()
   def x(*args):subprocess.run([xdotool,*map(str,args)],env=env,check=True)
   def read():return json.loads(geo.read_text())
   def wait(fn,msg,n=70):
    for _ in range(n):
     try:
      if fn():return
     except (OSError,KeyError,ValueError):pass
     if app.poll() is not None:raise RuntimeError('app exited '+str(app.returncode))
     time.sleep(.15)
    raise AssertionError((msg,read()))
   def center(rect):return (rect[0]+rect[2]//2,rect[1]+rect[3]//2)
   def click(rect):x('mousemove',*center(rect),'click',1);time.sleep(.25)
   def button(label):return next(r for n,r in read()['buttons'] if n==label)
   def nav(view):
    for _ in range(7):
     x('windowfocus',focuswin());click(read()['nav'][view]);time.sleep(.5)
     if read()['focus']==view and view in read()['panels']:return
    raise AssertionError(('navigation '+view,read()))
   def focuswin():
    return subprocess.check_output([xdotool,'search','--onlyvisible','--name','^'+brand+' · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines()[0]
   try:
    wait(lambda:geo.exists(),'start');time.sleep(.7);win=focuswin();x('windowfocus',win)
    x('windowsize',win,1440,1000);time.sleep(.7)
    for view,key in [('graph','graphPanel'),('boards','boardPanel')]:
     nav(view);wait(lambda:read().get(key),view+' canvas');g=read();r=g[key];p=g['panels'][view];assert r[1]+r[3]>=p[1]+p[3]-50,(view,g)
     x('windowsize',win,1440,1200);time.sleep(.6);g=read();r2=g[key];assert r2[3]>=r[3]+150,(view,r,r2)
     x('windowsize',win,1440,1000);time.sleep(.5)
    print('PASS references and note graph fill remaining pane height',flush=True)
    nav('notes');wait(lambda:read().get('noteEditor'),'notes');r=read()['noteEditor']['bodyRect'];x('windowsize',win,1440,1200);time.sleep(.7);r2=read()['noteEditor']['bodyRect'];assert r2[3]>=r[3]+150,(r,r2)
    print('PASS notes editor grows with pane height',flush=True)
    click(read()['settingsButton']);wait(lambda:read().get('settingsCategories',{}).get('Sobre'),'settings category navigation');g=read();click(g['settingsCategories']['Sobre']);wait(lambda:read().get('settingsSelected')=='Sobre','About category')
    # screenshot is from a fictitious isolated session, not user records.
    out=root/'ruby-desktop/screenshots-for-erike'/f'{brand}-Settings-Preview7.png'
    subprocess.run(['import','-display',env['DISPLAY'],'-window','root',str(out)],check=True)
    x('key','Escape');time.sleep(.4)
    print('PASS settings categories and About author page',flush=True)

   finally:
    if app.poll() is None:app.terminate();app.wait(timeout=5)
    log.close()
  finally:xvfb.terminate();xvfb.wait(timeout=5)
 finally:server.terminate();server.wait(timeout=5)
