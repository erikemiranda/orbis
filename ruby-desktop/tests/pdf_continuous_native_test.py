"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));flavor=os.environ.get('FILE_FLAVOR','mirandesk');brand='Orbis' if flavor=='orbis' else 'Mirandesk';repo='orbis-public' if flavor=='orbis' else 'mirandesk';display=os.environ.get('FILE_DISPLAY','105');ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],env={**os.environ,'TEST_GUI':'1'},check=True)
  from reportlab.pdfgen import canvas
  pdf=d/'reader-fixture.pdf';c=canvas.Canvas(str(pdf))
  for i in range(1,25):
   if i==12:c.setPageSize((842,595))
   else:c.setPageSize((595,842))
   c.drawString(56,500,f'Test page {i}'+(' target unique phrase' if i==16 else ''));c.rect(55,100,420,200);c.showPage()
  c.save()
  uploader=here/'../src/api.rb'
  subprocess.run([ruby,'-e',"require ARGV[0]; a=WorkspaceApi.new(base:ARGV[1],token:ARGV[2],flavor:ARGV[3],test_mode:true); s=a.request('session')['spaces'][0]['id']; f=a.upload(s,ARGV[4]); a.request('mutate',space:s,body:{'entity'=>'message','op'=>'upsert','item'=>{'text'=>'PDF fixture','fileIds'=>[f['id']]}});",str(uploader),url,token,flavor,str(pdf)],check=True)
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-pdf-continuous-{flavor}-gui.log','wb') as log:
    app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
    try:
     def x(*args):subprocess.run([xdotool,*map(str,args)],env=env,check=True)
     def read(path=geo):return json.loads(path.read_text())
     def drag(src,dst):
      x('mousemove',*src,'mousedown',1);time.sleep(.2)
      for j in range(1,13):x('mousemove',src[0]+(dst[0]-src[0])*j//12,src[1]+(dst[1]-src[1])*j//12);time.sleep(.04)
      time.sleep(.25);x('mouseup',1);time.sleep(1.3)
     def center(r):return (r[0]+r[2]//2,r[1]+r[3]//2)
     for _ in range(60):
      if geo.exists():break
      if app.poll() is not None:raise RuntimeError('Native startup failed')
      time.sleep(.2)
     time.sleep(.5)
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name',f'^{brand} · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines()[0]
     x('windowfocus',win)
     def api(action,space=''):
      return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token})))
     space=api('session')['spaces'][0]['id']
     def state():return api('state',space)
     def click(rect):x('mousemove',*center(rect),'click',1);time.sleep(.4)
     def nav(view):click(read()['nav'][view]);time.sleep(.7)
     def bclick(label,last=False):
      bs=[r for n,r in read().get('buttons',[]) if n==label]
      assert bs,('button unavailable',label,read());click(bs[-1] if last else bs[0])
     def fill(rect,value):
      click(rect);x('key','ctrl+a');x('type','--clearmodifiers',value);time.sleep(.25)
     def wait_pred(fn,msg):
      for _ in range(120):
       if fn():return
       time.sleep(.15)
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root','/tmp/pdf-continuous-failure.png'],check=False);print('DEBUG',read(),flush=True);raise AssertionError(msg)





     x('windowsize',win,1500,1300);time.sleep(1)
     nav('chat');wait_pred(lambda:any(n=='▤ reader-fixture.pdf' for n,r in read().get('buttons',[])),'PDF named attachment');bclick('▤ reader-fixture.pdf',True);wait_pred(lambda:read().get('pdfReader',{}).get('width',0)>300,'chat PDF opens');bclick('Fechar',True);wait_pred(lambda:not read().get('pdfReader'),'close chat PDF');print('PASS native chat PDF name opens internal PDF viewer',flush=True)
     nav('files');wait_pred(lambda:read().get('fileView')=='list','initial list mode')
     pdf_id=next(f['id'] for f in state()['files'] if f['filename']=='reader-fixture.pdf')
     fill(read()['fileSearch'],'reader-fixture.pdf');wait_pred(lambda:'Abrir PDF' in read().get('fileRows',{}).get(pdf_id,{}),'PDF action')
     click(read()['fileRows'][pdf_id]['name'])
     wait_pred(lambda:read().get('pdfReader',{}).get('width',0)>300,'PDF first bitmap')
     before_expand=read()['pdfReader']['viewport'];bclick('Ampliar',True);wait_pred(lambda:read()['pdfReader']['viewport'][0]>before_expand[0]+200,'expanded PDF')
     bclick('Ampliar',True);wait_pred(lambda:abs(read()['pdfReader']['viewport'][0]-before_expand[0])<30,'restored PDF');print('PASS PDF expand/restore',flush=True)
     initial=read()['pdfReader'];assert initial['pages']==24 and initial['zoom']=='fit-width' and initial['columns']==1 and initial['thumbnailVisible']
     wait_pred(lambda:len(read().get('pdfReader',{}).get('thumbnailCached',[]))>=3,'default raster thumbnails loaded')
     print('PASS default continuous PDF and real lazy bitmap thumbnails',read()['pdfReader'],flush=True)
     vp=read()['pdfControls']['viewport'];x('mousemove',*center(vp),'click','--repeat','40','5')
     wait_pred(lambda:read().get('pdfReader',{}).get('page',0)>=2,'continuous mouse scroll page')
     assert read()['pdfReader']['scroll'][1]>0
     print('PASS direct vertical continuous scroll without page button',read()['pdfReader']['page'],flush=True)
     bclick('Miniaturas ▾',True);wait_pred(lambda:not read().get('pdfReader',{}).get('thumbnailVisible',True),'collapse thumbnails')
     # Button geometry debug uses original label; same rectangle is now expand.
     bclick('Miniaturas ▾',True);wait_pred(lambda:read().get('pdfReader',{}).get('thumbnailVisible'),'expand thumbnails')
     print('PASS collapse/expand sidebar',flush=True)
     z=read()['pdfControls']['zoom'];click(z);x('key','Home','Down','Return')
     wait_pred(lambda:read().get('pdfReader',{}).get('zoom')=='fit-height','fit-height')
     fit=read()['pdfReader'];assert fit['slotHeight']<=fit['viewport'][1] and fit['slotHeight']>=fit['viewport'][1]-60,fit
     print('PASS fit-height scales whole page to viewport',fit['slotHeight'],fit['viewport'],flush=True)
     spread=read()['pdfControls']['spread'];click(spread);x('key','End','Return')
     wait_pred(lambda:read().get('pdfReader',{}).get('columns')==2,'two page mode')
     wait_pred(lambda:len(set(read().get('pdfReader',{}).get('cached',[]))&set(read().get('pdfReader',{}).get('visible',[])))>=2,'two actual visible bitmaps')
     print('PASS two-page side by side continuous layout',read()['pdfReader'],flush=True)
     fill(read()['pdfControls']['search'],'target unique phrase');bclick('Buscar',True)
     wait_pred(lambda:read().get('pdfSearch',{}).get('count')==1,'PDF search')
     assert read()['pdfSearch']['pages']==[16]
     time.sleep(.75);results=read()['pdfControls']['results'];click([results[0]+15,results[1]+10,100,18]);wait_pred(lambda:16 in read().get('pdfReader',{}).get('cached',[]) and 16 in read()['pdfReader']['visible'],'search result jump to raster page')
     print('PASS local search jumps to exact visible page',flush=True)
     thumbnails=read()['pdfControls']['thumbnails'];start=read()['pdfReader']['page'];click([thumbnails[0]+20,thumbnails[1]+136,80,58]);wait_pred(lambda:read().get('pdfReader',{}).get('page')!=start,'thumbnail click page navigation')
     print('PASS thumbnail click navigation',flush=True)
     z=read()['pdfControls']['zoom'];click(z);x('key','End','Return')
     wait_pred(lambda:read().get('pdfReader',{}).get('zoom')==200 and read()['pdfReader'].get('height',0)>1400,'fixed PDF zoom')
     r=read()['pdfReader'];assert r['cacheCount']<=12 and r['cacheBytes']<=80*1024*1024 and r['thumbnailCount']<=32,r
     print('PASS zoom and bounded lazy page/thumbnail caches',r,flush=True)
     bclick('Fechar',True);wait_pred(lambda:not read().get('pdfReader'),'close PDF')
     print('PASS close PDF',flush=True)
    finally:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
