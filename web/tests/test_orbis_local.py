"""Test Orbis-specific local pairing, platform bridge snapshots, AI availability and stop UI."""
import os, tempfile, subprocess, hashlib, secrets, shutil, time, json, urllib.request, socket
from pathlib import Path
from playwright.sync_api import sync_playwright
def settings_topic(page,key):
 if page.locator('.settings-compact').is_visible():page.locator('.settings-compact').select_option(key)
 else:page.locator('#settings-tab-'+key).click()
root=Path(__file__).resolve().parents[2]
php=os.environ.get('ORBIS_PHP') or shutil.which('php') or 'php'
lib=os.environ.get('ORBIS_PHP_LIB',os.environ.get('LD_LIBRARY_PATH',''))
chromium=os.environ.get('ORBIS_CHROMIUM') or shutil.which('chromium') or shutil.which('google-chrome')
out=root/'web/testing';out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as tmp:
 d=Path(tmp);public=d/'public';shutil.copytree(root/'web/public',public);shutil.copy(root/'server/public/api.php',public)
 (d/'data').mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,data=None,space=''):
   req=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=None if data is None else json.dumps(data).encode())
   return json.load(urllib.request.urlopen(req))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'initials'})
  space=api('space_create',{'name':'Fixture Orbis','kind':'personal'})['space']['id']
  def add(entity,item):return api('mutate',{'entity':entity,'op':'upsert','item':item},space)['item']
  note=add('note',{'title':'Fixture note','body':'A note'*1000,'links':[]})
  gone=add('note',{'title':'Deleted private note','body':'DO NOT CACHE','links':[]})
  api('mutate',{'entity':'note','op':'delete','item':{'id':gone['id']}},space)
  add('task',{'title':'Fixture task','status':'todo','priority':'high','dueDate':'2027-01-01'})
  add('event',{'title':'Fixture event','start':'2027-01-01T14:00:00Z','end':'2027-01-01T15:00:00Z'})
  add('message',{'text':'Private chat does not belong in cache','fileIds':[]})
  with sync_playwright() as pw:
   b=pw.chromium.launch(headless=True,executable_path=chromium,args=['--no-sandbox','--disable-dev-shm-usage'])
   mobile=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
   mobile.add_init_script("localStorage.setItem('orbis_locale_v1','pt')");mobile.set_default_timeout(7000);mobile.on('pageerror',lambda e: print('MOBILE PAGE ERROR',e,flush=True))
   mobile.add_init_script('window.__snapshots=[];window.MirandeskAndroid={restoreSession:()=>'+json.dumps(token)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{},refreshTasksWidget:()=>{},cacheOfflineSnapshot:(s)=>window.__snapshots.push(JSON.parse(s))};')
   mobile.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");mobile.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));mobile.goto(url+'?widget=tasks&space='+space);mobile.get_by_text('Fixture task',exact=True).wait_for()
   assert mobile.locator('html').get_attribute('data-theme')=='light' and mobile.locator('html').get_attribute('data-font')=='ibmplex'
   assert mobile.evaluate("document.fonts.load('400 14px \"IBM Plex Sans\"').then(f=>f.length===1&&f[0].status==='loaded')")
   assert mobile.locator('body').evaluate('(n)=>getComputedStyle(n).fontFamily').startswith('\"IBM Plex Sans\"')
   snapshot=mobile.evaluate('window.__snapshots.at(-1)')
   assert set(snapshot)=={'space','revision','notes','tasks','events'}
   assert snapshot['space']['id']==space and snapshot['tasks'][0]['title']=='Fixture task' and snapshot['events'][0]['title']=='Fixture event'
   assert len(snapshot['notes'])==1 and snapshot['notes'][0]['title']=='Fixture note' and snapshot['notes'][0]['body'].endswith('[Prévia abreviada]')
   assert len(json.dumps(snapshot).encode())<900000 and token not in json.dumps(snapshot) and 'DO NOT CACHE' not in json.dumps(snapshot)
   print('PASS authenticated bounded native snapshot, active scope, no chat/files/token/deleted records')
   mobile.locator('#menu').click();mobile.locator('#settings').click();settings_topic(mobile,'appearance')
   mobile.get_by_label('Tema',exact=True).select_option('sepia');mobile.get_by_label('Fonte',exact=True).select_option('sans');mobile.get_by_label('Tamanho do texto',exact=True).select_option('large')
   assert mobile.locator('html').get_attribute('data-theme')=='sepia' and 'system-ui' in mobile.locator('body').evaluate('(e)=>getComputedStyle(e).fontFamily')
   mobile.locator('#dialog-close').click();mobile.reload();mobile.locator('#app').wait_for(state='visible')
   assert mobile.locator('html').get_attribute('data-theme')=='sepia' and mobile.locator('html').get_attribute('data-size')=='large'
   mobile.close()
   page=b.new_page(viewport={'width':1440,'height':900});page.add_init_script("localStorage.setItem('orbis_locale_v1','pt')")
   local_fail=[0];local_calls=[]
   def local_boot(route):
    local_calls.append(route.request.url)
    if local_fail[0]>0:
     local_fail[0]-=1;route.abort('connectionfailed');return
    assert route.request.headers.get('x-orbis-local')=='1'
    route.fulfill(json={'token':token,'fingerprint':'a'*64,'pairingCodes':[{'address':'192.168.1.44','code':'orbis1|https://192.168.1.44:8765|'+'a'*64+'|'+token}]})
   page.route('**/orbis/local',local_boot);page.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");page.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));page.goto(url);page.get_by_text('Seu espaço de trabalho.',exact=True).wait_for()
   page.locator('#nav button').filter(has_text='IA opcional').click()
   assert page.locator('#page option[value=online]').evaluate('(n)=>n.disabled'),page.locator('#page option[value=online]').evaluate('(n)=>n.outerHTML')
   assert not page.locator('#page option[value=local]').evaluate('(n)=>n.disabled')
   local_fail[0]=3
   page.locator('#settings').click();settings_topic(page,'sync');page.get_by_text('Gerar código de pareamento',exact=True).click()
   page.get_by_text('O servidor local não respondeu.',exact=False).wait_for()
   local_fail[0]=1
   page.get_by_text('Tentar novamente',exact=True).click()
   page.get_by_role('heading',name='Parear com o celular').wait_for()
   assert page.locator('.pairing-code').input_value().endswith('|'+token)
   assert page.locator('.pairing-qr').evaluate("(c)=>c.width>100&&c.getContext('2d').getImageData(0,0,c.width,c.height).data.some((v,i)=>i%4===0&&v<35)")
   page.get_by_role('button',name='Fechar',exact=True).first.click()
   page.locator('#settings').click();settings_topic(page,'appearance')
   page.get_by_label('Tema',exact=True).select_option('light');page.get_by_label('Cor de destaque',exact=True).select_option('purple');page.get_by_label('Fonte',exact=True).select_option('serif');page.get_by_label('Tamanho do texto',exact=True).select_option('large')
   assert page.locator('html').get_attribute('data-theme')=='light'
   assert page.locator('body').evaluate('(e)=>getComputedStyle(e).backgroundColor')!='rgb(27, 34, 39)'
   page.screenshot(path=str(out/'orbis-theme-light.png'))
   assert page.locator('#dialog-submit').is_hidden();page.locator('#dialog-close').click();page.wait_for_timeout(100);assert page.locator('html').get_attribute('data-theme')=='light'
   page.locator('#settings').click();settings_topic(page,'appearance')
   page.get_by_label('Tema',exact=True).select_option('black');page.get_by_label('Cor de destaque',exact=True).select_option('amber');page.get_by_label('Fonte',exact=True).select_option('sans');page.get_by_label('Tamanho do texto',exact=True).select_option('large')
   page.locator('#dialog-close').click();page.reload();page.locator('#app').wait_for(state='visible')
   assert page.locator('html').get_attribute('data-theme')=='black' and page.locator('html').get_attribute('data-font')=='sans' and page.locator('html').get_attribute('data-size')=='large'
   page.locator('#settings').click();settings_topic(page,'appearance');page.get_by_text('Restaurar aparência padrão',exact=True).click();page.locator('#dialog-close').click()
   assert page.locator('html').get_attribute('data-theme')=='light' and page.locator('html').get_attribute('data-font')=='ibmplex'
   print('PASS themes, accents, typography, instant auto-apply, close, reset, desktop/mobile persistence')
   backup_requests=[]
   def backup_route(route):
    assert route.request.headers.get('x-orbis-local')=='1'
    if route.request.method=='GET':route.fulfill(json={'available':True,'mode':'snapshot','suggestedFolders':[]})
    else:
     body=route.request.post_data_json;backup_requests.append(body)
     route.fulfill(json={'path':'G:/Meu Drive/Orbis/fixture.zip','bytes':10000,'files':1,'sha256':'a'*64})
   def select_route(route):
    assert route.request.headers.get('x-orbis-local')=='1' and route.request.method=='POST'
    route.fulfill(json={'folder':'G:/Meu Drive/Orbis'})
   page.route('**/orbis/backup',backup_route);page.route('**/orbis/backup/select',select_route)
   page.locator('#settings').click();settings_topic(page,'workspace');page.get_by_text('Criar backup',exact=True).click();page.get_by_role('heading',name='Backup do workspace').wait_for()
   page.get_by_text('Escolher pasta…',exact=True).click();page.wait_for_timeout(100)
   assert page.get_by_label('Pasta existente no computador').input_value()=='G:/Meu Drive/Orbis'
   page.get_by_text('Criar backup',exact=True).click();assert not backup_requests and page.evaluate("localStorage.getItem('orbis_backup_folder_v1')") is None
   page.locator('.backup-consent input').check();page.get_by_text('Criar backup',exact=True).click();page.get_by_role('heading',name='Backup concluído').wait_for()
   assert backup_requests==[{'folder':'G:/Meu Drive/Orbis','confirm':True}] and page.evaluate("localStorage.getItem('orbis_backup_folder_v1')")=='G:/Meu Drive/Orbis'
   page.get_by_role('button',name='Fechar',exact=True).first.click()
   print('PASS manual Drive-folder backup UI and explicit consent, no writes before approval')
   page.locator('#settings').click();settings_topic(page,'sync')
   stops=[]
   def stop_route(route):
    stops.append((route.request.method,route.request.headers.get('x-orbis-local')))
    route.fulfill(json={'ok':True})
   page.route('**/orbis/stop',stop_route)
   page.once('dialog',lambda d:d.dismiss())
   page.get_by_text('Encerrar servidor local',exact=True).click()
   assert not stops
   page.once('dialog',lambda d:d.accept())
   page.get_by_text('Encerrar servidor local',exact=True).click()
   page.get_by_text('Servidor local encerrado. Abra o Orbis novamente no computador para continuar.',exact=True).wait_for()
   assert stops==[('POST','1')]
   print('PASS automatic loopback auth, local QR rendering, online AI availability, confirmed shutdown only')
   b.close()
 finally:
  server.terminate();server.wait()
