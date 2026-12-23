from pathlib import Path
from playwright.sync_api import sync_playwright
import os, json, mimetypes, time, io
from PIL import Image
root=Path(__file__).resolve().parents[2]
assets=Path(os.environ.get('ORBIS_LOCAL_UI_ASSETS',str(root/'android/assets/local-ui'))).resolve()
chromium=os.environ.get('CHROMIUM',str(Path('mandelbind-player/web/testing/chromium-local/local/usr/lib/chromium/chromium-headless-shell').resolve()))
evidence=Path(os.environ.get('ORBIS_MOTION_EVIDENCE','/tmp/orbis-dock-motion-evidence'));evidence.mkdir(parents=True,exist_ok=True)
frames=[]
def capture(page,save=None):
 png=page.screenshot(animations='allow')
 if save:(evidence/save).write_bytes(png)
 im=Image.open(io.BytesIO(png)).convert('RGB');im.thumbnail((930,620));frames.append(im.copy())
with sync_playwright() as pw:
 browser=pw.chromium.launch(executable_path=chromium,headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
 def local(portrait=False,reduced=False):
  ctx=browser.new_context(viewport={'width':390 if portrait else 1360,'height':780 if portrait else 850},is_mobile=portrait,has_touch=portrait,reduced_motion='reduce' if reduced else 'no-preference')
  page=ctx.new_page();page.set_default_timeout(6000);errs=[];net=[];page.on('pageerror',lambda e:errs.append(str(e)))
  def handler(r):
   f=assets/r.request.url.split('/')[-1].split('?')[0]
   if not r.request.url.startswith('https://orbis-local.invalid/') or not f.is_file():net.append(r.request.url);r.abort();return
   mime='text/javascript' if f.suffix in ['.js','.mjs'] else mimetypes.guess_type(str(f))[0] or 'application/octet-stream';r.fulfill(path=f,content_type=mime)
  ctx.route('**/*',handler)
  page.add_init_script("""window.OrbisLocalNative={readCatalog:()=>localStorage.getItem('test-catalog')||'',readLegacy:()=>JSON.stringify({schema:1,profile:{id:'a123456789abcdef1234',name:'Synthetic designer',avatar:'initials'},projects:[]}),commitCatalog:(expected,json)=>{let old=JSON.parse(localStorage.getItem('test-catalog')||'null');if((old?.revision??-1)!==expected)return false;localStorage.setItem('test-catalog',json);return true},openBrowser:()=>true,connectComputer:()=>{},checkUpdate:()=>{},closeLocal:()=>{},getAppLocale:()=> 'en'}""")
  page.goto('https://orbis-local.invalid/index.html');page.locator('#app').wait_for(state='visible');page.wait_for_timeout(500)
  if page.get_by_role('button',name='Skip tour').is_visible():page.get_by_role('button',name='Skip tour').click()
  return ctx,page,errs,net
 def point(rect,x,y):return (rect['x']+x*rect['width'],rect['y']+y*rect['height'])
 def dragstart(page,view):
  rect=page.locator('#nav [data-view="'+view+'"]').bounding_box();sx,sy=point(rect,.4,.5)
  page.mouse.move(sx,sy);page.mouse.down();page.mouse.move(sx+14,sy,steps=3)
 def move(page,x,y):
  page.mouse.move(x,y,steps=4);page.mouse.move(x+1,y);page.mouse.move(x,y)
 def overlay(page):return page.locator('.dock-motion-overlay')
 def surface(page):return page.locator('.dock-motion-surface')
 def samples(page,key):
  return page.evaluate("k=>{let n=document.querySelector(k);return n?{count:n.getAnimations().length,rect:n.getBoundingClientRect().toJSON(),style:getComputedStyle(n).transform}:null}",key)
 ctx,p,errs,net=local()
 r=p.locator('.dock-panel[data-view=home]').bounding_box();dragstart(p,'notes');move(p,*point(r,.16,.5));overlay(p).wait_for()
 assert overlay(p).get_attribute('data-side')=='left'
 p.wait_for_timeout(130);capture(p,'target-left.png')
 current=surface(p).bounding_box();move(p,*point(r,.84,.5));assert overlay(p).get_attribute('data-side')=='right'
 a=samples(p,'.dock-motion-surface');assert a['count']>0,a
 for _ in range(4):capture(p);p.wait_for_timeout(16)
 p.wait_for_timeout(120);b=surface(p).bounding_box();assert b['x']>current['x']+r['width']*.35,(current,b)
 capture(p,'target-right.png')
 p.mouse.up()
 assert p.locator('.dock-panel').count()==2,'tree commit not immediate'
 anim=samples(p,'.dock-panel[data-view=notes]');assert anim['count']>0,anim
 for _ in range(5):capture(p);p.wait_for_timeout(16)
 p.wait_for_timeout(250)
 assert samples(p,'.dock-panel[data-view=notes]')['style']=='none';assert not overlay(p).count()
 capture(p,'settle-final.png')
 print('PASS desktop physical pointer target interpolation and immediate docking; elastic transform settles',flush=True)
 # Continuous identical target events are a no-op, not repeated DOM writes or animation restarts.
 p.evaluate("""()=>{const dt=new DataTransfer(),src=document.querySelector('#nav [data-view=tasks]');src.dispatchEvent(new DragEvent('dragstart',{dataTransfer:dt,bubbles:true}));window.__dockTestDT=dt}""")
 rect=p.locator('.dock-panel[data-view=home]').bounding_box();x,y=point(rect,.5,.14)
 p.evaluate("""([x,y])=>document.querySelector('#page').dispatchEvent(new DragEvent('dragover',{dataTransfer:window.__dockTestDT,clientX:x,clientY:y,bubbles:true,cancelable:true}))""",[x,y]);overlay(p).wait_for();p.wait_for_timeout(140)
 muts=p.evaluate("""([x,y])=>{let n=document.querySelector('.dock-motion-overlay'),records=0,o=new MutationObserver(r=>records+=r.length);o.observe(n,{attributes:true,childList:true,subtree:true});const dest=document.querySelector('#page');for(let i=0;i<100;i++)dest.dispatchEvent(new DragEvent('dragover',{dataTransfer:window.__dockTestDT,clientX:x,clientY:y,bubbles:true,cancelable:true}));records+=o.takeRecords().length;o.disconnect();return records}""",[x,y])
 assert muts==0,muts
 # Retarget, exit and reenter during fade; only a single hint exists, cancellation no dock commit.
 p.evaluate("""()=>document.body.dispatchEvent(new DragEvent('dragover',{dataTransfer:window.__dockTestDT,clientX:2,clientY:2,bubbles:true,cancelable:true}))""")
 p.evaluate("""([x,y])=>document.querySelector('#page').dispatchEvent(new DragEvent('dragover',{dataTransfer:window.__dockTestDT,clientX:x,clientY:y,bubbles:true,cancelable:true}))""",[x,y])
 assert overlay(p).count()==1;p.keyboard.press('Escape');p.wait_for_timeout(150);assert overlay(p).count()==0 and p.locator('.dock-panel').count()==2
 print('PASS unchanged target no DOM writes (100 moves), rapid fade/reentry and Escape no stale overlay or tree changes',flush=True)
 divider=p.locator('.dock-divider').first.bounding_box();old=p.locator('.dock-panel[data-view=home]').bounding_box()['width']
 p.mouse.move(*point(divider,.5,.5));p.mouse.down();p.mouse.move(divider['x']+90,divider['y']+divider['height']/2,steps=10);p.mouse.up()
 assert p.locator('.dock-panel[data-view=home]').bounding_box()['width']>old+50
 p.reload();p.locator('.dock-panel[data-view=notes]').wait_for();assert p.locator('.dock-panel').count()==2
 assert not errs,errs;assert not net,net;ctx.close()
 print('PASS divider resize and saved docking state across reload',flush=True)
 # Reduced motion respects OS preference and skips both animations.
 ctx,p,errs,net=local(reduced=True)
 r=p.locator('.dock-panel[data-view=home]').bounding_box();dragstart(p,'notes');move(p,*point(r,.83,.5));overlay(p).wait_for();assert samples(p,'.dock-motion-surface')['count']==0
 p.mouse.up();assert p.locator('.dock-panel').count()==2;assert samples(p,'.dock-panel[data-view=notes]')['count']==0
 assert not overlay(p).count();assert not errs,errs;ctx.close()
 print('PASS reduced motion: hint snaps, immediate drop, no settle',flush=True)
 # Actual Android-style pointer capture and touch gesture via CDP.
 ctx,p,errs,net=local(portrait=True)
 p.locator('#menu').click();p.wait_for_timeout(250);nav=p.locator('#nav [data-view=notes]').bounding_box();r=p.locator('.dock-panel[data-view=home]').bounding_box()
 tx,ty=point(nav,.5,.5);dx,dy=point(r,.84,.55);cdp=ctx.new_cdp_session(p)
 def touch(kind,x=None,y=None):cdp.send('Input.dispatchTouchEvent',{'type':kind,'touchPoints':[] if x is None else [{'x':x,'y':y,'id':1,'radiusX':2,'radiusY':2}]})
 p.evaluate("""()=>{window.__touchEvents=[];for(let ev of ['pointerdown','pointermove','pointerup','pointercancel','lostpointercapture','dragstart','dragend'])document.addEventListener(ev,e=>window.__touchEvents.push({ev,x:e.clientX,y:e.clientY,type:e.pointerType,v:e.target.closest?.('[data-view]')?.dataset.view,docking:document.documentElement.classList.contains('docking')}),true)}""");p.screenshot(path=str(evidence/'android-drawer-test.png'));print('touch rects',nav,r,tx,ty,dx,dy,flush=True);touch('touchStart',tx,ty);p.wait_for_timeout(285)
 for k in range(1,7):touch('touchMove',tx+(dx-tx)*k/6,ty+(dy-ty)*k/6);p.wait_for_timeout(20)
 print('touch trace',p.evaluate('window.__touchEvents'),flush=True);overlay(p).wait_for();assert overlay(p).count()==1
 capture(p,'android-touch-target.png')
 touch('touchEnd');assert p.locator('.dock-panel').count()==2
 p.wait_for_timeout(240);assert overlay(p).count()==0 and samples(p,'.dock-panel[data-view=notes]')['style']=='none'
 p.screenshot(path=str(evidence/'android-touch-settle.png'))
 # Cancel in mid-touch, then move/release again. The cancelled gesture must not
 # recreate an indicator or mutate the dock even if a pointer capture survives.
 p.locator('#menu').click();p.wait_for_timeout(250)
 nav=p.locator('#nav [data-view=tasks]').bounding_box();r=p.locator('#page').bounding_box()
 tx,ty=point(nav,.5,.5);dx,dy=point(r,.92,.55)
 touch('touchStart',tx,ty);p.wait_for_timeout(280)
 for k in range(1,5):touch('touchMove',tx+(dx-tx)*k/4,ty+(dy-ty)*k/4);p.wait_for_timeout(20)
 overlay(p).wait_for();p.keyboard.press('Escape')
 touch('touchMove',dx-20,dy+20);touch('touchEnd');p.wait_for_timeout(150)
 assert not overlay(p).count() and p.locator('.dock-panel').count()==2
 print('PASS cancelled touch gesture cannot recreate hint or drop on later release',flush=True)
 assert not errs,errs;assert not net,net;ctx.close()
 print('PASS Android portrait long-press drag, actual touch pointer capture, immediate panel commit and no stale hint',flush=True)
 browser.close()
if frames:
 # Desktop sequence only; mixed portrait frame omitted so GIF dimensions stay constant.
 w,h=frames[0].size;frames=[f for f in frames if f.size==(w,h)]
 frames[0].save(evidence/'dock-motion-internal.gif',save_all=True,append_images=frames[1:],duration=65,loop=0,optimize=True)
 print('Internal GIF',evidence/'dock-motion-internal.gif','frames',len(frames))
