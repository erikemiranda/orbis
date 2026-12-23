from pathlib import Path
from playwright.sync_api import sync_playwright, expect
from datetime import datetime,timezone
import hashlib,mimetypes,json,os,shutil,subprocess,socket,secrets,time,tempfile,urllib.request
root=Path(os.environ.get('ORBIS_ROOT',str(Path(__file__).resolve().parents[2])))
here=Path(__file__).resolve().parent
chromium=os.environ.get('CHROMIUM',str(root.parent/'mandelbind-player/web/testing/chromium-local/local/usr/lib/chromium/chromium-headless-shell'))
php=os.environ.get('ORBIS_PHP') or shutil.which('php') or str(root.parent/'mandelbind-player/web/testing/php-local/local/usr/bin/php8.4')
lib=os.environ.get('ORBIS_PHP_LIB') or str(root.parent/'mandelbind-player/web/testing/php-local/local/usr/lib/x86_64-linux-gnu')
def moment(h,m,s=0):return datetime(2026,12,23,h,m,s,tzinfo=timezone.utc)
def settings(page):
 page.wait_for_timeout(600)
 if page.locator('#dialog').evaluate('(e)=>e.open') and page.locator('#dialog-close').is_visible():page.locator('#dialog-close').click()
 if page.locator('#menu').is_visible() and not page.locator('#settings').is_visible():page.locator('#menu').click()
 page.locator('#settings').click()
 if page.locator('.settings-compact').is_visible():page.locator('.settings-compact').select_option('appearance')
 else:page.locator('#settings-tab-appearance').click()
def check(page,mode,read):
 html=page.locator('html')
 def theme(value):expect(html).to_have_attribute('data-theme',value)
 def shift(h,m,s=0,event='focus'):
  page.clock.set_system_time(moment(h,m,s))
  if event:page.evaluate('(e)=>window.dispatchEvent(new Event(e))',event)
 def pref():return page.evaluate(read)
 def open_settings():settings(page)
 def label(s):return page.get_by_label(s,exact=True)
 open_settings()
 auto=label('Alternar automaticamente entre tema diurno e noturno')
 assert not auto.is_checked()
 assert not label('Tema diurno').is_visible()
 label('Tema').select_option('black');theme('black')
 assert pref()['theme']=='black' and not pref()['autoTheme']['enabled']
 auto.check();theme('light')
 assert pref()['theme']=='black' and pref()['autoTheme']['enabled']
 label('Tema diurno').select_option('sepia');theme('sepia')
 label('Tema noturno').select_option('graphite')
 shift(19,0);theme('graphite')
 assert pref()['theme']=='black'
 shift(7,0);theme('sepia')
 auto.uncheck();theme('black')
 assert not pref()['autoTheme']['enabled']
 auto.check()
 label('Início do dia').fill('19:00');label('Início do dia').dispatch_event('change')
 assert label('Início do dia').input_value()=='07:00' # equal times rejected
 label('Início do dia').fill('22:00');label('Início do dia').dispatch_event('change')
 shift(12,0);label('Início da noite').fill('05:00');label('Início da noite').dispatch_event('change');theme('graphite')
 shift(23,0);theme('sepia')
 shift(4,59,58);theme('sepia')
 page.clock.fast_forward(16000);theme('graphite')
 assert pref()['theme']=='black' and pref()['autoTheme']['dayStart']=='22:00'
 page.locator('#dialog-close').click()
 shift(23,30)
 page.reload();expect(page.locator('#app')).to_be_visible();theme('sepia')
 assert pref()['theme']=='black'
 open_settings();auto=label('Alternar automaticamente entre tema diurno e noturno');assert auto.is_checked()
 auto.uncheck();theme('black')
 page.locator('#dialog-close').click()
 page.reload();theme('black')
 open_settings();page.get_by_text('Restaurar aparência padrão',exact=True).click();theme('light')
 assert pref()['autoTheme']=={'enabled':False,'dayTheme':'light','nightTheme':'graphite','dayStart':'07:00','nightStart':'19:00'}
 print('PASS',mode,'default off, day/night exact boundaries, manual persists, customized themes/times, equal time rejected, overnight, periodic refresh, reload, reset')
with sync_playwright() as pw:
 b=pw.chromium.launch(executable_path=chromium,headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
 ctx=b.new_context(viewport={'width':1300,'height':850},locale='pt-BR',timezone_id='UTC')
 page=ctx.new_page();page.set_default_timeout(5000);page.clock.install(time=moment(12,0));assets=Path(os.environ.get('ORBIS_LOCAL_UI_ASSETS',str(root/'android/assets/local-ui')));net=[]
 def handle(r):
  path=assets/r.request.url.split('/')[-1].split('?')[0]
  if not r.request.url.startswith('https://orbis-local.invalid/') or not path.is_file():net.append(r.request.url);r.abort();return
  mime='text/javascript' if path.suffix in ['.js','.mjs'] else mimetypes.guess_type(str(path))[0] or 'application/octet-stream';r.fulfill(path=path,content_type=mime)
 ctx.route('**/*',handle)
 page.add_init_script('''window.OrbisLocalNative={readCatalog:()=>localStorage.getItem('test-catalog')||'',readLegacy:()=>JSON.stringify({schema:1,profile:{id:'test-local-profile-1234',name:'Pessoa local',avatar:'initials'},projects:[]}),commitCatalog:(expected,json)=>{let old=JSON.parse(localStorage.getItem('test-catalog')||'null');if((old?.revision??-1)!==expected)return false;localStorage.setItem('test-catalog',json);return true},openBrowser:()=>true,connectComputer:()=>{},checkUpdate:()=>{},closeLocal:()=>{}}''')
 page.add_init_script("localStorage.setItem('orbis_locale_v1','pt')");page.goto('https://orbis-local.invalid/index.html')
 expect(page.locator('#app')).to_be_visible();page.wait_for_timeout(600)
 check(page,'local Android',"""()=>JSON.parse(window.OrbisLocalAPI.prefGet('ui:orbis_appearance_v1'))""")
 assert not net,net
 ctx.close()
 with tempfile.TemporaryDirectory() as tmp:
  d=Path(tmp);public=d/'public';shutil.copytree(Path(os.environ.get('ORBIS_WEB_ASSETS',str(root/'web/public'))),public);shutil.copy(root/'server/public/api.php',public)
  (d/'data').mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
  sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
  server=subprocess.Popen([php,'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':lib},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   def api(action,data=None,space=''):
    req=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=None if data is None else json.dumps(data).encode())
    return json.load(urllib.request.urlopen(req))
   for _ in range(60):
    try:api('session');break
    except OSError:time.sleep(.1)
   api('profile_update',{'name':'Admin Teste','avatar':'initials'})
   page=b.new_page(viewport={'width':1300,'height':850},locale='pt-BR',timezone_id='UTC')
   page.clock.install(time=moment(12,0))
   page.route('**/orbis/local',lambda r:r.fulfill(json={'token':token,'fingerprint':'a'*64,'pairingCodes':[]}))
   page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');localStorage.setItem('orbis_locale_v1','pt')")
   page.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.12','currentVersionCode':10112}))
   page.goto(url);expect(page.locator('#app')).to_be_visible()
   check(page,'connected web',"""()=>JSON.parse(localStorage.getItem('orbis_appearance_v1'))""")
  finally:server.terminate();server.wait(timeout=5)
 b.close()
