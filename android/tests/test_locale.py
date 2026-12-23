from pathlib import Path
from playwright.sync_api import sync_playwright
import mimetypes,json,os
assets=Path(os.environ.get('ORBIS_LOCAL_UI_ASSETS',str(Path(__file__).resolve().parents[1]/'assets/local-ui'))).resolve()
chromium=os.environ.get('CHROMIUM') or None
evidence=Path(os.environ.get('ORBIS_LOCALE_EVIDENCE','/tmp/orbis-locale-evidence'));evidence.mkdir(parents=True,exist_ok=True)
with sync_playwright() as pw:
 b=pw.chromium.launch(executable_path=chromium,headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
 for portrait in (False,True):
  ctx=b.new_context(viewport={'width':390 if portrait else 1440,'height':760 if portrait else 900},locale='pt-BR',is_mobile=portrait,has_touch=portrait)
  page=ctx.new_page();net=[];errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
  def route(r):
   p=assets/r.request.url.split('/')[-1].split('?')[0]
   if not r.request.url.startswith('https://orbis-local.invalid/') or not p.is_file():net.append(r.request.url);r.abort();return
   mime='text/javascript' if p.suffix in ['.js','.mjs'] else mimetypes.guess_type(str(p))[0] or 'application/octet-stream'
   r.fulfill(path=p,content_type=mime,headers={'X-Content-Type-Options':'nosniff'})
  ctx.route('**/*',route)
  page.add_init_script("""window.OrbisLocalNative={readCatalog:()=>localStorage.getItem('test-catalog')||'',readLegacy:()=>JSON.stringify({schema:1,profile:{},projects:[]}),commitCatalog:(expected,json)=>{let old=JSON.parse(localStorage.getItem('test-catalog')||'null');if((old?.revision??-1)!==expected)return false;localStorage.setItem('test-catalog',json);return true},openBrowser:()=>true,connectComputer:()=>{},checkUpdate:()=>{},closeLocal:()=>{},getAppLocale:()=>localStorage.getItem('fake-native-locale')||'',setAppLocale:v=>{localStorage.setItem('fake-native-locale',v);return true}}""")
  page.goto('https://orbis-local.invalid/index.html')
  assert page.evaluate('window.OrbisI18n.code')=='en'
  page.locator('#dialog').wait_for();assert page.locator('#dialog-title').inner_text()=='Set up your profile'
  def tr(s):return page.evaluate('s=>window.OrbisI18n.t(s)',s)
  page.get_by_label(tr('Seu nome'),exact=True).fill('Pessoa local — Untouched user title')
  page.locator('#dialog-submit').click();page.locator('#app').wait_for(state='visible')
  page.get_by_text('Your workspace.',exact=True).wait_for()
  page.get_by_role('button',name='Skip tour').click(timeout=10000)
  def settings(topic):
   if page.locator('#menu').get_attribute('aria-expanded')=='false' or not page.locator('#settings').is_visible():page.locator('#menu').click()
   page.locator('#settings').click()
   page.locator('#dialog').wait_for(state='visible')
   if page.locator('.settings-compact').is_visible():page.locator('.settings-compact').select_option(topic)
   else:page.locator('#settings-tab-'+topic).click()
  page.screenshot(path=str(evidence/('locale-en-portrait.png' if portrait else 'locale-en-desktop.png')))
  settings('appearance')
  assert page.get_by_label(tr('Tema'),exact=True).input_value()=='light'
  assert page.get_by_label(tr('Fonte'),exact=True).input_value()=='ibmplex'
  switch=page.get_by_label(tr('Alternar automaticamente entre tema diurno e noturno'),exact=True)
  assert not switch.is_checked()
  switch.check()
  assert page.get_by_label(tr('Tema diurno'),exact=True).is_visible()
  assert page.get_by_label(tr('Tema noturno'),exact=True).is_visible()
  page.screenshot(path=str(evidence/('locale-en-auto-theme-portrait.png' if portrait else 'locale-en-auto-theme-desktop.png')))
  page.locator('#dialog-close').click()
  for lang in ('fr','es','pt','en'):
   settings('general')
   chooser=page.locator('#dialog').get_by_label(tr('Idioma'),exact=True)
   chooser.select_option(lang)
   page.wait_for_function("window.OrbisI18n?.code==="+json.dumps(lang))
   page.locator('#app').wait_for(state='visible')
   assert page.evaluate("JSON.parse(localStorage.getItem('test-catalog')).profile.name")=='Pessoa local — Untouched user title'
   assert page.get_by_text(tr('Seu espaço de trabalho.'),exact=True).is_visible()
   assert page.locator('html').get_attribute('lang').startswith(lang)
   print('PASS locale',lang,'portrait',portrait,flush=True)
  assert not errors,errors;assert not net,net
  ctx.close()
 b.close()
