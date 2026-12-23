import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket,sys
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2];base=root.parent;app=root.name
prev=base/'mandelbind-player/web/testing';php=prev/'php-local/local/usr/bin/php8.4';lib=prev/'php-local/local/usr/lib/x86_64-linux-gnu';chromium=prev/'chromium-local/local/usr/lib/chromium/chromium-headless-shell'
with tempfile.TemporaryDirectory(prefix='connected-ui-') as tmp:
 d=Path(tmp); public=d/'public';shutil.copytree(root/'web/public',public);shutil.copy(root/'server/public/api.php',public);shutil.copy(root/'android/assets/android-layout.css',public/'android-layout.css');data=d/'data';data.mkdir()
 token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)}
 with open(d/'php.log','wb') as f:server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env=env,stdout=f,stderr=subprocess.STDOUT)
 try:
  def api(action,body=None,space=''):
   u=url+'api.php?action='+action+('&space='+space if space else '')
   rq=urllib.request.Request(u,headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=None if body is None else json.dumps(body).encode())
   return json.load(urllib.request.urlopen(rq))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  if app!='mirandesk':api('profile_update',{'name':'Synthetic QA','avatar':'initials'})
  sp=api('space_create',{'name':'Synthetic space','kind':'project'})['space']['id']
  def add(ent,it):return api('mutate',{'entity':ent,'op':'upsert','item':it},sp)['item']
  note=add('note',{'title':'Original QA note','body':'Original body','links':[]})
  note2=add('note',{'title':'Second note','body':'Second body','links':[]})
  task=add('task',{'title':'Synthetic moving card','status':'todo','priority':'normal'})
  for i in range(18):add('message',{'text':'QA message '+str(i),'fileIds':[]})
  with sync_playwright() as pw:
   browser=pw.chromium.launch(executable_path=str(chromium),headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
   ctx=browser.new_context(viewport={'width':1440,'height':900},has_touch=True)
   page=ctx.new_page();errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
   if app!='mirandesk':
    page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');localStorage.setItem('orbis_storage_setup_v1:"+'a'*64+"','chosen')")
    page.route('**/orbis/local',lambda route:route.fulfill(json={'token':token,'pairingCodes':[],'fingerprint':'a'*64}))
   block=[False];race=[False]
   def intercept(route):
    if block[0] and 'action=mutate' in route.request.url and route.request.method=='POST':route.abort()
    else:
     if race[0] and 'action=mutate' in route.request.url and route.request.method=='POST':
      body=route.request.post_data_json
      if body.get('entity')=='note' and 'expectedNote' in body:
       race[0]=False;assert body['expectedNote']['body']=='Second body';api('mutate',{'entity':'note','op':'upsert','item':{'id':note2['id'],'title':'Second note','body':'Concurrent write under CAS','links':[]}},sp)
     route.continue_()
   page.route('**/api.php?*',intercept)
   def init():
    page.goto(url)
    page.evaluate("new Promise(r=>{let l=document.createElement('link');l.rel='stylesheet';l.href='/android-layout.css';l.onload=r;document.head.append(l)})")
    if app=='mirandesk':
     if page.locator('#gate').is_visible():page.locator('#code').fill(token);page.locator('#login-form button').click()
    page.locator('#app').wait_for(state='visible');page.locator('.dock-panel').first.wait_for();page.wait_for_timeout(200)
   init()
   def nav(v):
    if page.viewport_size['width']<=760 and not page.locator('#sidebar').evaluate("(e)=>e.classList.contains('open')"):page.locator('#menu').click()
    page.locator(f'#nav [data-view="{v}"]').click()
   nav('tasks');panel=page.locator('.dock-panel[data-view=tasks]');assert panel.evaluate('(e)=>getComputedStyle(e).animationName')=='workspace-enter'
   page.get_by_text('＋ Nova tarefa',exact=True).click();assert page.evaluate("document.activeElement.placeholder")=='O que precisa ser feito?';assert page.locator('#dialog').evaluate('(e)=>getComputedStyle(e).animationName')=='workspace-enter'
   page.emulate_media(reduced_motion='reduce');assert page.locator('#dialog').evaluate('(e)=>getComputedStyle(e).animationName')=='none';assert page.locator('#nav .nav-item').first.evaluate('(e)=>getComputedStyle(e).transitionDuration')=='0s'
   page.emulate_media(reduced_motion='no-preference');page.locator('#dialog-close').click();print('PASS task title autofocus and reduced motion suppression',flush=True)
   new=add('task',{'title':'Synthetic animated card','status':'todo','priority':'normal'});card=page.locator('[data-motion-key="task:'+new['id']+'"]');card.wait_for();assert card.evaluate('(e)=>getComputedStyle(e).animationName')=='workspace-enter'
   add('note',{'title':'Unrelated revision','body':'','links':[]});page.wait_for_timeout(3000);assert card.evaluate('(e)=>getComputedStyle(e).animationName')=='none';print('PASS new card fades once and unrelated polling does not restart it',flush=True)
   nav('chat')
   for w,h in [(1440,900),(390,780),(800,450),(285,340),(960,540)]:
    page.set_viewport_size({'width':w,'height':h});page.wait_for_timeout(180)
    msg=page.locator('#messages-chat');compose=page.locator('.dock-body[data-view="chat"] .compose');panel=page.locator('.dock-panel[data-view="chat"]')
    if not msg.count():msg=page.locator('.dock-body[data-view="chat"] .messages')
    m=msg.bounding_box();c=compose.bounding_box();p=panel.bounding_box()
    assert m['height']>=50 and m['y']+m['height']<=c['y']+4,(w,h,m,c,p)
    if h>=450:assert c['y']+c['height']<=p['y']+p['height']+4,(w,h,m,c,p)
    print('PASS chat geometry',w,h,round(m['height']),round(c['height']),flush=True)
   page.set_viewport_size({'width':390,'height':460});page.wait_for_timeout(150);page.locator('#menu').click();page.wait_for_timeout(300)
   navbox=page.locator('#nav').bounding_box();info=page.locator('#sidebar').evaluate('(e)=>[e.scrollHeight,e.clientHeight]')
   assert info[0]>info[1],info
   cdp=ctx.new_cdp_session(page)
   def touch(tp,x=None,y=None):cdp.send('Input.dispatchTouchEvent',{'type':tp,'touchPoints':[] if x is None else [{'x':x,'y':y,'id':1}]})
   nx=navbox['x']+navbox['width']*.3;ny=navbox['y']+min(navbox['height']*.75,100)
   touch('touchStart',nx,ny);touch('touchMove',nx,ny-45);touch('touchMove',nx,ny-95);touch('touchEnd');page.wait_for_timeout(120)
   assert page.locator('#sidebar').evaluate('(e)=>e.scrollTop')>0,navbox
   assert page.locator('#sidebar').evaluate('(e)=>e.classList.contains("open")')
   page.locator('#sidebar').evaluate('(e)=>e.scrollTop=0')
   page.set_viewport_size({'width':390,'height':780});page.wait_for_timeout(200)
   button=page.locator('#nav [data-view="tasks"]').bounding_box();bx=button['x']+button['width']*.3;by=button['y']+button['height']*.5
   touch('touchStart',bx,by);touch('touchEnd');page.wait_for_timeout(300)
   assert page.locator('.dock-panel[data-view="tasks"]').count()==1
   nav('chat');page.wait_for_timeout(350);print('PASS vertical nav scroll and simple touch tap',flush=True)
   page.locator('#menu').click();page.wait_for_timeout(300);page.locator('#nav [data-view="notes"]').scroll_into_view_if_needed();src=page.locator('#nav [data-view="notes"]').bounding_box();dst=page.locator('.dock-panel[data-view="chat"]').bounding_box();cdp=ctx.new_cdp_session(page)
   def touch(tp,x=None,y=None):cdp.send('Input.dispatchTouchEvent',{'type':tp,'touchPoints':[] if x is None else [{'x':x,'y':y,'id':1}]})
   sx=src['x']+src['width']*.27;sy=src['y']+src['height']*.5;assert page.evaluate('(p)=>document.elementFromPoint(p.x,p.y)?.closest(".nav-item")?.dataset.view',{'x':sx,'y':sy})=='notes',(src,sx,sy,page.locator('#sidebar').get_attribute('class'));touch('touchStart',sx,sy);touch('touchMove',sx+38,sy);page.wait_for_timeout(320)
   tx=dst['x']+dst['width']*.92;ty=dst['y']+dst['height']*.5;touch('touchMove',tx,ty);page.wait_for_timeout(130);touch('touchEnd');page.wait_for_timeout(400)
   assert page.locator('.dock-panel').count()==2,(page.locator('#page').inner_text(),page.locator('#nav [data-view="notes"]').get_attribute('class'))
   print('PASS Android touch drag from left side of tool, no grip required',flush=True)
   page.set_viewport_size({'width':1440,'height':900});page.wait_for_timeout(150)
   page.locator('#layout-presets').click();page.get_by_text('＋ Salvar layout atual',exact=True).click();page.locator('#dialog-body input').fill('Weekly layout A');page.locator('#dialog-submit').click()
   card=page.locator('.layout-preset-card').filter(has_text='Weekly layout A');card.wait_for();page.locator('#dialog-close').click();page.locator('#dock-reset').click();assert page.locator('.dock-panel').count()==1
   page.locator('#layout-presets').click();card.locator('button',has_text='Restaurar').click();assert page.locator('.dock-panel').count()==2
   page.locator('#layout-presets').click();card.locator('button',has_text='Renomear').click();page.locator('#dialog-body input').fill('Weekly layout B');page.locator('#dialog-submit').click();page.locator('.layout-preset-card').filter(has_text='Weekly layout B').wait_for()
   store=page.evaluate("Object.entries(localStorage).filter(([k])=>k.includes('_layout_presets_v1:'))");assert len(store)==1 and token not in json.dumps(store) and 'Original body' not in json.dumps(store)
   page.locator('#dialog-close').click();init();page.locator('#layout-presets').click();card=page.locator('.layout-preset-card').filter(has_text='Weekly layout B');card.wait_for();page.once('dialog',lambda d:d.dismiss());card.locator('button',has_text='Excluir').click();assert card.count()==1
   page.once('dialog',lambda d:d.accept());card.locator('button',has_text='Excluir').click();assert page.locator('.layout-preset-card').count()==0
   page.locator('#dialog-close').click();print('PASS layout presets save, restore, rename, reload, delete confirmation and scoped storage',flush=True)
   page.locator('#dock-reset').click();nav('notes')
   page.locator('.split-list .listing').filter(has_text='Original QA note').click();page.locator('.note-body').fill('Autosave QA without button');page.wait_for_timeout(1400)
   assert any(n['id']==note['id'] and n['body']=='Autosave QA without button' for n in api('state',space=sp)['notes'])
   assert page.locator('.note-save-status').inner_text()=='Salvo automaticamente'
   print('PASS note debounce and persisted to real server, no save click',flush=True)
   # Store in encrypted device journal while request is interrupted, then recover page.
   block[0]=True;page.locator('.note-body').fill('Secret synthetic interrupted draft');page.wait_for_timeout(1150)
   assert page.locator('.note-save-status').inner_text().startswith('● Sem sincronização')
   stored=page.evaluate("Object.entries(localStorage).filter(([k,v])=>k.includes('note-draft-v1'))")
   assert stored and all('Secret synthetic' not in k+v and token not in k+v for k,v in stored),stored
   init();nav('notes');page.locator('.split-list .listing').filter(has_text='Original QA note').click();assert page.locator('.note-body').input_value()=='Secret synthetic interrupted draft'
   block[0]=False;page.wait_for_timeout(4000);assert any(n['id']==note['id'] and n['body']=='Secret synthetic interrupted draft' for n in api('state',space=sp)['notes'])
   print('PASS encrypted draft survives reload and resynchronizes',flush=True)
   # Remote edit while draft pending creates conflict and never overwrites remote.
   page.locator('.note-body').fill('Private local version');api('mutate',{'entity':'note','op':'upsert','item':{'id':note['id'],'title':'Original QA note','body':'Different device text','links':[]}},sp);page.wait_for_timeout(1600)
   assert 'Outra versão' in page.locator('.note-save-status').inner_text()
   assert any(n['id']==note['id'] and n['body']=='Different device text' for n in api('state',space=sp)['notes'])
   assert page.locator('.note-body').input_value()=='Private local version'
   print('PASS conflicting other-device edits retained separately',flush=True)
   page.on('dialog',lambda d:d.accept());page.get_by_role('button',name='Salvar cópia').click();page.wait_for_timeout(1200)
   assert any(n['body']=='Private local version' and n['id']!=note['id'] for n in api('state',space=sp)['notes'])
   print('PASS recovered copy does not overwrite original',flush=True)
   page.locator('.split-list .listing').filter(has_text='Second note').click();race[0]=True;page.locator('.note-body').fill('CAS local draft');page.wait_for_timeout(1800)
   assert not race[0] and 'Outra versão' in page.locator('.note-save-status').inner_text() and page.locator('.note-body').input_value()=='CAS local draft'
   assert any(n['id']==note2['id'] and n['body']=='Concurrent write under CAS' for n in api('state',space=sp)['notes'])
   print('PASS concurrent edit between preflight and POST rejected atomically with local draft retained',flush=True)
   nav('kanban')
   if app!='mirandesk':
    page.get_by_role('button',name='Configurar colunas',exact=True).click()
    page.get_by_label('Nome da nova coluna',exact=True).fill('Backlog')
    page.get_by_text('Adicionar coluna',exact=True).click()
    page.get_by_text('Salvar colunas',exact=True).click()
    page.locator('#dialog').wait_for(state='hidden')
    page.get_by_role('heading',name='Backlog',exact=True).wait_for()
   expected=3 if app=='mirandesk' else 4
   for w,h in [(1440,900),(960,540),(390,780),(285,340)]:
    page.set_viewport_size({'width':w,'height':h});page.wait_for_timeout(120)
    board=page.locator('.kanban');cols=page.locator('.kanban-col')
    assert cols.count()==expected
    geom=board.evaluate("(e)=>({width:e.clientWidth,scroll:e.scrollWidth,x:e.getBoundingClientRect().x})")
    boxes=[c.bounding_box() for c in cols.all()]
    assert geom['scroll']<=geom['width']+1,(w,geom,boxes)
    rows=len(set(round(c['y']) for c in boxes))
    assert rows>1 if w<=390 or app!='mirandesk' else rows>=1,(w,boxes)
    print('PASS wrapped Kanban',w,h,expected,'columns',rows,'rows',flush=True)
   page.set_viewport_size({'width':1440,'height':900});page.wait_for_timeout(160)
   if app!='mirandesk':
    backlog=next(c['id'] for c in api('state',space=sp)['kanbanColumns'] if c['title']=='Backlog')
    dest=page.locator('.kanban-col[data-column="'+backlog+'"]')
    page.locator('.kanban-card').filter(has_text='Synthetic moving card').drag_to(dest,target_position={'x':90,'y':90})
    page.wait_for_timeout(600)
    assert any(t['id']==task['id'] and t['kanbanColumnId']==backlog for t in api('state',space=sp)['tasks'])
    print('PASS card can drag from first row to newly wrapped Backlog column',flush=True)
   assert not errors,errors
   browser.close()
 finally:server.terminate();server.wait(timeout=3)
