import os, tempfile, subprocess, hashlib, secrets, shutil, time, json, urllib.request, socket
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2]
php=os.environ.get('ORBIS_PHP') or shutil.which('php') or 'php'
lib=os.environ.get('ORBIS_PHP_LIB',os.environ.get('LD_LIBRARY_PATH',''))
chromium=os.environ.get('ORBIS_CHROMIUM') or shutil.which('chromium') or shutil.which('google-chrome')
out=root/'web/testing'
out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as tmp:
 d=Path(tmp); public=d/'public'; shutil.copytree(root/'web/public',public); shutil.copy(root/'server/public/api.php',public)
 data=d/'data'; data.mkdir(); token=secrets.token_urlsafe(32); cfg=d/'config.php'; cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0)); port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=open(out/'browser-php.log','wb'),stderr=subprocess.STDOUT)
 try:
  def api(action,data=None,space='',code=token):
   rq=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=None if data is None else json.dumps(data).encode())
   return json.load(urllib.request.urlopen(rq))
  for i in range(50):
   try:r=api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'initials'})
  print('session',r,flush=True);space=api('space_create',{'name':'Ateliê','kind':'work'})['space']['id']
  def add(entity,item):return api('mutate',{'entity':entity,'op':'upsert','item':item},space)['item']
  n=add('note',{'title':'Direção de arte','body':'# Estudos visuais\nReferências de atmosfera para o projeto.','links':[]})
  n2=add('note',{'title':'Pesquisa de mapas','body':'[[Direção de arte]]\nExplorar composição e linguagem.','links':[n['id']]})
  t=add('task',{'title':'Revisar estudo visual','description':'Reunir referências','status':'doing','priority':'high','startDate':'2026-12-21','dueDate':'2026-12-28','noteId':n['id'],'project':'Estúdio','recurrence':'none','parentId':'','order':1})
  add('task',{'title':'Organizar materiais','status':'todo','priority':'normal','startDate':'2026-12-22','dueDate':'2026-12-24','project':'Estúdio'})
  add('event',{'title':'Revisão semanal','start':'2026-12-22T15:00:00Z','end':'2026-12-22T16:00:00Z','notes':'Revisar referências','taskId':t['id'],'noteId':n['id']})
  add('message',{'text':'Referência para o próximo estudo.','fileIds':[]})
  board=add('board',{'title':'Conceito — projeto'});add('boardItem',{'boardId':board['id'],'fileId':'','kind':'text','text':'Luz e sombra.\nNotas de atmosfera.','x':70,'y':70,'w':240,'h':180,'z':0})
  with sync_playwright() as pw:
   b=pw.chromium.launch(headless=True,executable_path=chromium,args=['--no-sandbox','--disable-dev-shm-usage','--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream'])
   page=b.new_page(viewport={'width':420,'height':800},permissions=['microphone']);errors=[];page.on('pageerror',lambda e:errors.append(str(e)));page.on('console',lambda msg:errors.append(msg.text) if msg.type=='error' else None)
   page.route('**/orbis/local',lambda route:route.fulfill(json={'token':token,'pairingCodes':[],'fingerprint':'a'*64}));page.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");page.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));page.goto(url);page.locator('#app').wait_for(state='visible');page.get_by_text('Seu espaço de trabalho.',exact=True).wait_for()
   page.locator('#menu').click()
   page.locator('#nav button').filter(has_text='Chat').click()
   from PIL import Image
   photo=d/'foto.jpg';Image.new('RGB',(1200,800),(150,60,40)).save(photo)
   with page.expect_file_chooser() as fc:page.get_by_text('＋ Arquivo',exact=True).click()
   fc.value.set_files(str(photo));page.get_by_text('foto.jpg',exact=False).first.wait_for(timeout=20000)
   page.locator('#chat-compose').fill('Referência visual')
   page.get_by_text('Enviar ↗',exact=True).click()
   page.locator('.chat-thumb').wait_for(timeout=20000)
   page.wait_for_function("() => document.querySelector('.chat-thumb').naturalWidth === 320")
   assert api('state',space=space)['files'][0]['sha256']==hashlib.sha256(photo.read_bytes()).hexdigest()
   page.locator('.chat-photo').click();page.locator('.chat-full').wait_for();page.get_by_text('Fechar',exact=True).last.click()
   btn=page.locator('.record-hold');btn.scroll_into_view_if_needed();r=btn.bounding_box();page.mouse.move(r['x']+r['width']/2,r['y']+r['height']/2);page.mouse.down()
   page.wait_for_function("() => document.querySelector('.record-hold').textContent.includes('solte para enviar')",timeout=10000)
   page.wait_for_timeout(900);page.mouse.up()
   page.wait_for_timeout(2500); print('TOAST',page.locator('#toast').inner_text(),'STATE',[(f['filename'],f['mime']) for f in api('state',space=space)['files']], 'ERR',errors,flush=True); page.get_by_text('▶ Ouvir áudio',exact=True).wait_for(timeout=10000)
   state=api('state',space=space);aud=[f for f in state['files'] if f['mime'].startswith('audio/')];assert len(aud)==1 and aud[0]['bytes']>0
   assert any(aud[0]['id'] in m['fileIds'] for m in state['messages'])
   print('PASS thumbnail 320px, exact original SHA, hold/release automatic audio message',flush=True)
   page.screenshot(path=str(out/'chat-mobile.png'))
   btn=page.locator('.record-hold');btn.scroll_into_view_if_needed();r=btn.bounding_box();page.mouse.move(r['x']+r['width']/2,r['y']+r['height']/2);page.mouse.down();page.wait_for_function("() => document.querySelector('.record-hold').textContent.includes('solte para enviar')");page.mouse.move(r['x']-120,r['y']+r['height']/2);page.mouse.up();page.wait_for_timeout(600)
   assert len([f for f in api('state',space=space)['files'] if f['mime'].startswith('audio/')])==1
   print('PASS gesture cancellation; browser errors:',errors,flush=True)
   assert not errors,errors
   b.close()
 finally:
  server.terminate();server.wait()
