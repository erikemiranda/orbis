import os,sys,subprocess,tempfile,pathlib,hashlib,secrets,socket,time,urllib.request,json,shutil
root=pathlib.Path(__file__).resolve().parents[2]
ruby=os.environ['RUBY_BIN'];php=os.environ.get('ORBIS_PHP') or shutil.which('php');lib=os.environ.get('ORBIS_PHP_LIB','')
if not php:raise RuntimeError('Set ORBIS_PHP')
with tempfile.TemporaryDirectory() as temp:
 d=pathlib.Path(temp);(d/'server').mkdir();(d/'data').mkdir();shutil.copy(root/'orbis-public/server/public/api.php',d/'server/api.php')
 token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sk:sk.bind(('127.0.0.1',0));port=sk.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';srv=subprocess.Popen([php,'-n','-S',f'127.0.0.1:{port}','-t',str(d/'server')],env={**os.environ,'LD_LIBRARY_PATH':lib,'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  def api(action,body=None,space=''):
   return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'},data=json.dumps(body).encode() if body is not None else None),timeout=3))
  for i in range(60):
   try:api('session');break
   except OSError:time.sleep(.1)
  api('profile_update',{'name':'Admin Teste','avatar':'sun'});space=api('space_create',{'name':'Equipe Teste','kind':'team'})['space']['id']
  restricted=secrets.token_hex(16)
  api('chat_channels',{'channels':[{'id':'general','title':'Geral','restricted':False,'memberIds':[]},{'id':restricted,'title':'Diretoria','restricted':True,'memberIds':[]}]},space)
  read=api('space_token',{'spaceId':space,'label':'Leitor','role':'read'})['token']
  api('mutate',{'entity':'task','op':'upsert','item':{'id':secrets.token_hex(16),'title':'Tarefa teste','status':'doing'}},space)
  env={**os.environ,'DISPLAY':'127.0.0.1:94','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(d/'geometry.json'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf'}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':94','-screen','0','1440x900x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   app=subprocess.Popen([ruby,str(root/'ruby-desktop/tests/orbis_features_fixture.rb')],env=env)
   deadline=time.time()+40
   try:
    while app.poll() is None and time.time()<deadline:
     for title in ('Teste QR','Aparência','Tour do Orbis'):
      r=subprocess.run([os.environ['XDOTOOL'],'search','--onlyvisible','--name','^'+title+'$'],env=env,capture_output=True,text=True)
      if r.returncode==0 and r.stdout.strip():
       win=r.stdout.strip().splitlines()[0]
       subprocess.run([os.environ['XDOTOOL'],'windowfocus',win,'key','Escape'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
     time.sleep(.25)
    if app.poll() is None:raise RuntimeError('GUI fixture timeout')
    if app.returncode:raise RuntimeError('GUI fixture failed')
    # Second native fixture uses a real restricted reader token.
    member_env={**env,'TEST_TOKEN':read,'TEST_MEMBER':'1','DOCK_PREF':str(d/'reader-dock.json'),'DOCK_DEBUG':str(d/'reader-geometry.json')}
    subprocess.run([ruby,str(root/'ruby-desktop/tests/orbis_features_fixture.rb')],env=member_env,check=True,timeout=15)
   finally:
    if app.poll() is None:app.terminate();app.wait()
  finally:xvfb.terminate();xvfb.wait()
 finally:srv.terminate();srv.wait()
