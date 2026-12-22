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
   b=pw.chromium.launch(headless=True,executable_path=chromium,args=['--no-sandbox','--disable-dev-shm-usage'])
   page=b.new_page(viewport={'width':1440,'height':900});errors=[];page.on('pageerror',lambda e:errors.append(str(e)));page.on('console',lambda msg:errors.append(msg.text) if msg.type=='error' else None)
   page.route('**/orbis/local',lambda route:route.fulfill(json={'token':token,'pairingCodes':[],'fingerprint':'a'*64}));page.goto(url);page.locator('#app').wait_for(state='visible');page.get_by_text('Seu espaço de trabalho.',exact=True).wait_for()
   page.screenshot(path=str(out/'desktop.png'))
   for name in ['Notas','Tarefas','Kanban','Calendário','Cronograma','Chat','Arquivos','Rede de notas','Referências','IA opcional']:
    page.locator('#nav button').filter(has_text=name).first.click();page.wait_for_timeout(120)
    assert not page.get_by_text('Não foi possível exibir esta tela.').count(),(name,page.locator('#page').inner_text())
    print('PASS navigation',name,flush=True)
    if name in ('Kanban','Referências','Notas'):page.screenshot(path=str(out/(name.replace('ê','e')+'.png')))
   page.locator('#nav button').filter(has_text='Notas').first.click();page.get_by_text('＋ Nova nota',exact=True).first.click();page.wait_for_timeout(800);page.locator('.note-title').fill('Teste navegador');page.get_by_role('button',name='Salvar',exact=True).click();page.wait_for_timeout(650);print('note records',api('state',space=space)['notes'], 'toast',page.locator('#toast').inner_text(),flush=True)
   assert any(n['title']=='Teste navegador' for n in api('state',space=space)['notes'])
   print('PASS UI create note',flush=True)
   page.locator('#nav button').filter(has_text='Chat').click();page.locator('#chat-compose').fill('Mensagem de teste');page.locator('button').filter(has_text='Enviar').last.click();page.wait_for_timeout(400)
   assert any(n['text']=='Mensagem de teste' for n in api('state',space=space)['messages'])
   print('PASS UI chat',flush=True)
   page.locator('#nav button').filter(has_text='Tarefas').click();page.get_by_text('＋ Nova tarefa',exact=True).click();page.locator('#dialog-body input').first.fill('Tarefa do navegador');page.locator('#dialog-submit').click();page.wait_for_timeout(500)
   assert any(t['title']=='Tarefa do navegador' for t in api('state',space=space)['tasks'])
   print('PASS UI create task',flush=True)
   fixture=d/'exemplo.txt';fixture.write_bytes(b'original private test bytes'*200000)
   page.locator('#nav button').filter(has_text='Arquivos').click()
   with page.expect_file_chooser() as info:page.get_by_text('↑ Enviar arquivos',exact=True).click()
   info.value.set_files(str(fixture));page.wait_for_timeout(1000)
   page.get_by_text('▤ exemplo.txt',exact=True).wait_for(timeout=20000)
   f=next(f for f in api('state',space=space)['files'] if f['filename']=='exemplo.txt')
   assert f['sha256']==hashlib.sha256(fixture.read_bytes()).hexdigest()
   print('PASS UI upload 5.4 MB original SHA-256',flush=True)
   from reportlab.pdfgen.canvas import Canvas
   pdf=d/'fixture.pdf'; c=Canvas(str(pdf));c.drawString(40,700,'Orbis PDF fixture original selected text');c.save()
   with page.expect_file_chooser() as fchooser:page.get_by_text('↑ Enviar arquivos',exact=True).click()
   fchooser.value.set_files(str(pdf));page.get_by_text('▤ fixture.pdf',exact=True).wait_for(timeout=12000)
   bridge=api('bridge_token',{'label':'Test only'})['token']
   page.locator('#nav button').filter(has_text='IA opcional').click();page.get_by_label('Modo de IA').select_option('local')
   page.get_by_label('Modelo',exact=True).fill('testmodel');page.get_by_label('Trecho adicional autorizado').fill('Excerto manual autorizado');page.get_by_placeholder('Pergunte à IA…').fill('Pergunta manual');page.get_by_text('Enviar para IA ↗',exact=True).click()
   def claim():
    for i in range(30):
     j=api('ai_claim',code=bridge)['job']
     if j:return j
     page.wait_for_timeout(300)
    raise AssertionError('Job not queued: '+page.locator('#toast').inner_text())
   j=claim();assert 'Excerto manual autorizado' in j['prompt'] and not j['context']
   api('ai_result',{'id':j['id'],'answer':'Resposta simulada manual'},code=bridge)
   page.get_by_text('Resposta simulada manual',exact=True).wait_for(timeout=12000)
   print('PASS manual excerpt without file selection: actual bridge queue and mocked reply',flush=True)
   page.get_by_label('fixture.pdf').check();page.get_by_placeholder('Pergunte à IA…').fill('Pergunta sobre PDF');page.get_by_text('Enviar para IA ↗',exact=True).click()
   j=claim();assert 'Orbis PDF fixture original selected text' in j['context'],j
   api('ai_result',{'id':j['id'],'answer':'Resposta simulada PDF'},code=bridge)
   page.get_by_text('Resposta simulada PDF',exact=True).wait_for(timeout=12000)
   print('PASS PDF text extraction and selected fileId in actual bridge queue',flush=True)
   mobile=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);mobile.goto(url);mobile.locator('#code').fill(token);mobile.locator('#login-form button').click();mobile.locator('#app').wait_for(state='visible');mobile.get_by_text('Seu espaço de trabalho.',exact=True).wait_for();mobile.screenshot(path=str(out/'mobile.png'))
   print('Browser errors',errors,flush=True);assert not errors
 finally:
  server.terminate();server.wait()
