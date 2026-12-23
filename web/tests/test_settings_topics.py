import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2];base=root.parent;app=root.name
prev=base/'mandelbind-player/web/testing';php=prev/'php-local/local/usr/bin/php8.4';lib=prev/'php-local/local/usr/lib/x86_64-linux-gnu';chromium=prev/'chromium-local/local/usr/lib/chromium/chromium-headless-shell'
with tempfile.TemporaryDirectory(prefix='settings-topic-qa-') as tmp:
 d=Path(tmp);public=d/'public';shutil.copytree(root/'web/public',public);shutil.copy(root/'server/public/api.php',public);shutil.copy(root/'android/assets/android-layout.css',public/'android-layout.css');data=d/'data';data.mkdir()
 token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)}
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,body=None,space='',code=token):
   rq=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=None if body is None else json.dumps(body).encode())
   return json.load(urllib.request.urlopen(rq))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  if app!='mirandesk':api('profile_update',{'name':'Synthetic owner','avatar':'initials'})
  sp=api('space_create',{'name':'Synthetic workspace','kind':'project'})['space']['id'];read=api('space_token',{'spaceId':sp,'role':'read','label':'Synthetic Reader'})['token']
  if app!='mirandesk':api('profile_update',{'name':'Synthetic reader','avatar':'initials'},code=read)
  api('mutate',{'entity':'board','op':'upsert','item':{'title':'Synthetic canvas'}},space=sp)
  api('mutate',{'entity':'note','op':'upsert','item':{'title':'Synthetic note','body':'Text','links':[]}},space=sp)
  with sync_playwright() as pw:
   browser=pw.chromium.launch(executable_path=str(chromium),headless=True,args=['--no-sandbox','--disable-dev-shm-usage']);errors=[]
   for width,height,role,code in [(1440,900,'owner',token),(960,540,'owner',token),(390,780,'owner',token),(285,340,'owner',token),(390,780,'read',read)]:
    page=browser.new_page(viewport={'width':width,'height':height},has_touch=width<1000);page.on('pageerror',lambda e:errors.append(str(e)))
    if app!='mirandesk':
     page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');localStorage.setItem('orbis_storage_setup_v1:"+'a'*64+"','chosen')")
    if width<1000 or role=='read':
     page.add_init_script("window.MirandeskAndroid={restoreSession:()=>"+json.dumps(code)+",rememberSession:()=>true,sessionReady:()=>true,forgetSession:()=>true,checkForUpdate:()=>{window.__check=true},openInternalBrowser:(url)=>{window.__quickURL=url;return true}}")
    elif app!='mirandesk':
     page.route('**/orbis/local',lambda r:r.fulfill(json={'token':code,'fingerprint':'a'*64,'pairingCodes':[]}))
     page.route('**/orbis/storage',lambda r:r.fulfill(json={'path':'C:/Fixture','external':True}))
    page.goto(url)
    if width<1000:page.evaluate("new Promise(r=>{let l=document.createElement('link');l.rel='stylesheet';l.href='/android-layout.css';l.onload=r;document.head.append(l)})")
    if app=='mirandesk' and width>=1000:page.locator('#code').fill(code);page.locator('#login-form button').click()
    page.locator('#app').wait_for(state='visible');page.locator('.dock-panel').wait_for();page.wait_for_timeout(200)
    if page.locator('#menu').is_visible():page.locator('#menu').click()
    page.locator('#settings').click();dialog=page.locator('#dialog.settings-dialog');dialog.wait_for(state='visible')
    compact=width<=620
    assert page.locator('.settings-compact').is_visible()==compact
    assert page.locator('.settings-topics').is_visible()!=compact
    def choose(key):
     if compact:page.locator('.settings-compact').select_option(key)
     else:page.locator('#settings-tab-'+key).click()
     assert page.locator('.settings-pane:visible').count()==1
     assert page.locator('#settings-pane-'+key).is_visible()
    # All permitted topic selection and layout within viewport.
    keys=page.locator('.settings-topic').evaluate_all("(nodes)=>nodes.map(n=>n.id.replace('settings-tab-',''))")
    for key in keys:
     choose(key);bounds=dialog.bounding_box();assert bounds['x']>=-1 and bounds['x']+bounds['width']<=width+1,bounds
    choose('appearance');assert page.locator('.theme-tile').count()==32
    assert page.locator('#dialog-title').inner_text()=='Configurações' and dialog.is_visible()
    selector=page.locator('.settings-compact' if compact else '.settings-topics');before=selector.bounding_box();page.locator('.settings-content').evaluate('(n)=>n.scrollTop=n.scrollHeight');after=selector.bounding_box();assert selector.is_visible() and abs(before['y']-after['y'])<=1,(before,after)
    assert page.locator('.settings-content').evaluate('(n)=>n.scrollTop>0');print('PASS appearance gallery remains within settings, topic navigation remains fixed',width,height,flush=True)
    page.locator('.theme-tile').filter(has_text='Preto puro / Ciano').click();assert page.locator('html').get_attribute('data-theme')=='black' and page.get_by_label('Cor de destaque',exact=True).input_value()=='cyan';assert page.locator('.theme-tile[aria-pressed=true]').count()==1
    assert page.locator('#dialog-submit').is_hidden();page.locator('#dialog-close').click();assert page.locator('html').get_attribute('data-theme')=='black'
    saved=page.evaluate("JSON.parse(localStorage.getItem('orbis_appearance_v1'))");assert saved['theme']=='black' and saved['accent']=='cyan';page.locator('#settings').click()
    choose('browser')
    if width<1000 or role=='read':
     page.get_by_text('Abrir navegador rápido',exact=True).click();page.locator('#dialog-body input').fill('javascript:alert(1)');page.locator('#dialog-submit').click();assert page.locator('#dialog-status').inner_text() and not page.evaluate('window.__quickURL')
     page.locator('#dialog-body input').fill('example.test/path');page.locator('#dialog-submit').click();assert page.evaluate('window.__quickURL')=='https://example.test/path'
     page.locator('#settings').click()
    else:assert page.get_by_text('Abrir navegador externo',exact=True).is_visible()
    choose('about');assert page.get_by_text('Criado por Erike Miranda',exact=True).is_visible()
    if role=='read':
     assert 'access' not in keys and 'workspace' not in keys
     assert not page.get_by_text('Gerenciar acessos',exact=True).count()
    else:
     assert 'access' in keys and 'workspace' in keys and 'updates' in keys
     choose('access');assert page.get_by_text('Gerenciar acessos',exact=True).is_visible();page.get_by_text('Gerenciar acessos',exact=True).click();page.get_by_role('heading',name='Códigos de acesso').wait_for()
     assert not page.locator('#dialog.settings-dialog').count();page.locator('#dialog-close').click()
     page.locator('#settings').click();choose('updates');check='Checar atualização' if app=='mirandesk' else 'Verificar atualizações';assert page.get_by_text(check,exact=True).is_visible()
     if width<1000:page.get_by_text(check,exact=True).click();assert page.evaluate('window.__check')==True
    page.locator('#dialog-close').click()
    if page.locator('#menu').is_visible() and not page.locator('#sidebar').evaluate('(e)=>e.classList.contains("open")'):page.locator('#menu').click()
    page.locator('#nav [data-view=boards]').click();canvas=page.locator('.canvas-viewport');canvas.wait_for()
    panel=page.locator('.dock-panel[data-view=boards]');toolbar=panel.locator('.toolbar');geo=canvas.bounding_box();t=toolbar.bounding_box();p=panel.bounding_box()
    assert geo['height']>=119 and geo['y']>=t['y']+t['height']-2,(geo,t,p)
    if height>=540:assert -3<=p['y']+p['height']-geo['y']-geo['height']<=42,(width,height,geo,t,p)
    assert panel.locator('.dock-body').evaluate('(e)=>e.scrollWidth<=e.clientWidth+2')
    print('PASS references canvas available remaining height',width,height,role,round(geo['height']),flush=True)
    for view,selector in [('notes','.note-body'),('graph','.graph')]:
     if page.locator('#menu').is_visible() and not page.locator('#sidebar').evaluate('(e)=>e.classList.contains("open")'):page.locator('#menu').click()
     page.locator('#nav [data-view='+view+']').click();focus=page.locator(selector);focus.wait_for()
     panel=page.locator('.dock-panel[data-view='+view+']');g=focus.bounding_box();p=panel.bounding_box()
     assert g['height']>=109,(width,height,view,g,p)
     assert panel.locator('.dock-body').evaluate('(e)=>e.scrollWidth<=e.clientWidth+2')
     if height>=540 and view=='graph':assert -3<=p['y']+p['height']-g['y']-g['height']<=42,(width,height,view,g,p)
     if height>=540 and view=='notes':
      editor=panel.locator('.editor').bounding_box();assert editor['y']+editor['height']-g['y']-g['height']<170,(width,height,view,editor,g,p)
      assert panel.locator('.note-save-status').is_visible()
     print('PASS '+view+' pane fills remaining height',width,height,role,round(g['height']),flush=True)
    page.close();print('PASS settings',width,height,role,keys,'About/credit, responsive menu, topic actions, role filtering',flush=True)
   assert not errors,errors
   browser.close()
 finally:server.terminate();server.wait()
