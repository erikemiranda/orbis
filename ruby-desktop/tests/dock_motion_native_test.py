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
            app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=open('/tmp/dock-motion-native-stdout','wb'),stderr=open('/tmp/dock-motion-native-stderr','wb'))
            try:
                def read():return json.loads(geo.read_text())
                def x(*a):subprocess.run([xdotool,*map(str,a)],env=env,check=True)
                def center(r):return r[0]+r[2]//2,r[1]+r[3]//2
                def move(p):x('mousemove',*p)
                def screenshot(name):subprocess.run(['/usr/bin/import','-window','root',str(here.parents[1]/(name+'.png'))],env=env,check=True)
                wait(lambda:geo.exists() and read().get('revision',-1)>=0,'startup')
                win=subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Orbis · '],env=env,text=True).splitlines()[0]
                x('windowfocus',win)
                p=read()['panels']['home'];left=(p[0]+20,p[1]+p[3]//2);right=(p[0]+p[2]-20,p[1]+p[3]//2);top=(p[0]+p[2]//2,p[1]+30)
                src=center(read()['nav']['tasks']);move(src);x('mousedown',1);time.sleep(.1)
                move(right);wait(lambda:'hint' in read(),'first hint')
                wait(lambda:read().get('hintVisual')==read()['hint'],'first settles')
                original=read()['hintObject'];rightrect=read()['hint'];screenshot('dock-motion-right')
                move(left);wait(lambda:read().get('hint')!=rightrect,'target changed immediately')
                assert read()['hintObject']==original
                wait(lambda:read().get('hintVisual')==read()['hint'],'left settles')
                screenshot('dock-motion-left')
                for dest in [right,top,left,right,top,left]:
                    move(dest);time.sleep(.025)
                wait(lambda:read().get('hintVisual')==read().get('hint') and read().get('hintObject')==original,'rapid retarget settle')
                x('windowfocus',win,'keydown','Escape');time.sleep(.15);x('keyup','Escape');wait(lambda:'hint' not in read(),'Escape hides');x('mouseup',1)
                assert set(read()['panels'])=={'home'}
                print('PASS target reuse, rapid retarget, Escape cancel/focus retained',flush=True)
                # New gesture and immediate release commits logical target without waiting for transition.
                move(src);x('mousedown',1);time.sleep(.08);move(right);x('mouseup',1)
                wait(lambda:set(read()['panels'])=={'home','tasks'},'immediate logical drop')
                assert 'hint' not in read()
                print('PASS immediate drop commits independently of animation',flush=True)
                screenshot('dock-motion-docked')
            finally:
                app.terminate();app.wait()
        finally:xvfb.terminate();xvfb.wait()
    finally:server.terminate();server.wait()
