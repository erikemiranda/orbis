"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));flavor=os.environ.get('FILE_FLAVOR','mirandesk');brand='Orbis' if flavor=='orbis' else 'Mirandesk';repo='orbis-public' if flavor=='orbis' else 'mirandesk';display=os.environ.get('FILE_DISPLAY','185');ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],env={**os.environ,'TEST_GUI':'1'},check=True)
  from PIL import Image
  fixtures=[]
  for name,color in [('image-A.png',(30,210,150)),('image-B.png',(210,30,90))]:
   fixture=d/name;Image.new('RGB',(1800,1100),color).save(fixture);fixtures.append(fixture)
  video=d/'sample-video.mp4';ffenv={**os.environ};ffenv.pop('LD_LIBRARY_PATH',None)
  subprocess.run(['ffmpeg','-v','error','-f','lavfi','-i','testsrc2=size=320x180:rate=20','-t','8','-c:v','libx264','-pix_fmt','yuv420p','-y',str(video)],env=ffenv,check=True);fixtures.append(video)
  uploader=here/'../src/api.rb'
  for fixture in fixtures:
   subprocess.run([ruby,'-e',"require ARGV[0]; a=WorkspaceApi.new(base:ARGV[1],token:ARGV[2],flavor:ARGV[3],test_mode:true); s=a.request('session')['spaces'][0]['id']; a.upload(s,ARGV[4]);",str(uploader),url,token,flavor,str(fixture)],check=True)
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-media-{flavor}-native-gui.log','wb') as log:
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
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root','/tmp/media-viewer-test-failure.png'],check=False);print('DEBUG',read(),flush=True);raise AssertionError(msg)





     x('windowsize',win,1500,1300);time.sleep(1)
     nav('files');wait_pred(lambda:read().get('fileView')=='list','initial list mode')
     image_id=next(f['id'] for f in state()['files'] if f['filename']=='image-A.png')
     fill(read()['fileSearch'],'image-A.png');wait_pred(lambda:'Abrir imagem' in read().get('fileRows',{}).get(image_id,{}),'image action')
     click(read()['fileRows'][image_id]['name']);wait_pred(lambda:read().get('imageViewer',{}).get('filename')=='image-A.png','image displayed')
     initial=read()['imageViewer'];assert initial['width']==1800 and initial['height']==1100 and initial['shownWidth']<1800 and initial['shownHeight']<1100
     print('PASS real verified image bitmap in fit mode',initial,flush=True)
     bclick('Ampliar',True);wait_pred(lambda:read()['imageViewer']['viewport'][0]>initial['viewport'][0]+200,'expanded image')
     bclick('Ampliar',True);wait_pred(lambda:abs(read()['imageViewer']['viewport'][0]-initial['viewport'][0])<30,'restored image');print('PASS image expand/restore',flush=True)
     click(read()['imageControls']['zoom']);x('key','End','Return');wait_pred(lambda:read().get('imageViewer',{}).get('zoom')==400,'image zoom')
     assert read()['imageViewer']['shownWidth']>initial['shownWidth'];print('PASS image zoom',flush=True)
     v=read()['imageControls']['viewport'];drag((v[0]+v[2]//2,v[1]+v[3]//2),(v[0]+v[2]//2-170,v[1]+v[3]//2-130));wait_pred(lambda:any(read().get('imageViewer',{}).get('scroll',[])),'image pan');print('PASS drag pan on enlarged bitmap',flush=True)
     bclick('Próxima ›',True);wait_pred(lambda:read().get('imageViewer',{}).get('filename')=='image-B.png','next image')
     bclick('‹ Anterior',True);wait_pred(lambda:read().get('imageViewer',{}).get('filename')=='image-A.png','previous image')
     print('PASS folder image navigation',flush=True)
     bclick('Fechar',True);time.sleep(.8)
     video_id=next(f['id'] for f in state()['files'] if f['filename']=='sample-video.mp4')
     fill(read()['fileSearch'],'sample-video.mp4');wait_pred(lambda:'Ver vídeo' in read().get('fileRows',{}).get(video_id,{}),'video action')
     click(read()['fileRows'][video_id]['name']);wait_pred(lambda:read().get('videoPlayer',{}).get('ready'),'video loaded')
     initial=read()['videoPlayer'];assert initial['duration']>=7500
     original_video_viewport=read()['videoControls']['viewport'];bclick('Ampliar',True);wait_pred(lambda:read()['videoControls']['viewport'][2]>original_video_viewport[2]+200,'expanded video')
     bclick('Ampliar',True);wait_pred(lambda:abs(read()['videoControls']['viewport'][2]-original_video_viewport[2])<30,'restored video');print('PASS video expand/restore',flush=True)
     bclick('▶ Reproduzir',True);wait_pred(lambda:read().get('videoPlayer',{}).get('position',0)>400,'video playback')
     bclick('Pausar',True);time.sleep(.5);p=read()['videoPlayer']['position'];time.sleep(.5);assert abs(read()['videoPlayer']['position']-p)<400
     seek=read()['videoControls']['seek'];click(seek);x('key','Home');x('key','PageUp','PageUp','PageUp','PageUp','PageUp','PageUp');wait_pred(lambda:read().get('videoPlayer',{}).get('position',0)>2500,'video seeking')
     volume=read()['videoControls']['volume'];click(volume);x('key','Home');wait_pred(lambda:read().get('videoPlayer',{}).get('volume',1)<0.1,'video volume')
     print('PASS video playing, pause, seek and volume',flush=True)
     bclick('Fechar',True);time.sleep(.7)
    finally:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
