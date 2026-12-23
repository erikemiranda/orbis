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


   editor=api('space_token',{'spaceId':team,'role':'write','label':'Designer'})
   api('profile_update',{'name':'Designer','avatar':'cat','position':'Artista','company':'Estúdio'},token=editor['token'])
   task=api('mutate',{'entity':'task','op':'upsert','item':{'title':'Tarefa inicial','status':'doing','assigneeId':editor['id']}},team)['item']
   api('task_complete',{'id':task['id']},team,editor['token'])
   def page(token,host=False):
    p=b.new_page(viewport={'width':1280,'height':900});p.on('pageerror',lambda e:errors.append(str(e)))
    p.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done')")
    if host:
     p.route('**/orbis/local',lambda r:r.fulfill(json={'token':token,'fingerprint':'a'*64,'pairingCodes':[]}))
     p.route('**/orbis/storage',lambda r:r.fulfill(json={'path':'C:/OrbisData','external':True}))
     p.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}))
    else:p.add_init_script('window.MirandeskAndroid={restoreSession:()=>'+json.dumps(token)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{}}')
    p.goto(url);p.locator('#app').wait_for(state='visible');p.locator('#spaces').select_option(team);return p
   p=page(owner,True);p.locator('#nav button[data-view=manager]').click();p.get_by_text('Resultados por pessoa',exact=True).wait_for();p.locator('.manager-member').get_by_text('Designer',exact=True).wait_for();assert p.locator('.manager-member').filter(has_text='Designer').get_by_text('1 atribuídas concluídas no período',exact=False).count()==1
   p.get_by_label('Período do relatório').select_option('7');p.get_by_text('Resultados por pessoa',exact=True).wait_for()
   p.screenshot(path=str(out/'orbis-manager.png'))
   p.locator('#nav button[data-view=team]').click();p.get_by_role('button',name='Identidade da empresa',exact=True).click()
   p.get_by_label('Nome da empresa no espaço').fill('Estúdio Orbis')
   from PIL import Image
   image=d/'logo.png';Image.new('RGBA',(640,160),(80,190,160,255)).save(image)
   p.get_by_label('Selecionar logo da empresa').set_input_files(str(image));p.get_by_text('Salvar identidade',exact=True).click();p.locator('#dialog').wait_for(state='hidden')
   p.locator('#workspace-brand-sidebar').get_by_text('Estúdio Orbis',exact=True).wait_for();p.locator('#workspace-brand-logo[src^=\"blob:\"]').wait_for(state='visible');assert p.locator('#workspace-brand-sidebar img').count()==1 and not p.locator('#workspace-brand-header').count();logo=team_state()['branding']['logoFileId'];assert logo
   m=page(editor['token']);m.locator('#workspace-brand-sidebar').get_by_text('Estúdio Orbis',exact=True).wait_for();m.locator('#workspace-brand-logo[src^=\"blob:\"]').wait_for(state='visible');assert not m.locator('#nav button[data-view=manager]').count()
   m.locator('#nav button[data-view=team]').click();assert not m.get_by_text('Identidade da empresa',exact=True).count()
   p.locator('#spaces').select_option(personal);p.locator('#workspace-brand-sidebar').get_by_text('Orbis',exact=True).wait_for();p.locator('#workspace-brand-logo[src=\"monogram.svg\"]').wait_for()
   p.locator('#spaces').select_option(team);p.locator('#nav button[data-view=team]').click();p.get_by_role('button',name='Identidade da empresa',exact=True).click();p.get_by_label('Logo existente').select_option('');p.get_by_text('Salvar identidade',exact=True).click();p.locator('#dialog').wait_for(state='hidden');p.locator('#workspace-brand-logo[src=\"monogram.svg\"]').wait_for();assert team_state()['branding']['logoFileId']=='' and any(f['id']==logo for f in team_state()['files'])
   print('PASS scoped manager report, period selection, member hidden, shared branding image/name and safe removal, different space isolation')
   assert not errors,errors
   b.close()
 finally:
  server.terminate();server.wait()
