import os,sys,time,pathlib,json,subprocess,urllib.request
geo=pathlib.Path(os.environ['DOCK_DEBUG'])
def get(action):
 return json.load(urllib.request.urlopen(urllib.request.Request(os.environ['TEST_API']+'api.php?'+action,headers={'Authorization':'Bearer '+os.environ['TEST_TOKEN']})))
def read():return json.loads(geo.read_text())
def xdo(*args):subprocess.run([os.environ['XDOTOOL'],*map(str,args)],check=True)
session=get('action=session');space=session['spaces'][0]['id'];card=next(t for t in get('action=state&space='+space)['tasks'] if t['title']=='Organizar materiais')
for i in range(30):
 info=read()
 if 'cards' in info and card['id'] in info['cards']:break
 time.sleep(.2)
time.sleep(1)
info=read();print(info['panels'],info['cards'][card['id']],info['columns']['doing'],flush=True)
subprocess.run(['import','-display',os.environ['DISPLAY'],'-window','root','/tmp/ruby-kanban-single.png'],check=True)
sx,sy,sw,sh=info['cards'][card['id']];tx,ty,tw,th=info['columns']['doing']
sx+=sw//2;sy+=sh//2;ex=tx+tw//2;ey=ty+th//2
xdo('mousemove',sx,sy,'mousedown','1');time.sleep(.2)
for i in range(1,12):xdo('mousemove',sx+(ex-sx)*i//11,sy+(ey-sy)*i//11);time.sleep(.04)
xdo('mouseup','1');time.sleep(1.5)
assert next(t for t in get('action=state&space='+space)['tasks'] if t['id']==card['id'])['status']=='doing','native card did not persist'
print('PASS actual Kanban drag changes server status')
