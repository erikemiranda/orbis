import os,tempfile,subprocess,hashlib,secrets,shutil,time,json,urllib.request,socket
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2];base=root.parent;prev=base/'mandelbind-player/web/testing';php=prev/'php-local/local/usr/bin/php8.4';lib=prev/'php-local/local/usr/lib/x86_64-linux-gnu';chromium=prev/'chromium-local/local/usr/lib/chromium/chromium-headless-shell'
with tempfile.TemporaryDirectory(prefix='room-monitor-qa-') as tmp:
 d=Path(tmp);public=d/'public';shutil.copytree(root/'web/public',public);shutil.copy(root/'server/public/api.php',public);shutil.copy(root/'android/assets/android-layout.css',public/'android-layout.css');data=d/'data';data.mkdir()
 token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close();url=f'http://127.0.0.1:{port}/'
 server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,body=None,space='',code=token):
   rq=urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=None if body is None else json.dumps(body).encode())
   return json.load(urllib.request.urlopen(rq))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Synthetic manager','avatar':'initials'})
  sp=api('space_create',{'name':'Synthetic workspace','kind':'team'})['space']['id'];other=api('space_create',{'name':'Secondary unrelated space','kind':'personal'})['space']['id']
  reader=api('space_token',{'spaceId':sp,'role':'read','label':'Synthetic Reader'});api('profile_update',{'name':'Synthetic reader','avatar':'initials'},code=reader['token'])
  original=api('state',space=sp)['chatChannels'];roomA=secrets.token_hex(16);roomB=secrets.token_hex(16)
  api('chat_channels',{'channels':original+[{'id':roomA,'title':'Sala A','memberIds':[reader['id']],'restricted':True},{'id':roomB,'title':'Sala B','memberIds':[],'restricted':True}],'expectedChannels':original},space=sp)
  for rid,name in [('general','General history'),(roomA,'A private history'),(roomB,'B restricted history')]:api('mutate',{'entity':'message','op':'upsert','item':{'text':name,'fileIds':[],'channelId':rid}},space=sp)
  with sync_playwright() as pw:
   browser=pw.chromium.launch(executable_path=str(chromium),headless=True,args=['--no-sandbox','--disable-dev-shm-usage']);errors=[]
   def openpage(code,w,h,read=False):
    page=browser.new_page(viewport={'width':w,'height':h},has_touch=w<1000);page.on('pageerror',lambda e:errors.append(str(e)))
    page.add_init_script("localStorage.setItem('orbis_intro_tour_v1','done');window.MirandeskAndroid={restoreSession:()=>"+json.dumps(code)+",rememberSession:()=>true,sessionReady:()=>true,forgetSession:()=>true};")
    page.goto(url)
    if w<1000:page.evaluate("new Promise(r=>{let l=document.createElement('link');l.rel='stylesheet';l.href='/android-layout.css';l.onload=r;document.head.append(l)})")
    page.locator('#app').wait_for(state='visible');page.locator('.dock-panel').wait_for()
    if page.locator('#menu').is_visible():page.locator('#menu').click()
    page.locator('#nav [data-view=chat]').click();page.get_by_role('button',name='Monitorar salas').click();page.locator('.chat-monitor-pane').first.wait_for();return page
   page=openpage(token,1440,900)
   assert page.locator('.chat-monitor-pane').count()==3
   for rid,name in [('general','General history'),(roomA,'A private history'),(roomB,'B restricted history')]:
    pane=page.locator('.chat-monitor-pane[data-room="'+rid+'"]');assert pane.get_by_text(name,exact=True).count()==1
    assert page.locator('.chat-monitor-pane').get_by_text(name,exact=True).count()==1
    pane.locator('textarea').fill('Draft '+name)
   page.locator('.chat-monitor-pane[data-room="'+roomA+'"]').get_by_role('button',name='Enviar para Sala A').click();page.wait_for_timeout(1100)
   assert any(m['text']=='Draft A private history' and m['channelId']==roomA for m in api('state',space=sp)['messages'])
   assert page.locator('.chat-monitor-pane[data-room=general] textarea').input_value()=='Draft General history'
   assert page.locator('.chat-monitor-pane[data-room="'+roomB+'"] textarea').input_value()=='Draft B restricted history'
   assert page.locator('.chat-monitor-pane[data-room="'+roomA+'"] textarea').input_value()==''
   for w,h in [(1440,900),(960,540),(390,780),(285,340)]:
    page.set_viewport_size({'width':w,'height':h});page.wait_for_timeout(160);grid=page.locator('.chat-monitor-grid')
    assert grid.evaluate('(e)=>e.clientWidth+2>=e.scrollWidth')
    assert page.locator('.chat-monitor-pane').count()==3
    print('PASS monitor viewport',w,h,flush=True)
   page.set_viewport_size({'width':1440,'height':900});page.wait_for_timeout(150)
   pane=page.locator('.chat-monitor-pane[data-room="'+roomB+'"]');pane.get_by_role('button',name='Abrir chat completo').click()
   assert page.locator('#chat-compose').input_value()=='Draft B restricted history'
   page.get_by_role('button',name='Monitorar salas').click();assert page.locator('.chat-monitor-pane[data-room=general] textarea').input_value()=='Draft General history'
   print('PASS three independent histories and drafts, exact room send and full-chat handoff',flush=True)
   p=openpage(reader['token'],390,780,True);assert p.locator('.chat-monitor-pane').count()==2
   assert not p.locator('.chat-monitor-pane[data-room="'+roomB+'"]').count()
   assert not p.get_by_text('B restricted history',exact=True).count()
   assert all(pane.locator('textarea').is_disabled() for pane in p.locator('.chat-monitor-pane').all())
   current=api('state',space=sp)['chatChannels'];updated=[{**c,'memberIds':[]} if c['id']==roomA else c for c in current]
   api('chat_channels',{'channels':updated,'expectedChannels':current},space=sp)
   p.locator('.chat-monitor-pane').first.wait_for(state='detached',timeout=8000)
   assert not p.get_by_text('A private history',exact=True).count()
   print('PASS scoped reader restricted rooms and live revocation',flush=True)
   assert not errors,errors
   browser.close()
 finally:server.terminate();server.wait()
