"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));flavor='orbis';brand='Orbis' if flavor=='orbis' else 'Mirandesk';repo='orbis-public' if flavor=='orbis' else 'mirandesk';display=os.environ.get('FILE_DISPLAY','105');ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],check=True)
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-files-{flavor}-native-gui.log','wb') as log:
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
      for _ in range(100):
       if fn():return
       time.sleep(.15)
      raise AssertionError(msg)



     x('windowsize',win,1500,1300);time.sleep(1)
     nav('team')
     def dialog(title):
      for _ in range(30):
       wins=subprocess.run([xdotool,'search','--onlyvisible','--name','^'+title+'$'],env=env,capture_output=True,text=True)
       if wins.returncode==0 and wins.stdout.strip():
        x('windowfocus',wins.stdout.strip().splitlines()[-1]);return
       time.sleep(.2)
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root','/tmp/ruby-files-dialog-missing.png'],check=True);print('DEBUG',read(),flush=True);print(subprocess.run([xdotool,'search','--onlyvisible','--name','.*'],env=env,capture_output=True,text=True).stdout,flush=True);raise AssertionError('Missing dialog '+title)
     from PIL import Image
     original=d/'portrait.png';img=Image.new('RGB',(360,220),(0,200,100));img.save(original)
     bclick('Meu perfil');dialog('Meu perfil')
     fill(read()['formFields']['name'],'Pessoa Avatar')
     r=read()['formFields']['photo'];click(r);x('key','End','Return');time.sleep(.25)
     bclick('Salvar',True);dialog('Escolher arquivos')
     x('key','ctrl+l');x('type','--clearmodifiers',str(original));x('key','Return');time.sleep(.7)
     dialog('Prévia da foto');wait_pred(lambda:any(n=='Usar esta foto' for n,r in read().get('buttons',[])),'preview button');bclick('Usar esta foto',True)
     wait_pred(lambda:api('session')['profile'].get('avatarImage'),'saved photo')
     import base64,io
     p=api('session')['profile'];stored=base64.b64decode(p['avatarImage'],validate=True);out=Image.open(io.BytesIO(stored))
     assert p['name']=='Pessoa Avatar' and out.format=='JPEG' and out.size==(128,128) and original.exists()
     print('PASS image selected from device, cropped preview accepted, JPEG profile actually persisted',flush=True)
     time.sleep(.7);bclick('Meu perfil');dialog('Meu perfil')
     r=read()['formFields']['photo'];click(r);x('key','End','Return');time.sleep(.3);bclick('Salvar',True)
     wait_pred(lambda:not api('session')['profile'].get('avatarImage'),'photo removed')
     print('PASS photo removed via profile form; original untouched',flush=True)
    finally:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
