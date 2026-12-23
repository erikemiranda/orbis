import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket
from pathlib import Path
from playwright.sync_api import sync_playwright
from reportlab.pdfgen.canvas import Canvas
from PIL import Image
root=Path(__file__).resolve().parents[2];base=root.parent;app=root.name;prev=base/'mandelbind-player/web/testing';php=prev/'php-local/local/usr/bin/php8.4';lib=prev/'php-local/local/usr/lib/x86_64-linux-gnu';chromium=prev/'chromium-local/local/usr/lib/chromium/chromium-headless-shell'
with tempfile.TemporaryDirectory(prefix='file-manager-qa-') as tmp:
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
  sp=api('space_create',{'name':'Synthetic workspace','kind':'project'})['space']['id']
  read=api('space_token',{'spaceId':sp,'role':'read','label':'Synthetic Reader'})['token']
  if app!='mirandesk':api('profile_update',{'name':'Synthetic reader','avatar':'initials'},code=read)
  img=d/'image.png';Image.new('RGB',(420,260),(180,90,20)).save(img)
  pdf=d/'reader.pdf';c=Canvas(str(pdf),pagesize=(500,650))
  for i in range(1,4):c.bookmarkPage('p'+str(i));c.addOutlineEntry('Synthetic section '+str(i),'p'+str(i));c.setFillColorRGB(.8,.2*i,.2);c.rect(70,100,300,350,fill=1,stroke=0);c.setFillColorRGB(0,0,0);c.drawString(70,560,'Synthetic PDF page '+str(i));c.showPage()
  c.save();txt=d/'sample.txt';txt.write_text('Synthetic file')
  with sync_playwright() as pw:
   browser=pw.chromium.launch(executable_path=str(chromium),headless=True,args=['--no-sandbox','--disable-dev-shm-usage']);errors=[];external=[]
   def openpage(code,w,h):
    page=browser.new_page(viewport={'width':w,'height':h},has_touch=w<1000);page.on('pageerror',lambda e:errors.append(str(e)));page.on('request',lambda req:external.append(req.url) if req.url.startswith('http') and not req.url.startswith(url) else None)
    if app!='mirandesk':
     page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');window.MirandeskAndroid={restoreSession:()=>"+json.dumps(code)+",rememberSession:()=>true,sessionReady:()=>true,forgetSession:()=>true};")
    page.goto(url)
    if w<1000:page.evaluate("new Promise(r=>{let l=document.createElement('link');l.rel='stylesheet';l.href='/android-layout.css';l.onload=r;document.head.append(l)})")
    if app=='mirandesk':page.locator('#code').fill(code);page.locator('#login-form button').click()
    page.locator('#app').wait_for(state='visible');page.locator('.dock-panel').wait_for()
    if page.locator('#menu').is_visible():page.locator('#menu').click()
    page.locator('#nav [data-view=files]').click();return page
   page=openpage(token,1440,900)
   with page.expect_file_chooser() as info:page.get_by_text('↑ Enviar arquivos',exact=True).click()
   info.value.set_files([str(img),str(pdf),str(txt)]);page.get_by_text('▤ sample.txt',exact=True).wait_for(timeout=15000)
   page.get_by_role('button',name='Visualizar em grade').click();page.locator('.file-grid .file-tile').first.wait_for()
   assert page.locator('.file-tile').count()==3
   thumb=page.locator('.file-thumb');thumb.wait_for();page.locator('.file-thumb.thumb-ready').wait_for();page.wait_for_timeout(150);assert thumb.evaluate('(i)=>i.naturalWidth>0')
   assert thumb.evaluate('(i)=>i.src.startsWith("blob:")')
   assert page.locator('.file-tile').filter(has_text='reader.pdf').get_by_text('PDF',exact=True).count()==1
   assert page.locator('.file-tile').filter(has_text='sample.txt').get_by_text('TXT',exact=True).count()==1
   assert page.get_by_role('button',name='Baixar sample.txt').count()==1 and page.get_by_role('button',name='Mover arquivo').count()==3
   rows=api('state',space=sp)['files'];assert all(f.get('uploadedByName')=='Synthetic owner' and f.get('uploadedByAvatar')=='initials' for f in rows),rows
   assert page.locator('.file-provenance').get_by_text('Enviado por Synthetic owner',exact=True).count()==3
   # Simulate the response from a preexisting legacy row lacking provenance.
   def legacy(route):
    if 'action=state' in route.request.url:
     resp=route.fetch();data=resp.json()
     for f in data['files']:
      if f['filename']=='sample.txt':
       for k in ['uploadedBy','uploadedByName','uploadedByAvatar']:f.pop(k,None)
     route.fulfill(response=resp,json=data)
    else:route.continue_()
   page.route('**/api.php?*',legacy);page.locator('#refresh').click();page.get_by_text('Remetente não identificado',exact=True).wait_for();page.unroute('**/api.php?*',legacy);page.locator('#refresh').click()
   print('PASS authoritative uploader name/avatar/date and unidentified legacy entry',flush=True)
   print('PASS list/grid toggle, authorized lazy thumbnail, file type marks, row actions',flush=True)
   for w,h in [(1440,900),(960,540),(390,780),(285,340)]:
    page.set_viewport_size({'width':w,'height':h});page.wait_for_timeout(150);assert page.locator('.file-grid').evaluate('(e)=>e.scrollWidth<=e.clientWidth+2')
    print('PASS file grid no horizontal scroll',w,h,flush=True)
   page.set_viewport_size({'width':390,'height':780});page.wait_for_timeout(150);page.get_by_role('button',name='Ler PDF reader.pdf').first.click()
   page.get_by_text('Documento local verificado.',exact=True).wait_for(timeout=15000)
   assert 'Página 1 de 3' in page.locator('.pdf-page-number').inner_text();canvas=page.locator('.pdf-page')
   first=canvas.evaluate("(c)=>c.toDataURL()");page.get_by_role('button',name='Página seguinte').click();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   assert 'Página 2 de 3' in page.locator('.pdf-page-number').inner_text() and canvas.evaluate("(c)=>c.toDataURL()")!=first
   before=canvas.evaluate('(c)=>c.width');page.get_by_role('button',name='Aumentar zoom').click();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   assert canvas.evaluate('(c)=>c.width')>before
   page.get_by_role('button',name='Ajustar à largura').click();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   page.get_by_role('button',name='Miniaturas',exact=True).click();page.locator('.pdf-thumb-ready').first.wait_for(timeout=15000)
   page.get_by_role('button',name='Miniatura da página 3').click();page.get_by_text('Página 3 de 3',exact=False).wait_for();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   page.get_by_role('button',name='Sumário',exact=True).click();page.get_by_text('Synthetic section 1',exact=True).wait_for();page.get_by_text('Synthetic section 1',exact=True).click();page.get_by_text('Página 1 de 3',exact=False).wait_for();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   page.get_by_role('button',name='Pesquisar',exact=True).click();page.get_by_label('Texto para pesquisar no PDF',exact=True).fill('Synthetic PDF page 2');page.get_by_role('button',name='Buscar texto no PDF').click();page.get_by_role('button',name='Resultado na página 2').wait_for();page.get_by_role('button',name='Resultado na página 2').click();page.get_by_text('Página 2 de 3',exact=False).wait_for();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   page.get_by_role('button',name='Pesquisar',exact=True).click();page.get_by_label('Número da página',exact=True).fill('3');page.get_by_role('button',name='Ir à página').click();page.get_by_text('Página 3 de 3',exact=False).wait_for();page.get_by_text('Documento local verificado.',exact=True).wait_for()
   print('PASS PDF page thumbnails, outline, text search, fit-width/direct page',flush=True)
   assert page.locator('#dialog').bounding_box()['width']<391
   page.locator('#dialog-close').click();assert not page.locator('#dialog').is_visible()
   print('PASS embedded local PDF page rendering, next and zoom, mobile modal and cleanup',flush=True)
   page.get_by_role('button',name='Visualizar em lista').click();assert page.locator('.file-row').count()==4
   page.get_by_text('▤ reader.pdf',exact=True).click();page.get_by_text('Documento local verificado.',exact=True).wait_for();page.locator('#dialog-close').click()
   # Malformed body of equal length cannot be viewed because the digest differs.
   actual=next(f for f in api('state',space=sp)['files'] if f['filename']=='reader.pdf');bad=bytearray(pdf.read_bytes());bad[-20]^=1
   def tamper(route):
    if 'action=download' in route.request.url and actual['id'] in route.request.url:route.fulfill(status=200,body=bytes(bad),content_type='application/pdf')
    else:route.continue_()
   page.route('**/api.php?*',tamper);page.get_by_role('button',name='Ler PDF reader.pdf').click();page.get_by_text('O tamanho ou SHA-256 do arquivo não confere.',exact=True).wait_for();assert page.locator('.pdf-page').evaluate('(c)=>c.width')==300
   page.locator('#dialog-close').click();print('PASS corrupted original rejected before PDF parsing',flush=True)
   reader=openpage(read,390,780);reader.get_by_role('button',name='Visualizar em grade').click();assert reader.locator('.file-tile').count()==3
   assert reader.get_by_role('button',name='Mover arquivo').first.is_disabled()
   reader.get_by_role('button',name='Ler PDF reader.pdf').first.click();reader.get_by_text('Documento local verificado.',exact=True).wait_for();print('PASS read-only scoped PDF and file actions',flush=True)
   assert not errors,errors
   assert not external,external
   browser.close()
 finally:server.terminate();server.wait()
