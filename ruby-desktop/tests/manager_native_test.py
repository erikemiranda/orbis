"""Native GUI workflows tested against real isolated PHP API."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
root=pathlib.Path(__file__).resolve().parents[2];ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(root/'ruby-desktop/tests/api_test.rb'),url,token,'orbis'],check=True)
  def post(action,body,space='',code=token):
   return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=json.dumps(body).encode())))
  sp=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token})))['spaces'][0]['id']
  post('profile_update',{'name':'=Teste seguro','avatar':'initials'})
  reader=post('space_token',{'spaceId':sp,'label':'Leitor','role':'read'})['token']
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:167','GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':'orbis','TEST_EXPORT_DIR':str(d),'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':167','-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open('/tmp/ruby-orbis-manager-gui.log','wb') as log:
    app=subprocess.Popen([ruby,str(root/'ruby-desktop/tests/real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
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
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Orbis · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines()[0]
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
      for _ in range(40):
       if fn():return
       time.sleep(.15)
      raise AssertionError((msg,read()))



     x('windowsize',win,1500,1300);time.sleep(1);nav('manager')
     wait_pred(lambda:read().get('managerReady'),'manager report ready')
     wait_pred(lambda:read().get('managerDailyCount')==30 and read().get('managerChartVirtual',[0])[0]>=30*41,'chart has native horizontal range')
     r=read()['managerPeriod'];x('mousemove',*center(r),'click',1);time.sleep(.25);x('key','Escape');time.sleep(.2);x('key','Down')
     wait_pred(lambda:read().get('managerPeriodSelection')==2 and read().get('managerReady') and read().get('managerDailyCount')==90 and read().get('managerChartVirtual',[0])[0]>=90*41,'90 day report range')
     for _ in range(35):
      g=read();chart=g['managerChart'];v=g['managerViewport']
      if v[1]<=chart[1] and chart[1]+chart[3]<=v[1]+v[3]:break
      x('mousemove',*center(v),'click',5 if chart[1]+chart[3]>v[1]+v[3] else 4);time.sleep(.22)
     else:raise AssertionError(('chart not visible',read()))
     r=read()['managerChart'];x('mousemove',r[0]+r[2]-18,r[1]+r[3]-7,'click',1);time.sleep(.5)
     if read().get('managerChartScroll',[0])[0]==0:
      x('mousemove',r[0]+r[2]//2,r[1]+r[3]//2,'click','--repeat',4,7);time.sleep(.5)
     wait_pred(lambda:read().get('managerChartScroll',[0])[0]>0,'actual horizontal native chart scroll')
     print('PASS 90-day report chart actual horizontal scroll',flush=True)
     r=read()['managerPeriod'];x('mousemove',*center(r),'click',1);time.sleep(.25);x('key','Escape');time.sleep(.2);x('key','Home')
     wait_pred(lambda:read().get('managerPeriodSelection')==0 and read().get('managerReady') and read().get('managerDailyCount')==7 and read().get('managerPeriodDays')==7,'7 day report period and chart range')
     print('PASS real report period change and chart range',flush=True)
     wait_pred(lambda:any(n=='Exportar CSV' for n,r in read()['buttons']),'export control')
     bclick('Exportar CSV')
     wait_pred(lambda:subprocess.run([xdotool,'search','--onlyvisible','--name','^Salvar relatório$'],env=env,capture_output=True).returncode==0,'save report dialog')
     dlg=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Salvar relatório$'],env=env,text=True).splitlines()[0]
     dest=d/'orbis-relatorio.csv';x('windowfocus',dlg,'key','Return');time.sleep(.7)
     if not dest.exists():subprocess.run(['import','-display',env['DISPLAY'],'-window','root','/tmp/ruby-manager-export-dialog.png'],check=True);x('key','Return')
     wait_pred(lambda:dest.exists(),'native CSV save')
     import csv,io
     data=dest.read_bytes();assert data.startswith(b'\xef\xbb\xbf'),data[:10]
     parsed=list(csv.reader(io.StringIO(data.decode('utf-8-sig')),delimiter=';'))
     assert parsed[0]==['Pessoa','Atribuídas','Concluídas','Em aberto','Em atraso','Concluídas no período (atribuídas)','Concluídas pela pessoa','Tempo total (h)','Tempo em andamento (h)'],parsed
     report=json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action=manager_report&space='+space+'&days=7',headers={'Authorization':'Bearer '+token})))
     assert len(parsed)==len(report['members'])+1,parsed
     assert any(row[0]=="'=Teste seguro" for row in parsed[1:]),parsed
     assert all(len(row)==9 for row in parsed),parsed
     print('PASS native CSV export localized columns, BOM, actual report rows and formula-injection protection',flush=True)
    finally:
     if app.poll() is None:
      app.terminate()
      try:app.wait(timeout=3)
      except subprocess.TimeoutExpired:app.kill();app.wait(timeout=3)
  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
