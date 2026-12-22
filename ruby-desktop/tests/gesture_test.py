import os,json,time,subprocess,pathlib
geo=pathlib.Path(os.environ['DOCK_DEBUG'])
def read():return json.loads(geo.read_text())
def xdo(*args):subprocess.run([os.environ['XDOTOOL'],*map(str,args)],check=True)
def gesture(view,target,side):
 data=read();x,y,w,h=data['nav'][view];sx,sy=x+w//2,y+h//2
 tx,ty,tw,th=data['panels'][target]
 ex,ey={'left':(tx+17,ty+th//2),'right':(tx+tw-17,ty+th//2),'top':(tx+tw//2,ty+15),'bottom':(tx+tw//2,ty+th-15)}[side]
 xdo('mousemove',sx,sy,'mousedown','1');time.sleep(.15)
 for i in range(1,11):xdo('mousemove',sx+(ex-sx)*i//10,sy+(ey-sy)*i//10);time.sleep(.035)
 time.sleep(.2);xdo('mouseup','1');time.sleep(.4)
 return read()
def check(data,views,desc):
 assert set(data['panels'])==set(views),(desc,data)
 print('PASS',desc,data['panels'])
check(gesture('tasks','home','right'),['home','tasks'],'real drag right')
check(gesture('notes','home','top'),['home','tasks','notes'],'real drag above')
check(gesture('calendar','tasks','bottom'),['home','tasks','notes','calendar'],'real drag below')
check(gesture('files','home','left'),['home','tasks','notes','calendar'],'fifth drag refused')
check(gesture('calendar','home','left'),['home','tasks','notes','calendar'],'drag existing panel left')
# resize actual first sash using mouse
data=read();before=data['panels']['home']
# identify outer root splitter and boundary between panes
first=data['tree']['first'];second=data['tree']['second']
def leaf(n):return n['view'] if 'view' in n else leaf(n['first'])
a=data['panels'][leaf(first)]; b=data['panels'][leaf(second)]
if data['tree']['axis']=='x':
 sx=b[0]-3; sy=a[1]+a[3]//2;end=(sx+80,sy)
else:
 sx=a[0]+a[2]//2;sy=b[1]-3;end=(sx,sy+65)
xdo('mousemove',sx,sy,'mousedown','1');time.sleep(.1);xdo('mousemove',*end);time.sleep(.25);xdo('mouseup','1');time.sleep(.5)
after=read()
assert after['tree']['ratio']!=data['tree']['ratio'],(data['tree'],after['tree'])
print('PASS real resize sash',data['tree']['ratio'],after['tree']['ratio'])
print('GUI gesture suite complete')

if os.environ.get('WORKSPACE_GUI_SMOKE')=='1':
 subprocess.run(['import','-display',os.environ['DISPLAY'],'-window','root',os.environ.get('RUBY_GUI_SCREENSHOT','/tmp/ruby-workspace.png')],check=False)
 for view in ['kanban','timeline','chat','files','graph','boards','ai']:
  info=read();x,y,w,h=info['nav'][view];xdo('mousemove',x+w//2,y+h//2,'click','1');time.sleep(.7)
  assert view in read()['panels'],(view,read())
  print('PASS native pane opens',view)

 # Capture four-pane reference layout using actual dock gestures.
 x,y,w,h=read()['nav']['calendar'];xdo('mousemove',x+w//2,y+h//2,'click','1');time.sleep(.5)
 xdo('key','ctrl+0');time.sleep(2)
 check(gesture('timeline','calendar','right'),['calendar','timeline'],'reference timeline right')
 check(gesture('notes','calendar','bottom'),['calendar','timeline','notes'],'reference notes below')
 check(gesture('tasks','timeline','bottom'),['calendar','timeline','notes','tasks'],'reference tasks below')
 time.sleep(1);subprocess.run(['import','-display',os.environ['DISPLAY'],'-window','root','/tmp/ruby-reference-four.png'],check=True)
