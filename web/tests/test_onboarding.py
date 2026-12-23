"""Browser integration: real scoped API, synthetic team users; no real accounts or NAS writes."""
import hashlib,json,os,secrets,shutil,socket,subprocess,tempfile,time,urllib.request,urllib.error
from pathlib import Path
from playwright.sync_api import sync_playwright,expect
def settings_topic(page,key):
 if page.locator('.settings-compact').is_visible():page.locator('.settings-compact').select_option(key)
 else:page.locator('#settings-tab-'+key).click()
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
   # First-open setup and tour: real owner session, local host routes mocked, no actual writes.
   calls=[]
   def new_setup(external=False,mobile=False):
    p=b.new_page(viewport={'width':390 if mobile else 1280,'height':844})
    p.on('pageerror',lambda e:errors.append(str(e)))
    if mobile:p.add_init_script('window.MirandeskAndroid={restoreSession:()=>'+json.dumps(owner)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{}};')
    p.route('**/orbis/local',lambda r:r.fulfill(json={'token':owner,'fingerprint':'a'*64,'pairingCodes':[]}))
    def setup_route(r):
     assert r.request.headers.get('x-orbis-local')=='1'
     if r.request.method=='GET':r.fulfill(json={'path':'C:/OrbisData','external':external})
     else:
      calls.append(r.request.post_data_json);r.fulfill(json={'path':'Z:/Equipe/OrbisData','files':3,'bytes':1024,'restartRequired':True})
    p.route('**/orbis/storage',setup_route);p.route('**/orbis/storage/select',lambda r:r.fulfill(json={'folder':'Z:/Equipe'}))
    p.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));p.goto(url)
    return p
   setup=new_setup();setup.get_by_role('heading',name='Onde deseja salvar seus dados?').wait_for();setup.get_by_text('C:/OrbisData',exact=True).wait_for()
   setup.screenshot(path=str(out/'orbis-first-setup.png'))
   setup.get_by_text('Usar pasta padrão',exact=True).click();setup.get_by_role('heading',name='Bem-vindo ao Orbis').wait_for();setup.get_by_text('Próximo',exact=True).click();setup.get_by_role('heading',name='Monte sua própria tela').wait_for();setup.get_by_text('Voltar',exact=True).click();setup.get_by_role('heading',name='Bem-vindo ao Orbis').wait_for()
   for _ in range(4):setup.get_by_text('Próximo',exact=True).click()
   setup.get_by_text('Concluir',exact=True).click();setup.reload();setup.locator('#app').wait_for(state='visible');setup.wait_for_timeout(400);assert not setup.locator('#dialog').is_visible();setup.locator('#settings').click();settings_topic(setup,'appearance');setup.get_by_text('Rever tour',exact=True).click();setup.get_by_role('heading',name='Bem-vindo ao Orbis').wait_for();setup.get_by_text('Pular tour',exact=True).click();setup.close()
   other=new_setup();other.get_by_text('Escolher outra pasta…',exact=True).click();other.get_by_text('Escolher pasta…',exact=True).click();expect(other.get_by_label('Pasta central existente',exact=True)).to_have_value('Z:/Equipe');other.get_by_text('Copiar e migrar',exact=True).click();assert not calls;other.locator('#dialog-body input[type=checkbox]').check();other.get_by_text('Copiar e migrar',exact=True).click();other.get_by_role('heading',name='Armazenamento migrado').wait_for();assert calls==[{'folder':'Z:/Equipe','confirm':True}];other.close()
   external=new_setup(external=True);external.get_by_role('heading',name='Bem-vindo ao Orbis').wait_for();external.get_by_text('Pular tour',exact=True).click();assert external.evaluate("localStorage.getItem('orbis_storage_setup_v1:'+'a'.repeat(64))")=='chosen';external.close()
   native=new_setup(mobile=True);native.get_by_role('heading',name='Bem-vindo ao Orbis').wait_for();assert not native.get_by_role('heading',name='Onde deseja salvar seus dados?').count();native.get_by_text('Pular tour',exact=True).click();native.close()
   join_setup=new_setup();join_setup.get_by_text('Entrar em equipe existente',exact=True).click();join_setup.get_by_label('Código do convite da equipe',exact=True).wait_for();join_setup.close()
   first_member=api('space_token',{'spaceId':team,'role':'write','label':'Primeiro acesso'})['token']
   first=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);first.on('pageerror',lambda e:errors.append(str(e)));first.add_init_script('window.MirandeskAndroid={restoreSession:()=>'+json.dumps(first_member)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{}};')
   first.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));first.goto(url);first.get_by_role('heading',name='Bem-vindo à equipe').wait_for();first.get_by_label('Seu nome').fill('Primeiro acesso');first.get_by_text('Salvar perfil',exact=True).click();first.get_by_role('heading',name='Bem-vindo ao Orbis').wait_for();first.get_by_text('Pular tour',exact=True).click();first.close()
   print('PASS first-open local setup, custom path consent, persisted default, external and Android flow, join option and first member profile then tour, guided tour and replay')
   def page_owner():
    p=b.new_page(viewport={'width':1280,'height':900})
    p.set_default_timeout(11000);p.on('pageerror',lambda e:errors.append(str(e)))
    p.route('**/orbis/local',lambda route:route.fulfill(json={'token':owner,'fingerprint':'a'*64,'pairingCodes':[{'address':'192.168.0.7','code':'orbis1|https://192.168.0.7:8765|'+'a'*64+'|'+owner}]}))
    p.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");p.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));p.goto(url);p.locator('#app').wait_for(state='visible');p.locator('#spaces').select_option(team);p.locator('#nav button[data-view=team]').click();p.get_by_role('heading',name='Equipes.').wait_for()
    return p
   p=page_owner();p.get_by_text('Admin Teste (você)',exact=True).wait_for()
   p.get_by_text('＋ Convidar',exact=True).click();p.get_by_label('Nome do convidado').fill('Pessoa Editora');p.get_by_label('Permissão do convite').select_option('write');p.get_by_text('Gerar convite',exact=True).click()
   p.get_by_role('heading',name='Convite criado').wait_for();code=p.get_by_label('Código do convite',exact=True).input_value();membertoken=code.split('|')[-1]
   assert owner not in code and membertoken!=owner
   invited=api('team_members',space=team)['members'];editor=next(v for v in invited if v['name']=='Pessoa Editora')
   p.get_by_role('button',name='Fechar',exact=True).first.click()
   try:api('state',space=personal,token=membertoken);assert False,'leaked personal workspace'
   except urllib.error.HTTPError as e:assert e.code==403
   print('PASS individual UI invite, scoped token, QR excludes owner secret')
   def page_member(token):
    m=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
    m.set_default_timeout(11000);m.on('pageerror',lambda e:errors.append(str(e)))
    m.add_init_script('window.__revoked=0;window.MirandeskAndroid={restoreSession:()=>'+json.dumps(token)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{},revokeSession:()=>window.__revoked++,refreshTasksWidget:()=>{}};')
    m.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");m.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));m.goto(url);m.locator('#app').wait_for(state='visible')
    return m
   m=page_member(membertoken);m.get_by_role('heading',name='Bem-vindo à equipe').wait_for();m.get_by_label('Seu nome',exact=True).fill('Rafa Teste');m.get_by_role('button',name='Raposa').click();m.get_by_text('Salvar perfil',exact=True).click();m.locator('#dialog').wait_for(state='hidden')
   p.get_by_text('Rafa Teste',exact=True).wait_for(timeout=15000)
   assert api('session',token=membertoken)['profile']['avatar']=='fox'
   # Create task from admin and assign to editor; actual server owns attribution.
   p.locator('#nav button[data-view=tasks]').click();p.get_by_text('＋ Nova tarefa',exact=True).click();p.locator('#dialog-body input').first.fill('Revisar identidade visual');p.get_by_label('Responsável',exact=True).select_option(editor['id']);p.get_by_text('Salvar',exact=True).click()
   p.get_by_text('Responsável: Rafa Teste',exact=True).wait_for();p.get_by_text('Criado por Admin Teste',exact=True).wait_for()
   assert team_state()['tasks'][0]['createdBy']=='owner' and team_state()['tasks'][0]['assigneeId']==editor['id']
   p.locator('#nav button[data-view=kanban]').click();p.get_by_text('Responsável: Rafa Teste',exact=True).wait_for()
   m.locator('#menu').click();m.locator('#nav button[data-view=tasks]').click();m.get_by_text('Responsável: Rafa Teste',exact=True).wait_for()
   print('PASS named avatar profile, shared task creator and assignment on both clients and Kanban')
   m.locator('#menu').click();m.locator('#nav button[data-view=chat]').click();m.locator('#chat-compose').fill('Mensagem da Rafa');m.get_by_text('Enviar ↗',exact=True).click()
   p.locator('#nav button[data-view=chat]').click();p.get_by_text('Mensagem da Rafa',exact=True).wait_for();p.locator('#messages-chat').get_by_text('Rafa Teste',exact=True).wait_for()
   assert p.locator('.bubble.teammate').count()==1 and p.locator('.bubble.teammate .team-avatar').inner_text()=='🦊'
   p.locator('#chat-compose').fill('Mensagem do Admin');p.get_by_text('Enviar ↗',exact=True).click()
   m.get_by_text('Mensagem do Admin',exact=True).wait_for(timeout=15000)
   assert m.locator('.bubble.teammate').count()==1
   his=m.locator('.bubble.teammate');assert his.get_by_role('button',name='Remover mensagem').count()==0
   print('PASS distinct chat senders, avatar and side, member cannot delete others')
   reader=api('space_token',{'spaceId':team,'role':'read','label':'Consulta'})
   r=page_member(reader['token']);r.get_by_role('heading',name='Bem-vindo à equipe').wait_for();r.get_by_label('Seu nome',exact=True).fill('Leitora');r.get_by_text('Salvar perfil',exact=True).click();r.locator('#dialog').wait_for(state='hidden')
   r.locator('#menu').click();r.locator('#nav button[data-view=tasks]').click();assert r.get_by_text('＋ Nova tarefa',exact=True).is_disabled()
   r.locator('#menu').click();r.locator('#nav button[data-view=chat]').click();assert r.get_by_text('Enviar ↗',exact=True).is_disabled()
   r.locator('#menu').click();r.locator('#nav button[data-view=ai]').click();assert r.locator('#page option[value=local]').evaluate('(n)=>n.disabled')
   r.close();print('PASS read-only member can personalize profile but cannot mutate or use AI')
   p.locator('#nav button[data-view=team]').click();p.screenshot(path=str(out/'orbis-teams-members.png'))
   # Separate desktop loopback origin represents the scoped team proxy; never reuse local owner origin/token.
   j=page_owner();joined=f'http://127.0.0.1:{port+1}/'
   def joined_route(route):
    tail=route.request.url[len(joined):]
    if tail=='orbis/local':
     route.fulfill(json={'token':membertoken,'team':True,'hostUrl':url,'pairingCodes':[],'fingerprint':'a'*64});return
    if tail.startswith('api.php?'):
     response=route.fetch(url=url+tail);route.fulfill(response=response);return
    target=pub/(tail.split('?')[0] or 'index.html')
    if target.is_file():route.fulfill(path=str(target))
    else:route.fulfill(status=404,body='Missing')
   j.route(joined+'**',joined_route)
   calls=[]
   def join_route(route):
    calls.append(route.request.post_data_json);assert route.request.headers.get('x-orbis-local')=='1'
    route.fulfill(json={'url':joined})
   j.route('**/orbis/team/join',join_route)
   j.get_by_text('Participar de uma equipe',exact=True).click();j.get_by_label('Código do convite da equipe').fill(code);j.get_by_text('Entrar na equipe',exact=True).click()
   j.wait_for_url(joined);j.locator('#app').wait_for(state='visible');j.locator('#nav button[data-view=team]').click()
   j.get_by_text('Voltar ao meu workspace',exact=True).wait_for()
   assert j.get_by_text('＋ Convidar',exact=True).count()==0 and calls==[{'code':code}]
   j.locator('#settings').click();assert j.get_by_text('Encerrar servidor local',exact=True).count()==0 and j.get_by_text('Configurar armazenamento central',exact=True).count()==0 and j.get_by_text('Criar backup',exact=True).count()==0
   j.close();print('PASS separate joined desktop origin, scoped identity, owner-only host controls hidden')
   # Confirm owner revocation logs out member and asks native cache to clear.
   p.locator('#nav button[data-view=team]').click();p.once('dialog',lambda dlg:dlg.accept());p.locator('.team-member').filter(has_text='Rafa Teste').get_by_text('Revogar acesso',exact=True).click()
   m.locator('#gate').wait_for(state='visible',timeout=15000);assert m.evaluate('window.__revoked')>0
   assert any(v['id']==editor['id'] and v['active']==False for v in api('team_members',space=team)['members'])
   print('PASS revocation clears member session while retaining roster history')
   # NAS: mocked localhost-only API; no write before consent.
   writes=[]
   def storage(route):
    assert route.request.headers.get('x-orbis-local')=='1'
    if route.request.method=='GET':route.fulfill(json={'path':'C:/OrbisData','external':False})
    else:
     writes.append(route.request.post_data_json);route.fulfill(json={'path':'Z:/Equipe/OrbisData','files':3,'bytes':1000,'restartRequired':True})
   p.route('**/orbis/storage',storage);p.route('**/orbis/storage/select',lambda route:route.fulfill(json={'folder':'Z:/Equipe'}))
   p.locator('#settings').click();settings_topic(p,'workspace');p.get_by_text('Configurar armazenamento central',exact=True).click();p.get_by_role('heading',name='Armazenamento central / NAS').wait_for()
   p.get_by_text('Escolher pasta…',exact=True).click();p.wait_for_timeout(150);assert p.get_by_label('Pasta central existente').input_value()=='Z:/Equipe'
   p.get_by_text('Copiar e migrar',exact=True).click();assert not writes
   p.locator('.backup-consent input').check();p.get_by_text('Copiar e migrar',exact=True).click();p.get_by_role('heading',name='Armazenamento migrado').wait_for();assert writes==[{'folder':'Z:/Equipe','confirm':True}]
   print('PASS NAS picker and verified-completion UI; no writes before consent')
   print('Browser errors',errors);assert not errors
   b.close()
 finally:
  server.terminate();server.wait()
