"""Browser integration: real scoped API, synthetic team users; no real accounts or NAS writes."""
import hashlib,json,os,secrets,shutil,socket,subprocess,tempfile,time,urllib.request,urllib.error
from pathlib import Path
from playwright.sync_api import sync_playwright,expect
root=Path(__file__).resolve().parents[2]
php=os.environ.get('ORBIS_PHP') or shutil.which('php') or 'php'
lib=os.environ.get('ORBIS_PHP_LIB',os.environ.get('LD_LIBRARY_PATH',''))
chromium=os.environ.get('ORBIS_CHROMIUM') or shutil.which('chromium') or shutil.which('google-chrome')
out=root/'web/testing';out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as tmp:
 d=Path(tmp);pub=d/'public';shutil.copytree(root/'web/public',pub);shutil.copy(root/'server/public/api.php',pub)
 (d/'data').mkdir();owner=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(owner.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sk=socket.socket();sk.bind(('127.0.0.1',0));port=sk.getsockname()[1];sk.close();url=f'http://127.0.0.1:{port}/'
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(pub)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,data=None,space='',token=owner):
   req=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=None if data is None else json.dumps(data).encode())
   return json.load(urllib.request.urlopen(req))
  for i in range(80):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'sun'})
  personal=api('space_create',{'name':'Pessoal Privado','kind':'personal'})['space']['id']
  team=api('space_create',{'name':'Equipe Design','kind':'team'})['space']['id']
  def team_state(token=owner):return api('state',space=team,token=token)
  with sync_playwright() as pw:
   b=pw.chromium.launch(headless=True,executable_path=chromium,args=['--no-sandbox','--disable-dev-shm-usage'])
   errors=[]

   p=b.new_page(viewport={'width':1280,'height':900});p.on('pageerror',lambda e:errors.append(str(e)))
   p.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done')")
   p.route('**/orbis/local',lambda r:r.fulfill(json={'token':owner,'fingerprint':'a'*64,'pairingCodes':[]}))
   p.route('**/orbis/storage',lambda r:r.fulfill(json={'path':'C:/OrbisData','external':True}))
   p.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}))
   p.goto(url);p.locator('#app').wait_for(state='visible');p.locator('#spaces').select_option(team);p.locator('#nav button[data-view=kanban]').click()
   p.get_by_role('button',name='Configurar colunas',exact=True).click();p.get_by_label('Nome da nova coluna',exact=True).fill('Backlog');p.get_by_text('Adicionar coluna',exact=True).click();p.get_by_label('Nome da nova coluna',exact=True).fill('Sprint');p.get_by_label('Categoria da nova coluna').select_option('doing');p.get_by_text('Adicionar coluna',exact=True).click()
   p.get_by_role('button',name='Mover coluna Backlog para cima').click();p.get_by_role('button',name='Mover coluna Backlog para cima').click();p.get_by_role('button',name='Mover coluna Backlog para cima').click();p.get_by_role('button',name='Mover coluna Sprint para cima').click();p.get_by_role('button',name='Mover coluna Sprint para cima').click();p.get_by_role('button',name='Mover coluna Sprint para cima').click();p.get_by_text('Salvar colunas',exact=True).click();p.locator('#dialog').wait_for(state='hidden');p.get_by_role('heading',name='Backlog',exact=True).wait_for()
   state=team_state();cols=state['kanbanColumns'];assert cols[0]['title']=='Backlog' and len(cols)==5
   backlog=cols[0]['id'];sprint=next(c['id'] for c in cols if c['title']=='Sprint')
   p.get_by_role('button',name='Adicionar cartão em Backlog').click();p.get_by_label('Título',exact=True).fill('Tarefa Kanban');p.get_by_text('Salvar',exact=True).click()
   card=p.locator('.kanban-col[data-column="'+backlog+'"] .kanban-card');card.get_by_text('Tarefa Kanban',exact=True).wait_for();state=team_state();assert state['tasks'][0]['kanbanColumnId']==backlog and state['tasks'][0]['status']=='todo'
   card.drag_to(p.locator('.kanban-col[data-column="'+sprint+'"]'),target_position={'x':100,'y':140});p.locator('.kanban-col[data-column="'+sprint+'"] .kanban-card').get_by_text('Tarefa Kanban',exact=True).wait_for()
   assert team_state()['tasks'][0]['status']=='doing'
   p.get_by_role('button',name='Configurar colunas',exact=True).click();row=p.locator('.kanban-config-row').filter(has=p.get_by_role('button',name='Remover coluna Sprint'));row.locator('input').fill('Sprint ativo');p.get_by_text('Salvar colunas',exact=True).click();p.locator('#dialog').wait_for(state='hidden');p.get_by_role('heading',name='Sprint ativo',exact=True).wait_for()
   p.get_by_role('button',name='Configurar colunas',exact=True).click();row=p.locator('.kanban-config-row').filter(has=p.get_by_role('button',name='Remover coluna Sprint ativo'));row.get_by_label('Destino dos cartões de Sprint ativo').select_option('doing');p.once('dialog',lambda d:d.accept());row.get_by_role('button',name='Remover coluna Sprint ativo').click();p.get_by_text('Salvar colunas',exact=True).click();p.locator('#dialog').wait_for(state='hidden')
   p.locator('.kanban-col[data-column=doing] .kanban-card').get_by_text('Tarefa Kanban',exact=True).wait_for();assert team_state()['tasks'][0]['kanbanColumnId']=='doing'
   p.locator('.kanban-col[data-column=doing] .kanban-card').drag_to(p.locator('.kanban-col[data-column=done]'),target_position={'x':80,'y':140});p.locator('.kanban-col[data-column=done] .kanban-card').get_by_text('Tarefa Kanban',exact=True).wait_for();assert team_state()['tasks'][0]['status']=='done'
   p.reload();p.locator('#app').wait_for(state='visible');p.locator('#spaces').select_option(team);p.locator('#nav button[data-view=kanban]').click();p.locator('.kanban-col[data-column=done] .kanban-card').get_by_text('Tarefa Kanban',exact=True).wait_for();assert p.get_by_role('heading',name='Backlog',exact=True).count()==1
   p.screenshot(path=str(out/'orbis-kanban-custom.png'))
   print('PASS custom columns creation, order, card creation, drag across kinds, rename, deletion with same-kind move, completion and persisted board')
   read=api('space_token',{'spaceId':team,'role':'read','label':'Consulta'})['token'];api('profile_update',{'name':'Consulta','avatar':'initials'},token=read)
   r=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);r.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');window.MirandeskAndroid={restoreSession:()=>"+json.dumps(read)+",rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{}}")
   r.goto(url);r.locator('#app').wait_for(state='visible');r.locator('#menu').click();r.locator('#nav button[data-view=kanban]').click();r.get_by_role('heading',name='Backlog',exact=True).wait_for();assert r.get_by_text('Configurar colunas',exact=True).is_disabled();assert not r.locator('.kanban-card').first.evaluate('(e)=>e.draggable')
   print('PASS scoped reader sees custom board, cannot change or drag')
   assert not errors,errors
   b.close()
 finally:
  server.terminate();server.wait()
