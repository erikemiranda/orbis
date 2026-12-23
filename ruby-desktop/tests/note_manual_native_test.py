"""Real native pointer test: detach into another top-level window, dock inside, transfer back."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
flavor=os.environ.get('MULTIWINDOW_FLAVOR','mirandesk'); brand='Orbis' if flavor=='orbis' else 'Mirandesk'; repo='orbis-public' if flavor=='orbis' else 'mirandesk'; title=(f'^{brand} · 2[.]0[.]5$' if flavor=='orbis' else f'^{brand} · 2[.]0[.]0-preview[.][0-9]+$');display=os.environ.get('MULTIWINDOW_DISPLAY','205')
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((pathlib.Path(os.environ.get('NOTE_SERVER_ROOT',str(root/'note-absent-cas-work/patched')))/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],check=True)
  (d/'language.json').write_text('{"locale":"pt"}');geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'DOCK_LIFECYCLE':str(d/'close-request'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-note-manual-{flavor}.log','wb') as log:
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
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name',title],env=env,text=True).splitlines()[0]
     x('windowmove',win,0,0,'windowsize',win,1530,1230);time.sleep(1.0)
     def wait_pred(fn,msg):
      for _ in range(120):
       if fn():return
       time.sleep(.15)
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root',f'/tmp/note-manual-{flavor}-failure.png'],check=False);print('DEBUG',read(),flush=True);raise AssertionError(msg)
     def api(action,space='',body=None):
      return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=json.dumps(body).encode() if body is not None else None)))
     space=api('session')['spaces'][0]['id']
     def notes():return api('state',space)['notes']
     def find(id):return next((n for n in notes() if n['id']==id),None)
     def click(rect):x('mousemove',*center(rect),'click',1);time.sleep(.3)
     def fill(rect,value):
      click(rect);x('key','ctrl+a');x('type','--clearmodifiers',value);time.sleep(.3)
     def button(label):
      found=[r for n,r in read().get('buttons',[]) if n==label];assert found,label;click(found[-1])
     def open_note(id):
      click(read()['noteListRows'][id]['rect'])
     def editor():return read().get('noteEditor',{})
     def edit(title,body):
      fill(editor()['titleRect'],title);fill(editor()['bodyRect'],body)
     def normal(s):return ' '.join(s.split())
     def live_row(id,title,preview):
      row=read().get('noteListRows',{}).get(id,{});return normal(row.get('title',''))==title and preview in normal(row.get('preview',''))
     click(read()['nav']['notes']);wait_pred(lambda:len(read().get('noteListRows',{}))>=2 and bool(editor()),'notes displayed')
     initial=notes();first=next(n for n in initial if n['title']=='Direção de arte');second=next(n for n in initial if n['title']=='Pesquisa de mapas')
     open_note(first['id']);wait_pred(lambda:editor().get('title')==first['title'],'select first')
     assert editor()['autosave'] is True and not editor()['saveVisible']
     edit('Titulo auto','Conteudo auto para previa')
     wait_pred(lambda:live_row(first['id'],'Titulo auto','Conteudo auto'),'live left row autosave')
     wait_pred(lambda:find(first['id'])['title']=='Titulo auto' and find(first['id'])['body']=='Conteudo auto para previa','default autosave server')
     print('PASS default auto save on, manual button hidden, live title and preview, server autosaved',flush=True)
     wait_pred(lambda:not editor().get('dirty'),'auto save settled')
     click(editor()['autosaveRect']);wait_pred(lambda:editor().get('autosave') is False and editor().get('saveVisible'),'manual toggle')
     edit('Titulo local primeiro','Conteudo privado primeiro, nao enviar antes de salvar')
     wait_pred(lambda:live_row(first['id'],'Titulo local primeiro','Conteudo privado primeiro'),'live title and preview manual')
     time.sleep(5.2);assert find(first['id'])['title']=='Titulo auto' and find(first['id'])['body']=='Conteudo auto para previa'
     assert any(d.glob('note-recovery-v1/**/*.draft')) and not any(b'Conteudo privado primeiro' in p.read_bytes() for p in d.glob('note-recovery-v1/**/*.draft'))
     print('PASS manual mode local encrypted draft, no server upload after poll',flush=True)
     open_note(second['id']);wait_pred(lambda:editor().get('title')==second['title'],'switch note with local draft')
     assert live_row(first['id'],'Titulo local primeiro','Conteudo privado primeiro')
     edit('Titulo segundo salvar','Salvar apenas segunda nota')
     click(editor()['saveRect']);wait_pred(lambda:find(second['id'])['title']=='Titulo segundo salvar' and find(second['id'])['body']=='Salvar apenas segunda nota','explicit selected note save')
     assert find(first['id'])['title']=='Titulo auto'
     print('PASS explicit Save only selected note, older manual draft remains local',flush=True)
     count=len(notes());button('+ Nova nota');wait_pred(lambda:editor().get('title')=='Nova nota','local new note')
     assert len(notes())==count
     edit('Nova nota local','Novo texto local criptografado')
     wait_pred(lambda:any(normal(r.get('title',''))=='Nova nota local' and 'Novo texto local' in normal(r.get('preview','')) for r in read()['noteListRows'].values()),'new note live preview')
     local_id=next(k for k,r in read()['noteListRows'].items() if normal(r['title'])=='Nova nota local')
     time.sleep(4.7);assert find(local_id) is None and len(notes())==count
     print('PASS manual new note is entirely local before explicit Save',flush=True)
     for _ in range(15):
      (d/'close-request').write_text('root')
      try:app.wait(timeout=1);break
      except subprocess.TimeoutExpired:pass
     assert app.poll()==0,('normal close failed',app.poll())
     geo.unlink(missing_ok=True);app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
     wait_pred(lambda:geo.exists() and bool(read().get('noteEditor')) and len(read().get('noteListRows',{}))>=3,'restart notes')
     assert editor()['autosave'] is False and editor()['saveVisible']
     assert live_row(first['id'],'Titulo local primeiro','Conteudo privado primeiro') and live_row(local_id,'Nova nota local','Novo texto local')
     open_note(local_id);wait_pred(lambda:editor().get('title')=='Nova nota local' and editor().get('body')=='Novo texto local criptografado','local new recovered after restart')
     assert find(local_id) is None
     print('PASS manual toggle persists; both encrypted drafts recover after normal restart',flush=True)
     click(editor()['saveRect']);wait_pred(lambda:find(local_id) is not None and find(local_id)['title']=='Nova nota local','new manual explicit save')
     assert find(first['id'])['title']=='Titulo auto'
     print('PASS explicit Save creates local-only note atomically on server',flush=True)
     open_note(first['id']);wait_pred(lambda:editor().get('title')=='Titulo local primeiro','old local draft recovered')
     current=find(first['id']);api('mutate',space,{'entity':'note','op':'upsert','item':{**current,'title':'Edicao concorrente remota','body':'Texto remoto concorrente'}})
     click(editor()['saveRect']);time.sleep(3)
     assert find(first['id'])['title']=='Edicao concorrente remota' and find(first['id'])['body']=='Texto remoto concorrente'
     assert editor()['title']=='Titulo local primeiro' and editor()['dirty']
     print('PASS manual save CAS rejects concurrent edit; remote unchanged and local draft protected',flush=True)
    finally:
     if app.poll() is None:app.terminate();app.wait()

  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
