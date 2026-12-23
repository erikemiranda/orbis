"""Real native pointer test: detach into another top-level window, dock inside, transfer back."""
import os,tempfile,subprocess,time,pathlib,hashlib,secrets,socket,json,urllib.request
here=pathlib.Path(__file__).resolve().parent;root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])));ruby=os.environ['RUBY_BIN'];xdotool=os.environ['XDOTOOL'];prev=root/'mandelbind-player/web/testing/php-local/local';php=prev/'usr/bin/php8.4';lib=prev/'usr/lib/x86_64-linux-gnu'
flavor=os.environ.get('MULTIWINDOW_FLAVOR','mirandesk'); brand='Orbis' if flavor=='orbis' else 'Mirandesk'; repo='orbis-public' if flavor=='orbis' else 'mirandesk'; title=f'^{brand} · 2[.]0[.]0-preview[.][0-9]+$';display=os.environ.get('MULTIWINDOW_DISPLAY','200')
with tempfile.TemporaryDirectory() as tmp:
 d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/repo/'server/public/api.php').read_bytes());data=d/'data';data.mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
 with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 url=f'http://127.0.0.1:{port}/';server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  for _ in range(60):
   try:urllib.request.urlopen(urllib.request.Request(url+'api.php?action=session',headers={'Authorization':'Bearer '+token}),timeout=1).close();break
   except OSError:time.sleep(.1)
  subprocess.run([ruby,str(here/'api_test.rb'),url,token,flavor],check=True)
  geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':flavor,'DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'DOCK_LIFECYCLE':str(d/'close-request'),'XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/f'ruby-desktop/assets/{flavor}-logo.png')}
  xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','1920x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  try:
   time.sleep(.5)
   with open(f'/tmp/ruby-root-docking-{flavor}.log','wb') as log:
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
     win=subprocess.check_output([xdotool,'search','--onlyvisible','--name',title],env=env,text=True).splitlines()[0]
     x('windowmove',win,0,0,'windowsize',win,1530,1230);time.sleep(1.1)
     def wait_pred(fn,msg):
      for _ in range(90):
       if fn():return
       time.sleep(.15)
      subprocess.run(['import','-display',env['DISPLAY'],'-window','root',f'/tmp/root-docking-{flavor}-failure.png'],check=False);print('DEBUG',read(),flush=True);raise AssertionError(msg)
     def root_pt(side):
      rx,ry,rw,rh=read()['workspaceRect']
      return {'left':(rx+4,ry+rh//2),'right':(rx+rw-5,ry+rh//2),'top':(rx+rw//2,ry+4),'bottom':(rx+rw//2,ry+rh-5)}[side]
     def drop(src,dst,root_hint=False,expect_hint=True):
      x('mousemove',*src,'mousedown',1);time.sleep(.2)
      try:
       for j in range(1,14):x('mousemove',src[0]+(dst[0]-src[0])*j//13,src[1]+(dst[1]-src[1])*j//13);time.sleep(.04)
       time.sleep(.4)
       if expect_hint:
        wait_pred(lambda:bool(read().get('hint')),'preview visible')
        hint=read().get('hintLabel','')
        assert ('ÁREA INTEIRA' in hint)==root_hint,hint
        if root_hint:
         bounds=read()['workspaceRect'];r=read()['hint']
         assert abs(r[2]-bounds[2])<8 or abs(r[3]-bounds[3])<8,(r,bounds)
       else:assert not read().get('hint'),read().get('hint')
      finally:x('mouseup',1)
      time.sleep(1)
     main=read();p=main['panels']['home'];drop(center(main['nav']['tasks']),(p[0]+p[2]-60,p[1]+p[3]//2))
     wait_pred(lambda:read()['tree'].get('axis')=='x' and set(read()['panels'])=={'home','tasks'},'two horizontal panes')
     root_sash=read()['splitters'][-1];home=read()['panels']['home'];xpos=home[0]+home[2]+2
     drag((xpos,root_sash[1]+root_sash[3]//2),(xpos-95,root_sash[1]+root_sash[3]//2))
     current=read()['tree']['ratio'];assert abs(current-.5)>.03,current
     drop(center(read()['nav']['calendar']),root_pt('bottom'),True)
     wait_pred(lambda:read()['tree'].get('axis')=='y' and read()['tree'].get('second')=={'view':'calendar'},'new bottom root span')
     t=read()['tree'];assert t['first']['axis']=='x' and abs(t['first']['ratio']-current)<.03,t
     d3=read();assert abs(d3['panels']['calendar'][2]-d3['workspaceRect'][2])<8,d3['panels']
     print('PASS outer bottom drop spans complete workspace, prior horizontal ratio preserved',flush=True)
     subprocess.run(['import','-display',env['DISPLAY'],'-window','root',f'/tmp/root-docking-{flavor}-three-panels.png'],check=True)
     drop(center(read()['nav']['notes']),root_pt('top'),True)
     wait_pred(lambda:read()['tree'].get('first')=={'view':'notes'} and len(read()['panels'])==4,'outer top root span')
     print('PASS outer top creates full-width pane',flush=True)
     before=read()['tree'];drop(center(read()['nav']['files']),root_pt('left'),expect_hint=False)
     assert read()['tree']==before and 'files' not in read()['panels']
     print('PASS new fifth pane rejected at root perimeter',flush=True)
     p=read()['panels']['tasks'];drop((p[0]+70,p[1]+16),root_pt('left'),True)
     wait_pred(lambda:read()['tree'].get('axis')=='x' and read()['tree'].get('first')=={'view':'tasks'},'existing root move left')
     assert len(read()['panels'])==4
     p=read()['panels']['notes'];drop((p[0]+70,p[1]+16),root_pt('right'),True)
     wait_pred(lambda:read()['tree'].get('axis')=='x' and read()['tree'].get('second')=={'view':'notes'},'existing root move right')
     assert len(read()['panels'])==4
     print('PASS existing pane moves to root left/right at four-pane capacity',flush=True)
     # Calendar remains in an inner branch; target an inner local edge
     # (outside the 24px perimeter strip) to retain local split semantics.
     p=read()['panels']['calendar'];dest=read()['panels']['home'];src=(p[0]+65,p[1]+16);target=(dest[0]+dest[2]//2,dest[1]+min(40,dest[3]//7))
     drop(src,target,False)
     wait_pred(lambda:len(read()['panels'])==4 and read()['tree'].get('second')=={'view':'notes'},'local split inside root remains')
     print('PASS local docking remains available inside root edge',flush=True)
     # Detach calendar then return it to a root edge of the main window.
     p=read()['panels']['calendar'];drag((p[0]+65,p[1]+16),(1760,500))
     wait_pred(lambda:'calendar' not in read()['panels'] and bool(list(d.glob('geometry.json.detached-*.json'))),'detach from nested root')
     kid=next(k for k in d.glob('geometry.json.detached-*.json') if 'calendar' in read(k)['panels'])
     cp=read(kid)['panels']['calendar'];drop((cp[0]+65,cp[1]+16),root_pt('left'),True)
     wait_pred(lambda:read()['tree'].get('first')=={'view':'calendar'} and len(read()['panels'])==4,'external root transfer')
     print('PASS detached calendar transfers back to root left, no duplicate pane',flush=True)
     # Resize root splitter and verify persistence across normal app restart.
     rootrect=read()['splitters'][-1];pan=read()['panels']['calendar'];sash=pan[0]+pan[2]+2
     prior=read()['tree']['ratio'];drag((sash,rootrect[1]+rootrect[3]//2),(sash-75,rootrect[1]+rootrect[3]//2))
     wait_pred(lambda:abs(read()['tree']['ratio']-prior)>.025,'root sash resize')
     saved=read()['tree'];time.sleep(.8)
     for _ in range(12):
      (d/'close-request').write_text('root')
      try:app.wait(timeout=1);break
      except subprocess.TimeoutExpired:pass
     assert app.poll()==0,('close failed',app.poll())
     geo.unlink(missing_ok=True);app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
     wait_pred(lambda:geo.exists() and len(read()['panels'])==4,'restore root layout after relaunch')
     actual=read()['tree'];assert actual['first']==saved['first'] and actual['second']==saved['second'] and abs(actual['ratio']-saved['ratio'])<.03,(saved,actual)
     print('PASS root split tree and resized sash ratio persist after restart',flush=True)
    finally:
     if app.poll() is None:app.terminate();app.wait()

  finally:xvfb.terminate();xvfb.wait()
 finally:server.terminate();server.wait()
