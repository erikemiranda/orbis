"""Synthetic local API+browser test; no real images or accounts."""
import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket,base64,io
from pathlib import Path
from PIL import Image
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2];base=root.parent
prev=base/'mandelbind-player/web/testing';php=prev/'php-local/local/usr/bin/php8.4';lib=prev/'php-local/local/usr/lib/x86_64-linux-gnu';chromium=prev/'chromium-local/local/usr/lib/chromium/chromium-headless-shell'
with tempfile.TemporaryDirectory(prefix='avatar-photo-qa-') as tmp:
 d=Path(tmp);public=d/'public';shutil.copytree(root/'web/public',public);shutil.copy(root/'server/public/api.php',public);data=d/'data';data.mkdir()
 token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)}
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,body=None,space='',code=token):
   rq=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=None if body is None else json.dumps(body).encode())
   return json.load(urllib.request.urlopen(rq))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Synthetic owner','avatar':'sun'})
  sp=api('space_create',{'name':'Synthetic workspace','kind':'team'})['space']['id'];read=api('space_token',{'spaceId':sp,'role':'read','label':'Synthetic Reader'})['token'];api('profile_update',{'name':'Synthetic reader','avatar':'moon'},code=read)
  api('mutate',{'entity':'task','op':'upsert','item':{'title':'Synthetic task','status':'todo'}},space=sp)
  api('mutate',{'entity':'message','op':'upsert','item':{'text':'Synthetic message','fileIds':[]}},space=sp)
  source=Image.new('RGB',(510,260),'#a521cb');exif=Image.Exif();exif[270]='SENSITIVE TEST METADATA';photo=d/'image.jpg';source.save(photo,exif=exif)
  with sync_playwright() as pw:
   browser=pw.chromium.launch(executable_path=str(chromium),headless=True,args=['--no-sandbox','--disable-dev-shm-usage']);errors=[]
   def boot(code,width):
    page=browser.new_page(viewport={'width':width,'height':850},has_touch=width<1000);page.on('pageerror',lambda e:errors.append(str(e)));page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');window.MirandeskAndroid={restoreSession:()=>"+json.dumps(code)+",rememberSession:()=>true,sessionReady:()=>true,forgetSession:()=>true}");page.goto(url);page.locator('#app').wait_for(state='visible');return page
   def nav(page,view):
    if page.locator('#menu').get_attribute('aria-expanded')=='false':page.locator('#menu').click()
    page.locator('#nav [data-view='+view+']').click()
   def profile(page):
    if page.locator('#menu').get_attribute('aria-expanded')=='false':page.locator('#menu').click()
    page.locator('#my-profile').click();return page.get_by_label('Escolher foto de perfil',exact=True)
   page=boot(token,390);picker=profile(page)
   picker.set_input_files({'name':'false.png','mimeType':'image/png','buffer':b'<svg xmlns="http://www.w3.org/2000/svg"></svg>'});page.get_by_text('Use uma imagem JPEG',exact=False).wait_for();assert not page.locator('.profile-preview .avatar-photo').count()
   picker.set_input_files({'name':'oversized.jpg','mimeType':'image/jpeg','buffer':b'X'*(20*1024*1024+1)});page.get_by_text('Escolha uma imagem de até 20 MB.',exact=True).wait_for()
   picker.set_input_files(str(photo));preview=page.locator('.profile-preview .avatar-photo');preview.wait_for();src=preview.get_attribute('src');assert src.startswith('data:image/jpeg;base64,');raw=base64.b64decode(src.split(',',1)[1]);assert len(raw)<=48*1024 and b'SENSITIVE TEST METADATA' not in raw and Image.open(io.BytesIO(raw)).size==(128,128)
   assert preview.evaluate("(img)=>{const p=img.parentElement,r=p.getBoundingClientRect(),a=getComputedStyle(p),b=getComputedStyle(img);return r.width===r.height&&a.borderRadius==='50%'&&a.overflow==='hidden'&&b.borderRadius==='50%'&&b.objectFit==='cover'}")
   print('PASS circular profile preview on portrait',flush=True)
   assert not api('session')['profile']['avatarImage'];page.get_by_text('Salvar perfil',exact=True).click();page.locator('#dialog').wait_for(state='hidden');assert api('session')['profile']['avatarImage']==src.split(',',1)[1]
   print('PASS raster signature, 20MiB input cap, 128px JPEG, stripped metadata, explicit save, no original upload',flush=True)
   page.reload();page.locator('#my-profile .avatar-photo').wait_for();reader=boot(read,1280);nav(reader,'team');reader.locator('.team-member',has_text='Synthetic owner').locator('.avatar-photo').wait_for();nav(reader,'tasks');reader.locator('.person-badge',has_text='Criado por Synthetic owner').locator('.avatar-photo').wait_for();nav(reader,'chat');reader.locator('.bubble',has_text='Synthetic message').locator('.avatar-photo').wait_for()
   assert reader.locator('.bubble',has_text='Synthetic message').locator('.avatar-photo').evaluate("(img)=>{const p=img.parentElement,r=p.getBoundingClientRect(),a=getComputedStyle(p);return r.width===r.height&&a.borderRadius==='50%'&&a.overflow==='hidden'}")
   print('PASS circular actual chat photo and persisted avatar in team/tasks',flush=True)
   profile(page);page.get_by_text('Remover foto',exact=True).click();assert not page.locator('.profile-preview .avatar-photo').count();page.get_by_role('button',name='Raposa').click();page.get_by_text('Salvar perfil',exact=True).click();page.locator('#dialog').wait_for(state='hidden');assert api('session')['profile']['avatarImage']=='' and api('session')['profile']['avatar']=='fox'
   print('PASS remove and choose emoji',flush=True)
   assert not errors,errors;browser.close()
 finally:server.terminate();server.wait()
