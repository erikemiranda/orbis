import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket
from pathlib import Path
from playwright.sync_api import sync_playwright
cwd=Path.cwd();root=Path(__file__).resolve().parents[2];php=cwd/'mandelbind-player/web/testing/php-local/local/usr/bin/php8.4';lib=cwd/'mandelbind-player/web/testing/php-local/local/usr/lib/x86_64-linux-gnu';chrome=cwd/'mandelbind-player/web/testing/chromium-local/local/usr/lib/chromium/chromium-headless-shell'
evidence=Path(os.environ.get('ORBIS_MOTION_EVIDENCE','/tmp/orbis-dock-motion-evidence'));evidence.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
 d=Path(tmp);public=d/'public';shutil.copytree(root/'web/public',public);shutil.copy(root/'server/public/api.php',public);(d/'data').mkdir();token=secrets.token_urlsafe(32)
 cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,data=None,space=''):
   req=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=None if data is None else json.dumps(data).encode())
   return json.load(urllib.request.urlopen(req))
  for _ in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Synthetic designer','avatar':'initials'})
  sp=api('space_create',{'name':'Dock fixture','kind':'personal'})['space']['id']
  note=api('mutate',{'entity':'note','op':'upsert','item':{'title':'Preserved note','body':'Original content','links':[]}},sp)['item']
  with sync_playwright() as pw:
   b=pw.chromium.launch(executable_path=str(chrome),headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
   p=b.new_page(viewport={'width':1440,'height':900},locale='en-US');p.set_default_timeout(7000);errors=[];p.on('pageerror',lambda e:errors.append(str(e)))
   p.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');sessionStorage.setItem('orbis_session',"+json.dumps(token)+");")
   p.route('**/orbis/local',lambda r:r.fulfill(json={'token':token,'fingerprint':'a'*64,'pairingCodes':[]}));p.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'2.0.1','currentVersionCode':20013}))
   p.goto(url);p.locator('#app').wait_for(state='visible');p.locator('#spaces').select_option(sp)
   p.locator('#nav [data-view=notes]').click();p.locator('[data-note-id="'+note['id']+'"]').click();p.locator('.note-title').fill('Edited without losing draft');p.wait_for_timeout(200)
   def nav_start(view):
    p.evaluate("""v=>{const dt=new DataTransfer(),src=document.querySelector('#nav [data-view="'+v+'"]');src.dispatchEvent(new DragEvent('dragstart',{dataTransfer:dt,bubbles:true}));window.__dockDT=dt}""",view)
   def pos(loc,x,y):
    r=loc.bounding_box();return [r['x']+x*r['width'],r['y']+y*r['height']]
   def evt(kind,xy):
    p.evaluate("""a=>document.querySelector('#page').dispatchEvent(new DragEvent(a[0],{dataTransfer:window.__dockDT,clientX:a[1][0],clientY:a[1][1],bubbles:true,cancelable:true}))""",[kind,xy])
   # Inner split and external-root edge have distinct target geometry and can retarget seamlessly.
   nav_start('calendar');evt('dragover',pos(p.locator('.dock-panel[data-view=notes]'),.83,.5));h=p.locator('.dock-motion-overlay');h.wait_for();assert h.get_attribute('data-scope')=='panel'
   evt('dragover',pos(p.locator('#page'),.5,.995));assert h.get_attribute('data-scope')=='workspace';assert h.get_attribute('data-side')=='bottom'
   p.wait_for_timeout(140);p.screenshot(path=str(evidence/'connected-root-target.png'))
   evt('drop',pos(p.locator('#page'),.5,.995));assert p.locator('.dock-panel').count()==2
   assert p.locator('.note-title').input_value()=='Edited without losing draft'
   # Four panels are allowed but a fifth edge split is refused; center replacement remains legal.
   nav_start('tasks');evt('dragover',pos(p.locator('.dock-panel[data-view=notes]'),.83,.5));evt('drop',pos(p.locator('.dock-panel[data-view=notes]'),.83,.5));assert p.locator('.dock-panel').count()==3
   nav_start('timeline');evt('dragover',pos(p.locator('.dock-panel[data-view=calendar]'),.83,.5));evt('drop',pos(p.locator('.dock-panel[data-view=calendar]'),.83,.5));assert p.locator('.dock-panel').count()==4
   nav_start('files');evt('dragover',pos(p.locator('#page'),.995,.5));p.wait_for_timeout(140);assert not p.locator('.dock-motion-overlay').count();evt('drop',pos(p.locator('#page'),.995,.5));assert p.locator('.dock-panel').count()==4
   nav_start('files');center=pos(p.locator('.dock-panel[data-view=timeline]'),.5,.5);evt('dragover',center);assert h.get_attribute('data-side')=='center';evt('drop',center);assert p.locator('.dock-panel[data-view=files]').count()==1 and p.locator('.dock-panel').count()==4
   p.wait_for_timeout(230);assert p.locator('.note-title').input_value()=='Edited without losing draft';assert not errors,errors
   print('PASS connected real PHP: internal/root retarget, immediate commit, preserved draft, 4 panels and fifth edge refusal, legal center replacement')
   b.close()
 finally:server.terminate();server.wait()
