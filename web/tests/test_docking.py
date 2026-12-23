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
out=root/'web/testing'
out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as tmp:
 d=Path(tmp); public=d/'public'; shutil.copytree(root/'web/public',public); shutil.copy(root/'server/public/api.php',public)
 data=d/'data'; data.mkdir(); fixture_exe=b'MZ'+b'fixture'*100; (data/'desktop.exe').write_bytes(fixture_exe); (data/'desktop-update.json').write_text(json.dumps({'versionName':'1.1.0','versionCode':10100,'bytes':len(fixture_exe),'sha256':hashlib.sha256(fixture_exe).hexdigest()})); token=secrets.token_urlsafe(32); cfg=d/'config.php'; cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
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
   def local_boot(route):
    assert route.request.headers.get('x-orbis-local')=='1'
    route.fulfill(json={'token':token,'fingerprint':'a'*64,'pairingCodes':[{'address':'192.168.1.44','code':'orbis1|https://192.168.1.44:8765|'+'a'*64+'|'+token}]})
   page.route('**/orbis/local',local_boot)
   page.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");page.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));page.goto(url);page.locator('#app').wait_for(state='visible');page.get_by_text('Seu espaço de trabalho.',exact=True).wait_for()
   page.get_by_text('Atualizado',exact=True).wait_for(timeout=10000)
   page.locator('#settings').click()
   settings_topic(page,'sync')
   page.get_by_text('Gerar código de pareamento',exact=True).click()
   page.get_by_role('heading',name='Parear com o celular').wait_for(timeout=5000)
   assert page.locator('.pairing-code').input_value()=='orbis1|https://192.168.1.44:8765|'+'a'*64+'|'+token
   assert 'token=' not in page.url and page.locator('.pairing-code').get_attribute('readonly') is not None
   assert page.locator('.pairing-qr').count()==1
   assert page.locator('.pairing-qr').evaluate("(c)=>c.width>100&&c.getContext('2d').getImageData(0,0,c.width,c.height).data.some((v,i)=>i%4===0&&v<35)")
   page.screenshot(path=str(out/'orbis-pairing.png'))
   page.get_by_role('button',name='Fechar',exact=True).first.click()
   print('PASS automatic loopback login + settings pairing code',flush=True)
   # Dock the user's calendar, timeline and tasks example, then an editor.
   def dock(name,target,edge):
    loc=page.locator('#nav button').filter(has_text=name).first
    dest=page.locator('.dock-panel[data-view="'+target+'"]')
    r=dest.bounding_box()
    x,y=(r['width']*.93,r['height']*.5) if edge=='right' else (r['width']*.5,r['height']*.93) if edge=='bottom' else (r['width']*.08,r['height']*.5)
    loc.drag_to(dest,target_position={'x':x,'y':y})
    page.wait_for_timeout(100)
   page.locator('#nav button').filter(has_text='Calendário').click()
   dock('Cronograma','calendar','right')
   assert page.locator('.dock-panel').count()==2
   dock('Tarefas','timeline','bottom')
   assert page.locator('.dock-panel').count()==3
   dock('Notas','calendar','bottom')
   assert page.locator('.dock-panel').count()==4
   for v in ['calendar','timeline','tasks','notes']: assert page.locator('.dock-panel[data-view="'+v+'"]').is_visible()
   page.screenshot(path=str(out/'modular-4.png'))
   r=page.locator('.dock-root > .dock-x > .dock-divider').bounding_box()
   old=page.locator('.dock-panel[data-view=calendar]').bounding_box()['width']
   page.mouse.move(r['x']+r['width']/2,r['y']+r['height']/2)
   page.mouse.down();page.mouse.move(r['x']+155,r['y']+r['height']/2,steps=12);page.mouse.up()
   new=page.locator('.dock-panel[data-view=calendar]').bounding_box()['width']
   assert new>old+80,(old,new)
   # Resize nested horizontal separator, not the root.
   sep=page.locator('.dock-y > .dock-divider').first
   r=sep.bounding_box();old=page.locator('.dock-panel[data-view=calendar]').bounding_box()['height']
   page.mouse.move(r['x']+r['width']/2,r['y']+r['height']/2);page.mouse.down();page.mouse.move(r['x']+r['width']/2,r['y']+86,steps=8);page.mouse.up()
   assert page.locator('.dock-panel[data-view=calendar]').bounding_box()['height']>old+40
   page.reload();page.locator('.dock-panel[data-view=notes]').wait_for()
   assert page.locator('.dock-panel').count()==4
   assert abs(page.locator('.dock-panel[data-view=calendar]').bounding_box()['width']-new)<5
   # Dirty editor remains intact when using calendar and task controls.
   page.locator('.note-title').fill('Rascunho preservado')
   page.locator('.dock-panel[data-view=calendar]').get_by_role('button',name='Próximo período').click()
   assert page.locator('.note-title').input_value()=='Rascunho preservado'
   dock('Chat','calendar','right');assert page.locator('.dock-panel').count()==4
   page.locator('.dock-panel[data-view=notes] .note-title').fill('Rascunho salvo')
   page.locator('.dock-panel[data-view=notes]').get_by_role('button',name='Salvar',exact=True).click()
   page.wait_for_timeout(500)
   assert any(n['title']=='Rascunho salvo' for n in api('state',space=space)['notes'])
   page.locator('.dock-panel[data-view=notes] .dock-control').last.click()
   assert page.locator('.dock-panel').count()==3
   # Moving a pre-existing panel leaves count unchanged.
   dock('Tarefas','calendar','left');assert page.locator('.dock-panel').count()==3
   page.screenshot(path=str(out/'modular-3.png'))
   page.locator('#dock-reset').click();assert page.locator('.dock-panel').count()==1
   print('PASS docking 4, two independent resize axes, restoration, dirty note, cap, close, move and reset',flush=True)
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
   page.wait_for_timeout(450)
   print('PASS manual excerpt without file selection: actual bridge queue and mocked reply',flush=True)
   page.get_by_label('Modelo',exact=True).fill('testmodel');page.get_by_label('fixture.pdf').check();page.get_by_placeholder('Pergunte à IA…').fill('Pergunta sobre PDF');page.get_by_text('Enviar para IA ↗',exact=True).click()
   j=claim();assert 'Orbis PDF fixture original selected text' in j['context'],j
   api('ai_result',{'id':j['id'],'answer':'Resposta simulada PDF'},code=bridge)
   page.get_by_text('Resposta simulada PDF',exact=True).wait_for(timeout=12000)
   print('PASS PDF text extraction and selected fileId in actual bridge queue',flush=True)
   # Native widget deep links are scoped to a permitted workspace and processed only after login.
   def widget_page(query,code=token):
    w=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
    w.add_init_script('window.__snapshots=[];window.MirandeskAndroid={restoreSession:()=>'+json.dumps(code)+',rememberSession:()=>{},sessionReady:()=>{},forgetSession:()=>{},refreshTasksWidget:()=>{},cacheOfflineSnapshot:(s)=>window.__snapshots.push(JSON.parse(s))};')
    w.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");w.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));w.goto(url+query)
    w.locator('#app').wait_for(state='visible')
    return w
   w=widget_page('?widget=tasks&space='+space+'&new=1')
   w.get_by_role('heading',name='Nova tarefa',exact=True).wait_for()
   snapshot=w.evaluate('window.__snapshots.at(-1)')
   assert snapshot['space']['id']==space and set(snapshot)=={'space','revision','notes','tasks','events'} and snapshot['notes'] and snapshot['tasks'] and snapshot['events']
   assert token not in json.dumps(snapshot) and 'messages' not in snapshot and 'files' not in snapshot
   print('PASS bounded per-space native offline snapshot with no token/chat/files',flush=True)
   w.locator('#dialog-body input').first.fill('Criado pelo widget');w.get_by_label('Data de início',exact=True).fill('2026-12-22');w.get_by_label('Hora de início (opcional)',exact=True).fill('09:30');w.get_by_label('Data do prazo',exact=True).fill('2026-12-22');w.get_by_label('Hora do prazo (opcional)',exact=True).fill('14:45');w.locator('#dialog-submit').click()
   w.wait_for_timeout(500);assert any(t['title']=='Criado pelo widget' and t['startTime']=='09:30' and t['dueTime']=='14:45' for t in api('state',space=space)['tasks']);w.get_by_text('Prazo',exact=False).first.wait_for();assert '14:45' in w.locator('#page').inner_text()
   w.close()
   w=widget_page('?widget=tasks&space='+space+'&task='+t['id'])
   w.get_by_role('heading',name='Editar tarefa',exact=True).wait_for()
   assert w.locator('#dialog-body input').first.input_value()==t['title']
   w.close()
   readcode=api('space_token',{'spaceId':space,'role':'read','label':'Widget test'})['token']
   api('profile_update',{'name':'Leitor Teste','avatar':'initials'},code=readcode)
   w=widget_page('?widget=tasks&space='+space+'&new=1',readcode)
   w.get_by_text('Este acesso é somente leitura.',exact=True).wait_for()
   assert not w.locator('dialog[open]').count()
   w.close()
   print('PASS widget deep link opens task/create; read-only guard',flush=True)
   for view in ('chat','calendar'):
    w=widget_page('?widget='+view+'&space='+space,readcode)
    w.locator('.dock-panel[data-view='+view+']').wait_for()
    assert w.locator('#spaces').input_value()==space and 'widget=' not in w.url
    w.close()
   w=widget_page('?widget=chat',readcode)
   w.locator('.dock-panel[data-view=chat]').wait_for()
   w.close()
   w=widget_page('?widget=calendar&space='+'a'*32,readcode)
   w.get_by_text('Este espaço não está disponível na sessão atual.',exact=True).wait_for()
   assert not w.locator('.dock-panel[data-view=calendar]').count()
   w.close()
   print('PASS scoped chat and calendar widget links, blank default, unauthorized rejected',flush=True)

   mobile=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);mobile.route('**/orbis/local',local_boot);mobile.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");mobile.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));mobile.goto(url);mobile.locator('#app').wait_for(state='visible');mobile.get_by_text('Seu espaço de trabalho.',exact=True).wait_for();mobile.screenshot(path=str(out/'mobile.png'))
   # Network loss after a sync leaves already loaded state available, disables writes, and recovers.
   offline=b.new_page(viewport={'width':1000,'height':800});offline.route('**/orbis/local',local_boot);offline.add_init_script("localStorage.setItem(\'orbis_intro_tour_v1\',\'done\')");offline.route('**/orbis/update/status**',lambda r:r.fulfill(json={'status':'current','currentVersion':'1.1.1','currentVersionCode':10101}));offline.goto(url)
   offline.locator('#app').wait_for(state='visible');offline.get_by_text('Seu espaço de trabalho.',exact=True).wait_for()
   offline.locator('#nav button').filter(has_text='Tarefas').click()
   offline.get_by_text('Revisar estudo visual',exact=True).wait_for()
   offline.context.set_offline(True)
   offline.get_by_text('PC desconectado',exact=True).wait_for(timeout=8000)
   assert offline.get_by_text('Revisar estudo visual',exact=True).count()>0
   assert not offline.get_by_text('＋ Nova tarefa',exact=True).is_enabled()
   offline.context.set_offline(False)
   offline.get_by_text('Sincronizado',exact=True).wait_for(timeout=8000)
   assert offline.get_by_text('＋ Nova tarefa',exact=True).is_enabled()
   offline.close(); print('PASS cached read-only view, automatic reconnect, and write disable/restore',flush=True)
   print('Browser errors',errors,flush=True);assert not errors
 finally:
  server.terminate();server.wait()
