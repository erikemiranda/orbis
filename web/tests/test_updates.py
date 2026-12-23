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
   p=b.new_page(viewport={'width':1280,'height':900});p.on('pageerror',lambda e:errors.append(str(e)))
   p.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done')")
   p.route('**/orbis/local',lambda r:r.fulfill(json={'token':owner,'fingerprint':'a'*64,'pairingCodes':[]}))
   p.route('**/orbis/storage',lambda r:r.fulfill(json={'path':'C:/OrbisData','external':True}))
   checks=[];downloads=[];mode=['current']
   def status(r):
    assert r.request.headers.get('x-orbis-local')=='1';checks.append(r.request.url)
    state=mode[0]
    if len(checks)==1:state='checking'
    r.fulfill(json={'status':state,'currentVersion':'1.1.2','currentVersionCode':10102,**({'latestVersion':'1.1.3','latestVersionCode':10103,'downloadAllowed':True} if state=='available' else {})})
   p.route('**/orbis/update/status**',status)
   def download(r):
    downloads.append(r.request.post_data_json);assert r.request.headers.get('x-orbis-local')=='1'
    r.fulfill(json={'path':'C:/Downloads/Orbis.exe','bytes':1234,'sha256':'b'*64})
   p.route('**/orbis/update/download',download)
   p.goto(url);p.get_by_text('Orbis 1.1.2 · Atualizado',exact=True).wait_for();assert len(checks)>=2 and checks[0].endswith('refresh=1')
   p.locator('#desktop-version').click();p.get_by_role('heading',name='Atualizações do Orbis').wait_for();assert '1.1.2' in p.locator('#dialog-body').inner_text()
   mode[0]='available';p.get_by_text('Verificar agora',exact=True).click();p.get_by_text('Nova versão: 1.1.3',exact=True).wait_for();assert downloads==[]
   p.once('dialog',lambda d:d.dismiss());p.get_by_text('Baixar nova versão',exact=True).click();assert downloads==[]
   p.once('dialog',lambda d:d.accept());p.get_by_text('Baixar nova versão',exact=True).click();p.get_by_role('heading',name='Atualização baixada').wait_for();assert downloads==[{'confirm':True}]
   p.get_by_text('C:/Downloads/Orbis.exe',exact=True).wait_for();p.locator('#dialog-close').click()
   mode[0]='offline';p.evaluate("document.dispatchEvent(new Event('visibilitychange'))");p.get_by_text('Orbis 1.1.2 · Não verificado',exact=True).wait_for();p.close()
   print('PASS startup checks/polls, manual available, cancel/no downloads, verified download after confirm, visibility recheck offline')
   native=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);native.on('pageerror',lambda e:errors.append(str(e)))
   native.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');window.__checks=0;window.MirandeskAndroid={restoreSession:()=>"+json.dumps(owner)+",rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{},checkPublicUpdate:()=>{window.__checks++;return true}}")
   native.route('**/orbis/update/status**',lambda r: (_ for _ in ()).throw(Exception('native must not use local desktop updater')))
   native.goto(url);native.locator('#app').wait_for(state='visible');native.locator('#menu').click();native.locator('#settings').click();settings_topic(native,'updates');native.get_by_text('Verificar atualizações',exact=True).click();assert native.evaluate('window.__checks')==1
   print('PASS native update bridge only, no desktop HTTP')
   assert not errors,errors
   b.close()
 finally:
  server.terminate();server.wait()
