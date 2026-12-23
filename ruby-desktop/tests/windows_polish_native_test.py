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
        geo=d/'geometry.json';env={**os.environ,'DISPLAY':'127.0.0.1:'+display,'GDK_BACKEND':'x11','TEST_API':url,'TEST_TOKEN':token,'TEST_FLAVOR':'orbis','DOCK_PREF':str(d/'dock.json'),'DOCK_DEBUG':str(geo),'DOCK_LIFECYCLE':str(d/'close-request'),'DOCK_TRACE':'1','XDG_CACHE_HOME':'/tmp/ruby-fontcache','FONTCONFIG_FILE':'/tmp/ruby-font.conf','WORKSPACE_LOGO':str(root/'ruby-desktop/assets/orbis-logo.png')}
        xvfb=subprocess.Popen([os.environ['RUBY_NATIVE']+'/debian/usr/bin/Xvfb',':'+display,'-screen','0','2600x1440x24','-listen','tcp','-nolisten','unix','-nolisten','local','-ac','-noreset'],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        try:
            time.sleep(.6)
            app=subprocess.Popen([ruby,str(here/'real_workspace_fixture.rb')],env=env,stdout=open('/tmp/orbis-polish-native-stdout','wb'),stderr=open('/tmp/orbis-polish-native-stderr','wb'))
            try:
                def read():return json.loads(geo.read_text())
                def x(*a):subprocess.run([xdotool,*map(str,a)],env=env,check=True)
                def click(r):x('mousemove',r[0]+r[2]//2,r[1]+r[3]//2,'click',1);time.sleep(.3)
                def button(n):return next(r for k,r in read()['buttons'] if k==n)
                def screenshot(name):
                    time.sleep(.35)
                    subprocess.run(['/usr/bin/import','-window','root','/tmp/'+name+'.png'],env=env,check=True)
                wait(lambda:geo.exists() and read().get('revision',-1)>=0,'startup')
                print('NATIVE INITIAL',read().get('nativeAppearance'),flush=True)
                wait(lambda:read().get('nativeAppearance',{}).get('requested')=='light','native Light theme requested')
                print('PASS native theme is LIGHT initially',read()['nativeAppearance'],flush=True)
                click(read()['settingsButton']);wait(lambda:'settingsCategories' in read(),'settings')
                assert 'Tema automático' not in read()['settingsCategories']
                click(read()['settingsCategories']['Aparência']);wait(lambda:'enabled' in read().get('autoThemeControls',{}),'integrated appearance scheduler')
                screenshot('orbis-polish-appearance-light')
                click(read()['autoThemeControls']['enabled']);wait(lambda:(d/'auto-theme.json').exists() and json.loads((d/'auto-theme.json').read_text())['enabled'],'auto toggle')
                wait(lambda:'dayStart' in read()['autoThemeControls'],'day start input visible')
                def enter(key,value):
                    click(read()['autoThemeControls'][key]);x('key','ctrl+a');x('type',value);time.sleep(.35)
                enter('dayStart','23:59');enter('nightStart','00:00')
                wait(lambda:read().get('appearance',{}).get('theme')=='Grafite','effective night theme')
                assert read()['manualAppearance']['theme']=='Claro'
                assert read()['nativeAppearance']['requested']=='dark'
                screenshot('orbis-polish-appearance-dark')
                click(read()['autoThemeControls']['enabled']);wait(lambda:read()['appearance']['theme']=='Claro','manual light restored')
                assert read()['nativeAppearance']['requested']=='light'
                assert not json.loads((d/'auto-theme.json').read_text())['enabled']
                assert read()['manualAppearance']['theme']=='Claro'
                print('PASS Appearance native checkbox, day/night time inputs, dark effective, OFF restores manual and native Light',flush=True)
                # Scroll appearance content via actual wheel. Debug viewport is native screen rectangle.
                before=read()['settingsScroll'][1];view=read()['settingsViewport'];x('mousemove',view[0]+view[2]-30,view[1]+view[3]//2,'click','--repeat','5','5');time.sleep(.45)
                wait(lambda:read()['settingsScroll'][1]>before,'actual wheel scrolled');screenshot('orbis-polish-appearance-scroll');print('PASS settings wheel changed native scroll position',read()['settingsScroll'],flush=True)
                bar=read()['settingsScrollBar'];pos=read()['settingsScroll'][1];view=read()['settingsViewport']
                print('SCROLLBAR GEOMETRY',bar,view,flush=True)
                y=view[1]+int((bar['pos']+bar['thumb']/2)*view[3]/max(1,bar['range']))
                x('mousemove',view[0]+view[2]-4,y);time.sleep(.25)
                x('mousedown',1,'mousemove',view[0]+view[2]-4,min(view[1]+view[3]-15,y+140));time.sleep(.2);x('mouseup',1);time.sleep(.3)
                wait(lambda:read()['settingsScroll'][1]>pos,'native scrollbar thumb drag');print('PASS native thumb drag changed scroll position',read()['settingsScroll'],flush=True)
                x('key','Escape');time.sleep(.45)
                for theme,mode in [('Grafite','dark'),('Papel','light'),('Noite azul','dark'),('Claro','light')]:
                    (d/'close-request').write_text('appearance:'+theme)
                    wait(lambda:read().get('appearance',{}).get('theme')==theme and read().get('nativeAppearance',{}).get('requested')==mode,'theme '+theme)
                    print('PASS',theme,mode,flush=True)
                for locale,index in [('fr',2),('es',3),('pt',1),('en',0)]:
                    click(read()['settingsButton']);time.sleep(.5);wait(lambda:'Idioma' in read().get('settingsCategories',{}),'settings language')
                    click(read()['settingsCategories']['Idioma']);time.sleep(.35);click(button('Escolher idioma'));wait(lambda:'locale' in read().get('formFields',{}),'language picker')
                    click(read()['formFields']['locale']);x('key','Home',*(['Down']*index),'Return');click(button('Salvar'));wait(lambda:read()['locale']==locale,'locale '+locale)
                    print('PASS locale',locale,flush=True)
            finally:
                app.terminate();app.wait()
        finally:xvfb.terminate();xvfb.wait()
    finally:server.terminate();server.wait()
