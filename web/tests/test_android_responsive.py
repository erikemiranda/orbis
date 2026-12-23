import os, tempfile, subprocess, hashlib, secrets, shutil, time, json, urllib.request, socket
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2]
php=Path(os.environ.get('ORBIS_PHP',shutil.which('php') or 'php')); lib=os.environ.get('ORBIS_PHP_LIB',''); chromium=Path(os.environ.get('CHROMIUM_BIN',shutil.which('chromium') or 'chromium')); out=root/'web/testing';out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as tmp:
 d=Path(tmp); public=d/'public'; shutil.copytree(root/'web/public',public); shutil.copy(root/'server/public/api.php',public);shutil.copy(root/'android/assets/android-layout.css',public/'android-layout.css')
 data=d/'data'; data.mkdir(); fixture_exe=b'MZ'+b'fixture'*100; (data/'desktop.exe').write_bytes(fixture_exe); (data/'desktop-update.json').write_text(json.dumps({'versionName':'1.1.0','versionCode':10100,'bytes':len(fixture_exe),'sha256':hashlib.sha256(fixture_exe).hexdigest()})); token=secrets.token_urlsafe(32); cfg=d/'config.php'; cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0)); port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=open(out/'browser-php.log','wb'),stderr=subprocess.STDOUT)
 try:
  def api(action,data=None,space='',code=token):
   rq=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=None if data is None else json.dumps(data).encode())
   return json.load(urllib.request.urlopen(rq))
  for i in range(50):
   try:r=api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'initials'})
  space=api('space_create',{'name':'Ateliê','kind':'work'})['space']['id']
  def add(entity,item):return api('mutate',{'entity':entity,'op':'upsert','item':item},space)['item']
  n=add('note',{'title':'Direção de arte','body':'# Estudos visuais\nReferências de atmosfera para o projeto.','links':[]})
  n2=add('note',{'title':'Pesquisa de mapas','body':'[[Direção de arte]]\nExplorar composição e linguagem.','links':[n['id']]})
  t=add('task',{'title':'Revisar estudo visual','description':'Reunir referências','status':'doing','priority':'high','startDate':'2026-12-21','dueDate':'2026-12-28','noteId':n['id'],'project':'Estúdio','recurrence':'none','parentId':'','order':1})
  add('task',{'title':'Organizar materiais','status':'todo','priority':'normal','startDate':'2026-12-22','dueDate':'2026-12-24','project':'Estúdio'})
  add('event',{'title':'Revisão semanal','start':'2026-12-22T15:00:00Z','end':'2026-12-22T16:00:00Z','notes':'Revisar referências','taskId':t['id'],'noteId':n['id']})
  add('message',{'text':'Referência para o próximo estudo.','fileIds':[]})
  board=add('board',{'title':'Conceito — projeto'});add('boardItem',{'boardId':board['id'],'fileId':'','kind':'text','text':'Luz e sombra.\nNotas de atmosfera.','x':70,'y':70,'w':240,'h':180,'z':0})
  with sync_playwright() as pw:
   b=pw.chromium.launch(headless=True,executable_path=str(chromium),args=['--no-sandbox','--disable-dev-shm-usage'])
   page=b.new_page(viewport={'width':1440,'height':900});errors=[];page.on('pageerror',lambda e:errors.append(str(e)));page.on('console',lambda msg:errors.append(msg.text) if msg.type=='error' else None)
   page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');localStorage.setItem('orbis_storage_setup_v1:"+'a'*64+"','chosen');");page.route('**/orbis/local',lambda route:route.fulfill(json={'token':token,'pairingCodes':[],'fingerprint':'a'*64}));page.goto(url);page.evaluate("new Promise((resolve,reject)=>{let l=document.createElement('link');l.rel='stylesheet';l.href='/android-layout.css';l.onload=resolve;l.onerror=reject;document.head.append(l)})");page.locator('#app').wait_for(state='visible');page.get_by_text('Seu espaço de trabalho.',exact=True).wait_for();page.wait_for_timeout(700);assert not page.locator('#dialog[open]').count(),page.locator('#dialog').inner_text()
   # Dock the user's calendar, timeline and tasks example, then an editor.
   def dock(name,target,edge):
    loc=page.locator('#nav button').filter(has_text=name).first
    dest=page.locator('.dock-panel[data-view="'+target+'"]')
    r=dest.bounding_box()
    x,y=(r['width']*.93,r['height']*.5) if edge=='right' else (r['width']*.5,r['height']*.93) if edge=='bottom' else (r['width']*.08,r['height']*.5)
    loc.drag_to(dest,target_position={'x':x,'y':y})
    page.wait_for_timeout(100)
   page.locator('#nav button').filter(has_text='Calendário').click()
   dock('Cronograma','calendar','right')
   assert page.locator('.dock-panel').count()==2
   dock('Tarefas','timeline','bottom')
   assert page.locator('.dock-panel').count()==3
   dock('Notas','calendar','bottom')
   assert page.locator('.dock-panel').count()==4
   for v in ['calendar','timeline','tasks','notes']: assert page.locator('.dock-panel[data-view="'+v+'"]').is_visible()
   

   mobile_out=out/'android-responsive-113';mobile_out.mkdir(exist_ok=True)
   def measure():
    return page.evaluate("""()=>{const root=document.querySelector('#page'),v=document.documentElement.clientWidth;return {w:v,rw:root.clientWidth,rs:root.scrollWidth,panels:[...root.querySelectorAll('.dock-panel')].map(p=>{let r=p.getBoundingClientRect(),b=p.querySelector('.dock-body');return {view:p.dataset.view,x:r.left,right:r.right,width:r.width,w:b.clientWidth,scroll:b.scrollWidth,top:r.top}}),side:document.querySelector('.sidebar').getBoundingClientRect().right}}""")
   def verify(w,h,mode):
    page.set_viewport_size({'width':w,'height':h});page.wait_for_timeout(150)
    a=measure();assert a['rs']<=a['rw']+2,(w,h,mode,a)
    for p in a['panels']:
     assert p['x']>=-1 and p['right']<=w+1 and p['width']>=0,(w,h,p)
     assert p['scroll']<=p['w']+2,(w,h,'body overflow',p)
    print('PASS',mode,w,h,a,flush=True)
   for w,h,label in [(285,340,'outer'),(360,740,'portrait'),(393,852,'portrait'),(740,360,'landscape'),(884,412,'landscape'),(960,540,'tablet-2x'),(1024,600,'tablet'),(1920,1080,'tablet-fullhd')]:
    verify(w,h,'four')
    if label in ('outer','landscape','tablet-fullhd'):
     page.screenshot(path=str(mobile_out/f'Orbis-APK-layout-{w}x{h}.png'))
    if w<600: assert len({round(p['x']) for p in measure()['panels']})==1
    if 600<=w<1000: assert len({round(p['x']) for p in measure()['panels']})==2
   # A phone rotation must not change persisted layout; return to desktop reference.
   verify(1920,1080,'restored')
   assert page.locator('.dock-panel').count()==4
   # Render 1920 x 1080 physical pixels at 2x Android display density.
   tabctx=b.new_context(viewport={'width':960,'height':540},device_scale_factor=2,is_mobile=True,has_touch=True,storage_state=page.context.storage_state())
   tab=tabctx.new_page();tab.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');localStorage.setItem('orbis_storage_setup_v1:"+'a'*64+"','chosen');");tab.route('**/orbis/local',lambda route:route.fulfill(json={'token':token,'pairingCodes':[],'fingerprint':'a'*64}));tab.goto(url)
   tab.evaluate("new Promise((resolve,reject)=>{let l=document.createElement('link');l.rel='stylesheet';l.href='/android-layout.css';l.onload=resolve;l.onerror=reject;document.head.append(l)})")
   tab.locator('.dock-panel[data-view=notes]').wait_for();assert tab.locator('.dock-panel').count()==4
   tab.screenshot(path=str(mobile_out/'Orbis-APK-tablet-1920x1080-2x.png'))
   tabctx.close()
   page.locator('#dock-reset').click();assert page.locator('.dock-panel').count()==1
   # Single panels, real navigation and controls on smallest supported mock viewport.
   for name in ['Visão geral','Notas','Tarefas','Kanban','Calendário','Cronograma','Chat','Arquivos','Rede de notas','Referências','IA opcional','Equipes','Gestão']:
    page.set_viewport_size({'width':285,'height':340})
    page.locator('#menu').click()
    page.locator('#nav button').filter(has_text=name).first.click()
    verify(285,340,name)
   assert not errors,errors
   print('PASS all responsive viewport checks',flush=True)
   b.close()
 finally:
  server.terminate();server.wait(timeout=10)
