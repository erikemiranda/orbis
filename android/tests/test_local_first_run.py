from pathlib import Path
from playwright.sync_api import sync_playwright
import mimetypes,json,os
here=Path(__file__).resolve().parent
scratch=here.parents[1]
assets=Path(os.environ.get('ORBIS_LOCAL_UI_ASSETS',str(here.parent/'assets/local-ui')))
if not assets.is_dir():assets=here.parent/'patched/orbis-public/android/assets/local-ui'
chromium=os.environ.get('CHROMIUM',str(scratch/'mandelbind-player/web/testing/chromium-local/local/usr/lib/chromium/chromium-headless-shell'))
if not Path(chromium).is_file():chromium=None

with sync_playwright() as pw:
 browser=pw.chromium.launch(executable_path=chromium,headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
 for mode in ['fresh','legacy-bad','catalog-bad']:
  ctx=browser.new_context(viewport={'width':390,'height':780},is_mobile=True,has_touch=True,device_scale_factor=2)
  net=[];page=ctx.new_page()
  def handle(r):
   path=assets/r.request.url.split('/')[-1].split('?')[0]
   if not r.request.url.startswith('https://orbis-local.invalid/') or not path.is_file():net.append(r.request.url);r.abort();return
   mime='text/javascript' if path.suffix in ['.js','.mjs'] else mimetypes.guess_type(str(path))[0] or 'application/octet-stream';r.fulfill(path=path,content_type=mime)
  ctx.route('**/*',handle)
  page.add_init_script('''window.calls=0;window.OrbisLocalNative={readCatalog:()=>'''+json.dumps('!' if mode=='catalog-bad' else '')+'''||localStorage.getItem('test-catalog')||'',readLegacy:()=>'''+json.dumps('!' if mode=='legacy-bad' else json.dumps({'schema':1,'profile':{},'projects':[]}))+''',commitCatalog:(expected,json)=>{window.calls++;let old=JSON.parse(localStorage.getItem('test-catalog')||'null');if((old?.revision??-1)!==expected)return false;localStorage.setItem('test-catalog',json);return true},openBrowser:()=>true,connectComputer:()=>{},checkUpdate:()=>{},closeLocal:()=>{}}''')
  page.add_init_script("localStorage.setItem('orbis_locale_v1','pt')");page.goto('https://orbis-local.invalid/index.html')
  if mode=='fresh':
   page.locator('#dialog').wait_for();assert page.locator('#dialog-title').inner_text()=='Configure seu perfil'
   assert page.locator('html').get_attribute('data-theme')=='light'
   assert page.locator('html').get_attribute('data-font')=='ibmplex'
   assert page.evaluate("document.fonts.load('400 14px \"IBM Plex Sans\"').then(f=>f.length===1&&f[0].status==='loaded')")
   assert not page.locator('#dialog-close').is_visible() and not page.locator('#dialog-cancel').is_visible()
   page.get_by_label('Seu nome').fill('Pessoa local');page.locator('#dialog-submit').click();page.wait_for_timeout(300);assert page.evaluate("JSON.parse(localStorage.getItem('test-catalog')).profile.name")=='Pessoa local'
   assert page.evaluate("Object.keys(JSON.parse(localStorage.getItem('test-catalog')).states).length") == 1
   print('PASS fresh install creates local profile and default space without code or network')
  else:
   page.locator('#login-status').wait_for();page.wait_for_timeout(800);assert page.evaluate('window.calls')==0 and page.evaluate("localStorage.getItem('test-catalog')") is None
   assert page.locator('#gate').is_visible();assert 'dados locais' in page.locator('#login-status').inner_text()
   print('PASS',mode,'does not write or replace previous data; recovery warning')
  assert not net,net
  ctx.close()
 browser.close()
