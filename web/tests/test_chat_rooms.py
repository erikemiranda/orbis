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

   a=api('space_token',{'spaceId':team,'role':'write','label':'Pessoa A'});c=api('space_token',{'spaceId':team,'role':'write','label':'Pessoa B'})
   api('profile_update',{'name':'Pessoa A','avatar':'fox','position':'Designer','company':'Estúdio'},token=a['token'])
   api('profile_update',{'name':'Pessoa B','avatar':'cat'},token=c['token'])
   def open_page(token,host=False):
    p=b.new_page(viewport={'width':1280,'height':900});p.on('pageerror',lambda e:errors.append(str(e)))
    p.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done')")
    if host:
     p.route('**/orbis/local',lambda r:r.fulfill(json={'token':token,'fingerprint':'a'*64,'pairingCodes':[]}))
     p.route('**/orbis/storage',lambda r:r.fulfill(json={'path':'C:/OrbisData','external':True}))
     p.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}))
    else:p.add_init_script('window.MirandeskAndroid={restoreSession:()=>'+json.dumps(token)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{}}')
    p.goto(url);p.locator('#app').wait_for(state='visible');p.locator('#spaces').select_option(team);p.locator('#nav button[data-view=chat]').click();return p
   p=open_page(owner,True);p.get_by_text('Gerenciar salas',exact=True).click();p.get_by_label('Nome da nova sala').fill('Diretoria');p.get_by_text('Adicionar sala',exact=True).click();p.get_by_label('Acesso de Pessoa A').check();p.get_by_text('Salvar salas',exact=True).click();p.locator('#dialog').wait_for(state='hidden');p.get_by_role('button',name='🔒 Diretoria').wait_for()
   room=next(c for c in team_state()['chatChannels'] if c['title']=='Diretoria')['id']
   p.get_by_role('button',name='🔒 Diretoria').click()
   file=d/'diretoria.txt';file.write_text('Ficheiro privado')
   with p.expect_file_chooser() as chooser:p.get_by_text('＋ Arquivo',exact=True).click()
   chooser.value.set_files(str(file));p.locator('.attachments').get_by_text('diretoria.txt',exact=False).wait_for()
   p.locator('#chat-compose').fill('Discussão privada');p.get_by_text('Enviar ↗',exact=True).click();p.get_by_text('Discussão privada',exact=True).wait_for()
   state=team_state();assert state['messages'][0]['channelId']==room and state['files'][0]['channelId']==room
   allowed=open_page(a['token']);allowed.get_by_role('button',name='🔒 Diretoria').click();allowed.get_by_text('Discussão privada',exact=True).wait_for();allowed.get_by_text('↓ diretoria.txt',exact=False).wait_for();assert allowed.get_by_text('Gerenciar salas',exact=True).count()==0
   denied=open_page(c['token']);denied.get_by_role('button',name='# Geral').wait_for();assert not denied.get_by_role('button',name='🔒 Diretoria').count();assert not denied.get_by_text('Discussão privada',exact=True).count();assert not denied.locator('#nav button[data-view=manager]').count()
   denied.locator('#nav button[data-view=files]').click();assert not denied.get_by_text('diretoria.txt',exact=False).count()
   allowed.locator('#chat-compose').fill('Mensagem da pessoa A');allowed.get_by_text('Enviar ↗',exact=True).click();p.get_by_text('Mensagem da pessoa A',exact=True).wait_for();p.locator('#messages-chat').get_by_text('Designer · Estúdio',exact=True).wait_for()
   p.get_by_text('Gerenciar salas',exact=True).click();p.get_by_label('Acesso de Pessoa A').uncheck();p.get_by_text('Salvar salas',exact=True).click();allowed.get_by_role('button',name='🔒 Diretoria').wait_for(state='detached');assert not allowed.get_by_text('Discussão privada',exact=True).count()
   print('PASS restricted room manager, member selection, private uploads, author position/company and live revocation')
   assert not errors,errors
   b.close()
 finally:
  server.terminate();server.wait()
