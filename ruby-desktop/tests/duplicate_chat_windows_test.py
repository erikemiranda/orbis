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
        except (FileNotFoundError,KeyError,json.JSONDecodeError):pass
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
            with open('/tmp/ruby-duplicate-chat-gui.log','wb') as log:
                app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
                try:
                    def x(*args):subprocess.run([xdotool,*map(str,args)],env=env,check=True)
                    def ids():return set(subprocess.check_output([xdotool,'search','--onlyvisible','--name','^Orbis · 2[.]0[.]0-preview[.][0-9]+$'],env=env,text=True).splitlines())
                    def read(path=geo):return json.loads(path.read_text())
                    def center(r):return (r[0]+r[2]//2,r[1]+r[3]//2)
                    def click(rect):x('mousemove',*center(rect),'click',1);time.sleep(.25)
                    def kids():return sorted(d.glob('geometry.json.detached-*.json'))
                    def button(path,label):return next(r for n,r in read(path)['buttons'] if n==label)
                    wait(lambda:geo.exists() and read().get('revision',-1)>=0,'app startup')
                    win=next(iter(ids()));x('windowmove',win,0,0,'windowsize',win,850,900);time.sleep(.6)
                    click(read()['nav']['chat']);wait(lambda:read().get('chatRoom')=='general','root Chat')
                    paths=[geo];wins=[win]
                    for i in range(2):
                        previous=ids();old=set(kids());x('windowfocus',win);x('mousemove',*center(read()['nav']['chat']),'click',3);time.sleep(.4);x('key','Home','Return')
                        wait(lambda:len(kids())==i+1,'new independent Chat frame created')
                        child=next(iter(set(kids())-old));paths.append(child)
                        wait(lambda:len(ids()-previous)==1,'new native window')
                        wid=next(iter(ids()-previous));wins.append(wid)
                        x('windowmove',wid,(i+1)*855,0,'windowsize',wid,850,900);time.sleep(.6)
                        wait(lambda:read(child).get('chatRoom')=='general','fresh general room')
                    assert all(read(p)['panels'].keys()=={'chat'} for p in paths),[(p,read(p)['panels']) for p in paths]
                    for p,room in zip(paths,['general',room_a,room_b]):
                        if room!='general':click(read(p)['chatRooms'][room]);wait(lambda:read(p).get('chatRoom')==room,'room selection')
                    assert [read(p)['chatRoom'] for p in paths]==['general',room_a,room_b]
                    print('PASS three real Chat windows with three independently chosen rooms',flush=True)
                    texts=['Geral independent draft','Diretoria independent draft','Producao independent draft']
                    for p,w,body in zip(paths,wins,texts):
                        x('windowfocus',w);click(read(p)['chatInput']);x('type','--clearmodifiers',body);time.sleep(.25)
                    # Force all three frames to receive fresh state before sending.
                    request('mutate',sp,{'entity':'message','op':'upsert','item':{'text':'incoming from host','channelId':'general'}})
                    time.sleep(5)
                    for p,w in zip(paths,wins):
                        x('windowfocus',w);click(button(p,'Enviar ↗'));time.sleep(.7)
                    state=request('state',sp)
                    assert {m['text']:m['channelId'] for m in state['messages'] if m['text'] in texts}==dict(zip(texts,['general',room_a,room_b])),state
                    print('PASS all three drafts survive refresh; actual sends target exactly the selected room',flush=True)
                    member=request('state',sp,code=reader)
                    assert not any(m.get('channelId') in (room_a,room_b) for m in member['messages']),member
                    assert not any(c['id'] in (room_a,room_b) for c in member['chatChannels']),member
                    print('PASS private channels and messages remain invisible to unrelated read token',flush=True)
                    p=paths[1];x('windowfocus',wins[1]);x('mousemove',*center(read(p)['chatHistory']),'click','--repeat',10,4);time.sleep(.7)
                    wait(lambda:not read(p)['chatScroll']['bottom'],'history scroll up')
                    other_scroll=read(paths[0])['chatScroll']
                    request('mutate',sp,{'entity':'message','op':'upsert','item':{'text':'more room history','channelId':room_a}})
                    time.sleep(5)
                    assert not read(p)['chatScroll']['bottom'],read(p)
                    assert read(paths[0])['chatScroll']==other_scroll
                    print('PASS reading position survives polling and does not bleed into another instance',flush=True)
                    # Closing the main frame keeps active detached layouts. Room
                    # IDs are persisted, not unsent bodies or access tokens.
                    for _ in range(20):
                        (d/'close-request').write_text('root')
                        try:app.wait(timeout=1);break
                        except subprocess.TimeoutExpired:pass
                    assert app.poll()==0,'main close'
                    metadata=[read(d/p.name.removeprefix('geometry.json.')) for p in paths[1:]]
                    assert set(v['chat_rooms'][sp] for v in metadata)=={room_a,room_b}
                    for p in paths:p.unlink(missing_ok=True)
                    app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=log,stderr=log)
                    wait(lambda:all(p.exists() and read(p).get('chatRoom')==room for p,room in zip(paths,['general',room_a,room_b])),'restored instances and rooms',100)
                    print('PASS all three instances and room selections restore after restart',flush=True)
                finally:
                    if app.poll() is None:app.terminate();app.wait()
        finally:xvfb.terminate();xvfb.wait()
    finally:server.terminate();server.wait()
