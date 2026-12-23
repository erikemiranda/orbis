"""Real native pointer + PHP API regression: three simultaneously open Chat windows."""
import json, os, pathlib, secrets, socket, subprocess, tempfile, time, urllib.request, urllib.error
here=pathlib.Path(__file__).resolve().parent
root=pathlib.Path(os.environ.get('ORBIS_TEST_ROOT',str(here.parents[1])))
ruby=os.environ['RUBY_BIN']; xdotool=os.environ['XDOTOOL']; php_root=root/'mandelbind-player/web/testing/php-local/local'
php=php_root/'usr/bin/php8.4'; lib=php_root/'usr/lib/x86_64-linux-gnu'
display=os.environ.get('DUPLICATE_CHAT_DISPLAY','173')
def wait(fn,msg,steps=60):
    for _ in range(steps):
        try:
            if fn():return
        except (FileNotFoundError,KeyError,json.JSONDecodeError,StopIteration):pass
        time.sleep(.15)
    raise AssertionError(msg)
with tempfile.TemporaryDirectory() as tmp:
    d=pathlib.Path(tmp);public=d/'public';public.mkdir();(public/'api.php').write_bytes((root/'orbis-public/server/public/api.php').read_bytes());(d/'data').mkdir()
    token=secrets.token_urlsafe(32);import hashlib
    cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data'];")
    with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
    url=f'http://127.0.0.1:{port}/'
    server=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(public)],env={**os.environ,'ORBIS_CONFIG':str(cfg),'LD_LIBRARY_PATH':str(lib)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
        def request(action,space='',body=None,code=token):
            data=None if body is None else json.dumps(body).encode()
            return json.load(urllib.request.urlopen(urllib.request.Request(url+'api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+code,'Content-Type':'application/json'},data=data)))
        for _ in range(60):
            try:request('session');break
            except OSError:time.sleep(.1)
        subprocess.run([ruby,str(here/'api_test.rb'),url,token,'orbis'],check=True)
        sp=request('session')['spaces'][0]['id']; room_a=secrets.token_hex(16);room_b=secrets.token_hex(16)
        channels=[{'id':'general','title':'Geral','restricted':False,'memberIds':[]},{'id':room_a,'title':'Diretoria','restricted':True,'memberIds':[]},{'id':room_b,'title':'Produção','restricted':True,'memberIds':[]}]
        request('chat_channels',sp,{'channels':channels})
        for i in range(18):request('mutate',sp,{'entity':'message','op':'upsert','item':{'text':f'Sequential history message {i}','channelId':room_a}})
        reader=request('space_token',body={'spaceId':sp,'label':'Leitor','role':'read'})['token']
        geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','GTK_THEME':'Adwaita:dark','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':'orbis','DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'DOCK_LIFECYCLE':str(d/'close-request'),'DOCK_TRACE':'1','XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
        xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','2600x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        try:
            time.sleep(.6)
            cmd=d/'modal-command';results=d/'launch-results';tamper=d/'tamper';env.update(MODAL_COMMAND=str(cmd),LAUNCH_RESULTS=str(results),TAMPER_MARKER=str(tamper),TMPDIR=str(d))
            app=subprocess.Popen([ruby,str(here/'update_launch_fixture.rb')],env=env,stdout=open('/tmp/update-launch-fixture-stdout','wb'),stderr=open('/tmp/update-launch-fixture-stderr','wb'))
            try:
                def read():return json.loads(geo.read_text())
                def x(*a):subprocess.run([xdotool,*map(str,a)],env=env,check=True)
                def windows(title):
                    r=subprocess.run([xdotool,'search','--onlyvisible','--name',title],env=env,text=True,capture_output=True)
                    return r.stdout.strip().splitlines()
                def click(r):x('mousemove',r[0]+r[2]//2,r[1]+r[3]//2,'click',1);time.sleep(.25)
                def button(n):return next(r for k,r in read()['buttons'] if k==n)
                wait(lambda:geo.exists() and read().get('revision',-1)>=0,'startup')
                cmd.touch();wait(lambda:bool(windows('^Orbis$')) and any(k=='Confirmar' for k,r in read().get('buttons',[])),'verified confirmation')
                click(button('Confirmar'))
                wait(lambda:results.exists() and 'launch ' in results.read_text(),'launch failure injected')
                wait(lambda:bool(windows('^Orbis$')) and any(k=='Confirmar' for k,r in read().get('buttons',[])),'fallback manual folder prompt')
                click(button('Confirmar'));wait(lambda:'folder ' in results.read_text(),'folder fallback')
                wait(lambda:not windows('^Orbis$'),'fallback closed')
                assert app.poll() is None
                assert len(list(d.glob('Orbis-9.9.9-*-Setup.exe')))==1
                click(read()['nav']['tasks']);wait(lambda:'tasks' in read()['panels'],'app usable after launch error')
                print('PASS launch EINVAL is caught; app remains usable, verified file intact, explicit folder fallback',flush=True)
                tamper.touch();cmd.touch();wait(lambda:bool(windows('^Orbis$')) and any(k=='Confirmar' for k,r in read().get('buttons',[])),'second verified confirmation')
                click(button('Confirmar'));time.sleep(1.5)
                assert results.read_text().count('launch ')==1
                assert app.poll() is None
                if windows('^Orbis$'):x('windowfocus',windows('^Orbis$')[0],'key','Return')
                print('PASS post-download file tamper rejected; no launch attempted; app remains alive',flush=True)
            finally:
                app.terminate();app.wait()
        finally:xvfb.terminate();xvfb.wait()
    finally:server.terminate();server.wait()
