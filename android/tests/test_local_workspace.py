from pathlib import Path
from playwright.sync_api import sync_playwright
import json,uuid,base64,hashlib,io,mimetypes,time,os
from PIL import Image
from reportlab.pdfgen import canvas
here=Path(__file__).resolve().parent
scratch=here.parents[1]
assets=Path(os.environ.get('ORBIS_LOCAL_UI_ASSETS',str(here.parent/'assets/local-ui')))
if not assets.is_dir():assets=here.parent/'patched/orbis-public/android/assets/local-ui'
evidence=Path(os.environ.get('ORBIS_LOCAL_UI_EVIDENCE',str(here.parent/'build/local-ui-qa' if (here.parent/'assets').is_dir() else here.parent/'evidence')))
evidence.mkdir(parents=True,exist_ok=True)
chrome=os.environ.get('CHROMIUM',str(scratch/'mandelbind-player/web/testing/chromium-local/local/usr/lib/chromium/chromium-headless-shell'))
if not Path(chrome).is_file():chrome=None # Playwright-installed Chromium fallback

def uid():return str(uuid.uuid4())
sp,note,task,event,newdraft,person=map(lambda _:uid(),range(6))
legacy={'schema':1,'profile':{'id':person,'name':'Pessoa Teste','position':'Designer','company':'Estúdio','avatar':'planet'},'projects':[{'id':sp,'name':'Espaço antigo','kind':'personal','notes':[{'id':note,'title':'Nota migrada','detail':'Texto legado','date':'','status':'todo'}],'tasks':[{'id':task,'title':'Tarefa migrada','detail':'Descrição','date':'2026-12-26','status':'doing'}],'events':[{'id':event,'title':'Evento migrado','detail':'Agenda','date':'2026-12-27','status':'todo'}],'noteAutosave':False,'noteDrafts':{note:{'id':note,'title':'Rascunho antigo','detail':'Texto ainda não salvo','draft':True},newdraft:{'id':newdraft,'title':'Nova nota local','detail':'Rascunho novo','draft':True}}}]}
png=io.BytesIO();Image.new('RGB',(128,80),'#b85168').save(png,'PNG');pdf=io.BytesIO();c=canvas.Canvas(pdf);c.drawString(90,740,'Documento local de teste');c.showPage();c.drawString(90,740,'Segunda página');c.save()
with sync_playwright() as pw:
 browser=pw.chromium.launch(executable_path=chrome,headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
 ctx=browser.new_context(viewport={'width':1280,'height':850},accept_downloads=True);page=ctx.new_page();errors=[];net=[];page.on('pageerror',lambda e:errors.append(str(e)))
 def route(r):
  url=r.request.url
  if not url.startswith('https://orbis-local.invalid/') or not (assets/url.split('/')[-1].split('?')[0]).is_file():net.append(url);r.abort();return
  path=assets/url.split('/')[-1].split('?')[0];mime=mimetypes.guess_type(str(path))[0] or 'application/octet-stream'
  if path.suffix in ['.js','.mjs']:mime='text/javascript'
  r.fulfill(path=path,content_type=mime,headers={'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer','Content-Security-Policy':"default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; media-src blob:; connect-src 'none'; font-src 'self'; object-src 'none'; frame-src 'none'; base-uri 'none'; form-action 'none'; worker-src 'self' blob:"})
 ctx.route('**/*',route)
 page.add_init_script('''window.OrbisLocalNative={
 readLegacy:()=>JSON.stringify('''+json.dumps(legacy)+'''),
 readCatalog:()=>localStorage.getItem('mock-native-catalog')||'',
 commitCatalog:(expect,value)=>{let previous=JSON.parse(localStorage.getItem('mock-native-catalog')||'null');if((previous?.revision??-1)!==expect)return false;localStorage.setItem('mock-native-catalog',value);return true},
 writeChunk:(id,index,base64)=>{localStorage.setItem('mock-part:'+id+':'+index,base64);return true},
 readChunk:(id,index)=>localStorage.getItem('mock-part:'+id+':'+index)??'!',
 deleteChunks:id=>{for(let i=localStorage.length-1;i>=0;i--){let k=localStorage.key(i);if(k.startsWith('mock-part:'+id+':'))localStorage.removeItem(k)}},
 updateLegacyProfile:()=>true,exportFile:()=>true,connectComputer:()=>window.connectRequested=true,checkUpdate:()=>window.updateRequested=true,openBrowser:()=>true,closeLocal:()=>window.closeRequested=true
 };''')
 page.add_init_script("localStorage.setItem('orbis_locale_v1','pt')");page.goto('https://orbis-local.invalid/index.html');page.locator('#app').wait_for(state='visible',timeout=15000);assert page.evaluate('isSecureContext&&!!crypto.subtle')
 def close_dialog():
  if page.locator('#dialog').evaluate('(e)=>e.open'):
   page.locator('#dialog-close').click()
 close_dialog()
 # Preserve explicitly saved appearance from a previous local build.
 old_appearance={'theme':'graphite','accent':'mint','custom':'#83d4c0','font':'jetbrains','size':'normal'}
 assert page.evaluate("a=>window.OrbisLocalAPI.prefSet('ui:orbis_appearance_v1',JSON.stringify(a))",old_appearance)
 page.reload();page.locator('#app').wait_for(state='visible');close_dialog()
 assert page.locator('html').get_attribute('data-theme')=='graphite'
 assert page.locator('html').get_attribute('data-font')=='jetbrains'
 assert page.evaluate("JSON.parse(window.OrbisLocalAPI.prefGet('ui:orbis_appearance_v1'))")==old_appearance
 page.locator('#settings').click();page.locator('#settings-tab-appearance').click()
 page.get_by_text('Restaurar aparência padrão',exact=True).click()
 assert page.locator('html').get_attribute('data-theme')=='light'
 assert page.locator('html').get_attribute('data-font')=='ibmplex'
 assert page.evaluate("JSON.parse(window.OrbisLocalAPI.prefGet('ui:orbis_appearance_v1')).accent")=='amber'
 close_dialog()
 print('PASS local prior appearance intact, new appearance after explicit reset',flush=True)
 def api(action,body=None,space=sp,query=None):
  return page.evaluate('''async a=>await window.OrbisLocalAPI.request(a.action,{method:a.body===null?'GET':'POST',body:a.body??undefined,space:a.space,query:a.query??{}})''',dict(action=action,body=body,space=space,query=query))
 def go(view):
  if page.locator('#menu').get_attribute('aria-expanded')=='false' or not page.locator('#nav [data-view="'+view+'"]').is_visible():page.locator('#menu').click()
  page.locator('#nav [data-view="'+view+'"]').click();page.locator('.dock-panel[data-view="'+view+'"]').wait_for()
 session=api('session',space='');assert session['profile']['id']==person and session['spaces'][0]['id']==sp
 s=api('state');assert s['notes'][0]['body']=='Texto legado' and s['tasks'][0]['dueDate']=='2026-12-26' and s['events'][0]['start'].startswith('2026-12-27')
 assert not any(page.locator(f'#nav [data-view="{view}"]').count() for view in ['team','manager','ai'])
 go('notes');page.locator('[data-note-id="'+note+'"]').click();assert page.locator('.note-title').input_value()=='Rascunho antigo';assert page.locator('[data-note-id="'+newdraft+'"]').count()==1
 assert not page.get_by_role('checkbox',name='Salvar automaticamente').is_checked()
 page.locator('.note-title').fill('Rascunho atualizado');page.locator('.note-body').fill('Conteúdo ainda não salvo')
 page.wait_for_timeout(1000);assert api('state')['notes'][0]['title']=='Nota migrada'
 page.get_by_role('button',name='Salvar agora',exact=True).click();page.get_by_text('Salvo',exact=True).wait_for();assert api('state')['notes'][0]['title']=='Rascunho atualizado'
 page.locator('[data-note-id="'+newdraft+'"]').click();assert page.locator('.note-title').input_value()=='Nova nota local';page.get_by_role('button',name='Salvar agora',exact=True).click();page.get_by_text('Salvo',exact=True).wait_for();assert any(x['id']==newdraft for x in api('state')['notes'])
 print('PASS migration, existing and unsaved legacy drafts, manual save isolated',flush=True)
 page.get_by_role('checkbox',name='Salvar automaticamente').check();page.locator('.note-title').fill('Nota automática');page.wait_for_timeout(1200);assert any(x['title']=='Nota automática' for x in api('state')['notes'])
 # Task UI and kanban recurrence
 go('tasks');page.get_by_role('button',name='＋ Nova tarefa').click();page.locator('#dialog input[placeholder="O que precisa ser feito?"]').fill('Nova tarefa completa');page.locator('#dialog-submit').click();page.locator('#dialog').wait_for(state='hidden')
 assert any(x['title']=='Nova tarefa completa' for x in api('state')['tasks'])
 recurring=uid();api('mutate',{'entity':'task','item':{'id':recurring,'title':'Recorrente','dueDate':'2026-12-31','recurrence':'monthly'}});api('task_complete',{'id':recurring});assert any(t['title']=='Recorrente' and t['dueDate']=='2027-01-31' for t in api('state')['tasks'])
 go('kanban');page.screenshot(path=str(evidence/'kanban-desktop.png'))
 print('PASS UI task, recurrence and Kanban',flush=True)
 # File import through same UI and scoped local download/verified reader
 go('files')
 with page.expect_file_chooser() as fc:page.get_by_role('button',name='＋ Importar arquivos').click()
 fc.value.set_files([{'name':'referencia.png','mimeType':'image/png','buffer':png.getvalue()},{'name':'documento.pdf','mimeType':'application/pdf','buffer':pdf.getvalue()}])
 deadline=time.monotonic()+25
 while time.monotonic()<deadline:
  data=api('state')
  if {f['filename'] for f in data['files']}=={'referencia.png','documento.pdf'}:break
  page.wait_for_timeout(100)
 else:raise AssertionError((data['files'],page.locator('#toast').inner_text(),page.locator('#upload-detail').inner_text()))
 data=api('state');img=next(x for x in data['files'] if x['filename'].endswith('.png'));doc=next(x for x in data['files'] if x['filename'].endswith('.pdf'))
 assert img['sha256']==hashlib.sha256(png.getvalue()).hexdigest() and doc['sha256']==hashlib.sha256(pdf.getvalue()).hexdigest()
 roundtrip=page.evaluate('''async a=>Array.from(new Uint8Array(await (await window.OrbisLocalAPI.request('download',{space:a.space,query:{id:a.id},raw:true})).arrayBuffer()))''',{'space':sp,'id':doc['id']})
 assert bytes(roundtrip)==pdf.getvalue()
 page.get_by_role('button',name='Ler PDF documento.pdf').click();page.locator('.pdf-dialog').wait_for(timeout=12000);page.locator('canvas.pdf-page-ready').first.wait_for(timeout=18000);assert page.locator('canvas.pdf-page-ready').count()>0
 page.screenshot(path=str(evidence/'pdf-reader.png'));page.keyboard.press('Escape')
 print('PASS file import, exact SHA original/read, PDF canvas',flush=True)
 # Board references, graph and chat persist through reopen
 bid=uid();api('mutate',{'entity':'board','item':{'id':bid,'title':'Moodboard local'}});api('mutate',{'entity':'boardItem','item':{'id':uid(),'boardId':bid,'kind':'image','fileId':img['id'],'x':30,'y':40,'w':220,'h':135}})
 go('boards');page.get_by_text('Moodboard local',exact=True).first.wait_for();go('graph')
 go('chat');page.locator('#chat-compose').fill('Lembrete privado');page.get_by_role('button',name='Enviar ↗').click();page.get_by_text('Lembrete privado',exact=True).wait_for()
 go('calendar');go('timeline');go('home')
 page.reload();page.locator('#app').wait_for(state='visible');close_dialog();assert api('state')['messages'][0]['text']=='Lembrete privado' and len(api('state')['boardItems'])==1;assert bytes(page.evaluate('''async a=>Array.from(new Uint8Array(await (await window.OrbisLocalAPI.request('download',{space:a.space,query:{id:a.id},raw:true})).arrayBuffer()))''',{'space':sp,'id':doc['id']}))==pdf.getvalue()
 print('PASS references, graph, self-chat, calendar, timeline and reload',flush=True)
 # Explicit connection, no external HTTP. 
 page.locator('#settings').click();assert page.locator('.settings-topics').is_visible();page.screenshot(path=str(evidence/'settings-desktop.png'));page.get_by_role('tab',name='Conexão opcional').click();page.get_by_role('button',name='Abrir conexão com computador').click();assert page.evaluate('window.connectRequested===true')
 close_dialog()
 # Reject invalid scope and offline remote-only API
 for action,space in [('state',uid()),('ai_submit',sp)]:
  try:api(action,{} if action=='ai_submit' else None,space);raise AssertionError('unexpected')
  except Exception as e:assert 'unexpected' not in str(e)
 # Emulate the usable WebView rectangle after native system-bar insets. The
 # Android Activity itself is cross-compiled, not physically instrumented.
 page.set_viewport_size({'width':390,'height':744});page.wait_for_timeout(500)
 menu=page.locator('#menu');drawer=page.locator('#sidebar')
 assert menu.is_visible() and menu.bounding_box()['width']>=42 and menu.bounding_box()['height']>=42
 if menu.get_attribute('aria-expanded')=='true':menu.click()
 menu.click()
 for _ in range(50):
  if menu.get_attribute("aria-expanded")=="true" and drawer.bounding_box()["x"]>=-1:break
  page.wait_for_timeout(20)
 assert menu.get_attribute("aria-expanded")=="true" and drawer.bounding_box()["x"]>=-1
 close=page.locator('#android-drawer-close');assert close.is_visible() and close.bounding_box()['width']>=42
 close.click();page.wait_for_timeout(300)
 assert menu.get_attribute("aria-expanded")=="false" and drawer.bounding_box()["x"]<0
 menu.click();page.wait_for_timeout(300)
 assert menu.get_attribute("aria-expanded")=="true" and drawer.bounding_box()["x"]>=-1
 go('home');page.wait_for_timeout(300)
 assert page.locator('.overview-card').count()==6
 assert page.locator('.dock-body[data-view=home] .grid').evaluate("(e)=>getComputedStyle(e).gridTemplateColumns.split(' ').length")==2
 assert page.locator('.overview-card').evaluate_all("es=>es.every(e=>e.scrollWidth<=e.clientWidth+2)")
 page.screenshot(path=str(evidence/'home-safe-portrait.png'))
 print('PASS portrait drawer reachable and overview cards readable',flush=True)
 go('notes');page.wait_for_timeout(300);page.screenshot(path=str(evidence/'notes-portrait.png'));assert page.evaluate('document.documentElement.scrollWidth<=innerWidth+2')
 page.locator('.dock-panel[data-view=notes]').get_by_role('button',name='Encaixar outra ferramenta').click()
 # Android custom picker intentionally activated for portrait; choose via native-themed list.
 for label,value in [('Ferramenta','Tarefas'),('Posição','Direita')]:
  source=page.get_by_label(label,exact=True);source.click();picker=page.locator('.android-select-dialog');picker.wait_for();options=picker.get_by_role('option');candidate=options.filter(has_text=value).first;candidate.click()
 page.get_by_role('button',name='Encaixar',exact=True).click()
 page.locator('.dock-panel[data-view=tasks]').wait_for();assert page.locator('.dock-divider').count()==1;assert page.evaluate('document.documentElement.scrollWidth<=innerWidth+2')
 page.screenshot(path=str(evidence/'dock-portrait.png'))
 # Landscape: the close button remains available even when the drawer is
 # in normal grid mode, and the header toggle can reopen it.
 page.set_viewport_size({'width':960,'height':540});page.wait_for_timeout(400)
 if menu.get_attribute('aria-expanded')=='false':menu.click()
 close=page.locator('#android-drawer-close');assert close.is_visible()
 close.click();page.wait_for_timeout(300);assert menu.get_attribute('aria-expanded')=='false'
 menu.click();page.wait_for_timeout(300);assert menu.get_attribute('aria-expanded')=='true' and close.is_visible()
 print('PASS independent drawer close/reopen in portrait and landscape',flush=True)
 assert not net,net;assert not errors,errors
 print('PASS scoped local API, optional connection, no network, mobile viewport',flush=True)
 browser.close()
