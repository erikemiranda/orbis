import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket,math,random
from pathlib import Path
from playwright.sync_api import sync_playwright
from PIL import Image,ImageDraw
root=Path(__file__).resolve().parents[2]
php=os.environ.get('ORBIS_PHP') or shutil.which('php') or 'php'
lib=os.environ.get('ORBIS_PHP_LIB',os.environ.get('LD_LIBRARY_PATH',''))
chromium=os.environ.get('ORBIS_CHROMIUM') or shutil.which('chromium') or shutil.which('google-chrome')
out=root/'web/testing/demo';out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as tmp:
 d=Path(tmp);pub=d/'public';shutil.copytree(root/'web/public',pub);shutil.copy(root/'server/public/api.php',pub)
 data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(pub)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,body=None,space='',query='',raw=None):
   h={'Authorization':'Bearer '+token,'Content-Type':'application/json'};b=None if body is None else json.dumps(body).encode()
   if raw is not None:b=raw;h.update({'Content-Type':'application/octet-stream','X-Content-SHA256':hashlib.sha256(raw).hexdigest()})
   req=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else '')+query,headers=h,data=b)
   return json.load(urllib.request.urlopen(req))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'initials'})
  space=api('space_create',{'name':'Estúdio / Projeto Atlas','kind':'project'})['space']['id']
  other=api('space_create',{'name':'Pessoal','kind':'personal'})['space']['id']
  def add(e,i):return api('mutate',{'entity':e,'op':'upsert','item':i},space)['item']
  notes=[]
  for title,body in [('Direção de arte','# Projeto Atlas\n\nUma cidade construída sobre ruínas.\n\n**Atmosfera:** industrial, monumental, misteriosa.\n\n[[Paleta & materiais]]\n[[Mapa da cidade]]'),('Paleta & materiais','# Paleta & materiais\n\n- Pedra vulcânica\n- Vermelho profundo\n- Metal envelhecido\n- Névoa azulada'),('Mapa da cidade','# Cidade antiga\n\nA praça central leva aos arquivos.\n\n[[Direção de arte]]'),('Narrativa','# Narrativa\n\nUma viagem pela memória.\n\n[[Mapa da cidade]]'),('Trilha sonora','# Trilha sonora\n\nTexturas, cordas e ruído analógico.\n\n[[Direção de arte]]')]:
   notes.append(add('note',{'title':title,'body':body,'links':[]}))
  for i,n in enumerate(notes):add('note',{**n,'links':[notes[(i+1)%len(notes)]['id'],notes[(i+2)%len(notes)]['id']]})
  for i,(title,status,day,end) in enumerate([('Estudar arquitetura','done',20,22),('Concept da praça','doing',22,26),('Revisar interface','todo',22,23),('Modelar portão','todo',23,27),('Paleta de iluminação','doing',22,24),('Montar apresentação','todo',27,29),('Revisão de áudio','todo',24,28),('Publicar protótipo','todo',29,30)]):
   add('task',{'title':title,'status':status,'startDate':f'2026-12-{day}','dueDate':f'2026-12-{end}','startTime':'09:00','dueTime':'16:00','project':'Atlas','priority':'high' if i in [1,2] else 'normal','noteId':notes[i%5]['id'],'order':i+1})
  for day,title in [(22,'Reunião de arte'),(23,'Revisão de layout'),(27,'Entrega de concepts'),(29,'Teste e apresentação')]:
   add('event',{'title':title,'start':f'2026-12-{day}T14:00:00Z','end':f'2026-12-{day}T15:00:00Z'})
  folder=add('folder',{'name':'Concept art','parentId':''})
  def upload(p,mime,folderid=''):
   b=p.read_bytes();h=hashlib.sha256(b).hexdigest();s=api('upload_start',{'filename':p.name,'mime':mime,'bytes':len(b),'chunkSize':4194304,'totalChunks':1,'sha256':h,'folderId':folderid},space);uid=s['uploadId'];api('upload_chunk',space=space,query='&uploadId='+uid+'&index=0',raw=b);return api('upload_finish',{'uploadId':uid},space)['file']
  files=[]
  # Original fictional graphic study assets: color, geometry, texture.
  for k,(name,col,accent) in enumerate([('01 - Praça antiga.jpg',(21,29,30),(181,91,59)),('02 - Arquitetura.jpg',(31,18,28),(159,127,83)),('03 - Paleta.jpg',(27,25,25),(106,137,138))]):
   im=Image.new('RGB',(900,620),col);draw=ImageDraw.Draw(im);rng=random.Random(k+15)
   for i in range(14):
    x=rng.randrange(-50,870);w=rng.randrange(20,110);h=rng.randrange(90,440);shade=tuple(max(0,v+rng.randrange(-12,26)) for v in col);draw.rectangle((x,580-h,x+w,580),fill=shade);draw.line((x,580-h,x+w,580-h),fill=accent,width=2)
   if k<2:
    for j in range(7):draw.arc((150+j*25,80+j*25,750-j*25,700-j*18),180,360,fill=accent,width=2)
    draw.ellipse((417,145,483,211),fill=accent);draw.line((450,210,450,580),fill=accent,width=2)
   else:
    for j,co in enumerate([(16,17,19),(85,30,35),(132,102,79),(43,78,81),(190,186,176)]):draw.rectangle((60+j*160,160,190+j*160,435),fill=co)
   draw.rectangle((28,20,870,600),outline=(125,119,108),width=2);draw.text((42,36),'ATLAS / ESTUDO '+str(k+1),fill=(210,204,191))
   p=d/name;im.save(p,quality=95);files.append(upload(p,'image/jpeg',folder['id']))
  add('message',{'text':'Referências para a direção visual.','fileIds':[f['id'] for f in files[:2]]})
  board=add('board',{'title':'Atlas / Direção visual'})
  for i,f in enumerate(files):add('boardItem',{'boardId':board['id'],'fileId':f['id'],'kind':'image','text':'','x':15+(i%2)*180,'y':15+(i//2)*145,'w':165,'h':115,'z':i+1})
  add('boardItem',{'boardId':board['id'],'kind':'text','text':'Pedra, metal e contraste.','x':195,'y':160,'w':160,'h':100,'z':4})
  with sync_playwright() as pw:
   browser=pw.chromium.launch(headless=True,executable_path=chromium,args=['--no-sandbox','--disable-dev-shm-usage','--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream'])
   ctx=browser.new_context(viewport={'width':450,'height':800},device_scale_factor=2,has_touch=True,permissions=['microphone'],record_video_dir=str(out),record_video_size={'width':720,'height':1280})
   ctx.add_init_script("sessionStorage.setItem('orbis_session',"+json.dumps(token)+");")
   page=ctx.new_page();epoch=time.monotonic();page.goto(url);page.locator('#app').wait_for(state='visible');page.get_by_text('Seu espaço de trabalho.',exact=True).wait_for();print('START',time.monotonic()-epoch,flush=True)
   def wait(ms):page.wait_for_timeout(ms)
   def nav(name):
    page.locator('#menu').click();wait(250);page.locator('#nav button').filter(has_text=name).first.click();wait(250)
   def scroll(sel,x=0,y=0):page.locator(sel).first.evaluate("(e,p)=>e.scrollTo({left:p[0],top:p[1],behavior:'smooth'})",[x,y])
   wait(1800)
   nav('Tarefas');wait(1800);page.get_by_role('button',name='＋ Nova tarefa').click();wait(400)
   page.locator('#dialog-body input').first.press_sequentially('Revisar o protótipo',delay=43)
   page.locator('#dialog-body textarea').fill('Preparar os próximos ajustes.')
   page.locator('#dialog-body input[type=date]').first.fill('2026-12-22');page.locator('#dialog-body input[type=time]').first.fill('10:30')
   page.locator('#dialog-body input[type=date]').last.fill('2026-12-23');page.locator('#dialog-body input[type=time]').last.fill('16:00');wait(1300);page.locator('#dialog-submit').click();wait(1300)
   page.get_by_role('checkbox',name='Concluir Revisar interface').check();wait(1100)
   nav('Kanban');wait(1400);page.get_by_text('Mover →',exact=True).first.click();wait(1200);scroll('.kanban',500);wait(1000)
   nav('Calendário');wait(1500);page.get_by_text('Semana',exact=True).click();wait(1200);page.get_by_text('Dia',exact=True).click();wait(1000)
   nav('Cronograma');wait(1700);scroll('.timeline-scroll',330);wait(1500)
   nav('Notas');wait(900);page.get_by_text('Direção de arte',exact=True).first.click();wait(700);page.get_by_text('Visualizar',exact=True).first.click();wait(1500)
   nav('Rede de notas');wait(1700);page.locator('.graph').first.scroll_into_view_if_needed();wait(800)
   nav('Referências');wait(1700);page.locator('.canvas-item').first.drag_to(page.locator('.canvas-item').last,target_position={'x':30,'y':30});wait(1400)
   nav('Chat');wait(2000);page.locator('#chat-compose').fill('Vamos trabalhar essa direção!');page.get_by_text('Enviar ↗',exact=True).click();wait(1000)
   b=page.locator('.record-hold');b.scroll_into_view_if_needed();r=b.bounding_box();page.mouse.move(r['x']+r['width']/2,r['y']+r['height']/2);page.mouse.down();wait(1300);page.mouse.up();wait(1400)
   nav('Arquivos');wait(1500);page.get_by_text('▱ Concept art',exact=True).click();wait(1400)
   nav('IA opcional');wait(1500);page.locator('.ai-config select').select_option('local');wait(1900)
   nav('Visão geral');wait(1800)
   print('END',time.monotonic()-epoch,flush=True)
   page.screenshot(path=str(out/'final.png')); video=page.video
   ctx.close();video.save_as(str(out/'source.webm'));browser.close()
 finally:server.terminate();server.wait()
