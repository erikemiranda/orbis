#!/usr/bin/env python3
"""Real HTTP integration tests against a private isolated PHP fixture.
No network provider requests, no real documents, no spending."""
import concurrent.futures, hashlib, http.client, io, json, os, secrets, signal, socket, subprocess, tempfile, time, urllib.parse, uuid
from pathlib import Path
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]; PHP=os.environ.get('PHP','php')
OWNER=secrets.token_urlsafe(36); CHECK=0
def expect(value,label):
 global CHECK
 assert value,label
 CHECK+=1; print('PASS '+label,flush=True)

def free_port():
 with socket.socket() as s:s.bind(('127.0.0.1',0));return s.getsockname()[1]

def req(port,action,method='GET',body=None,token=OWNER,params=None,headers=None,path=None):
 h=dict(headers or {})
 if token is not None:h['Authorization']='Bearer '+token
 if isinstance(body,(dict,list)):body=json.dumps(body,ensure_ascii=False).encode();h['Content-Type']='application/json'
 q=urllib.parse.urlencode({'action':action,**(params or {})})
 c=http.client.HTTPConnection('127.0.0.1',port,timeout=30)
 c.request(method,path or '/api.php?'+q,body=body,headers=h);r=c.getresponse();data=r.read();out=(r.status,{k.lower():v for k,v in r.getheaders()},data);c.close();return out

def post(port,action,body,token=OWNER,space=None,params=None):
 return req(port,action,'POST',body,token,({**(params or {}),**({'space':space} if space else {})}))
def ok(response,status=None):
 assert response[0] in (200,201,202) and (status is None or response[0]==status),response
 return json.loads(response[2])
def get(port,action,token=OWNER,space=None,params=None):return req(port,action,token=token,params={**(params or {}),**({'space':space}if space else{})})
def mutate(port,sid,entity,item,op='upsert',token=OWNER):return post(port,'mutate',{'entity':entity,'op':op,'item':item},token,sid)
def sha(data):return hashlib.sha256(data).hexdigest()
def start(port,sid,data,name,mime,chunk=333,folder='',token=OWNER,hash_override=None):
 return post(port,'upload_start',{'filename':name,'mime':mime,'bytes':len(data),'chunkSize':chunk,'totalChunks':(len(data)+chunk-1)//chunk,'sha256':hash_override or sha(data),'folderId':folder},token,sid)
def part(port,sid,uid,n,data,token=OWNER,hash_override=None):
 return req(port,'upload_chunk','POST',data,token,{'space':sid,'uploadId':uid,'index':str(n)},{'Content-Type':'application/octet-stream','X-Content-SHA256':hash_override or sha(data)})
def finish(port,sid,uid,token=OWNER):return post(port,'upload_finish',{'uploadId':uid},token,sid)
def load(port,sid,data,name,mime,chunk=333,folder='',token=OWNER):
 s=ok(start(port,sid,data,name,mime,chunk,folder,token));uid=s['uploadId'];received=set(s['received'])
 for i in range((len(data)+chunk-1)//chunk):
  if i not in received:ok(part(port,sid,uid,i,data[i*chunk:(i+1)*chunk],token))
 return ok(finish(port,sid,uid,token))['file']

def main():
 (ROOT/'testing').mkdir(exist_ok=True)
 with tempfile.TemporaryDirectory(prefix='integration-',dir=ROOT/'testing')as tmp:
  d=Path(tmp);data=d/'private-data';data.mkdir(mode=0o700);cfg=d/'config.php'
  def config(provider=False,dircode="__DIR__.'/private-data'"):
   cfg.write_text("<?php return ['token_sha256'=>'"+sha(OWNER.encode())+"','data_dir'=>"+dircode+",'quota_bytes'=>150000,'alert_bytes'=>30000"+(",'allowed_provider'=>'openai'"if provider else"")+"];")
  config()
  port=free_port();env={**os.environ,'ORBIS_CONFIG':str(cfg),'PHP_CLI_SERVER_WORKERS':'4'}
  with(d/'server.log').open('wb')as log:
   srv=subprocess.Popen([PHP,'-n','-S',f'127.0.0.1:{port}','-t',str(ROOT/'public')],env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   try:
    for _ in range(100):
     try:req(port,'session',token=None);break
     except OSError:time.sleep(.07)
    else:raise RuntimeError('PHP failed to start')
    for action,method in [('session','GET'),('widget_session','GET'),('widget_calendar','GET'),('widget_tasks','GET'),('state','GET'),('storage','GET'),('space_create','POST'),('space_token','POST'),('space_token_revoke','POST'),('mutate','POST'),('upload_start','POST'),('upload_chunk','POST'),('upload_finish','POST'),('download','GET'),('file_purge','POST'),('ai_submit','POST'),('ai_claim','GET'),('ai_result','POST'),('apk','GET')]:
     expect(req(port,action,method,token=None)[0]==401,'no bearer '+action)
     expect(req(port,action,method,token='x'*32)[0]==401,'wrong bearer '+action)
    session=ok(get(port,'session'));expect(session['role']=='owner' and session['spaces']==[] and session['storage']['quotaBytes']==150000 and not session['ai']['localAvailable'] and not session['ai']['onlineAvailable'],'fresh owner session, explicit quota, AI off')
    p=ok(post(port,'space_create',{'name':'Pessoal','kind':'personal'}))['space'];w=ok(post(port,'space_create',{'name':'Trabalho','kind':'work'}))['space'];sid,work=p['id'],w['id']
    state=ok(get(port,'state',space=sid));expect(state['revision']==0 and set(state)=={'revision','space','notes','tasks','events','messages','folders','files','boards','boardItems','aiMessages','kanbanColumns','chatChannels','branding'},'empty state shape')
    rt=ok(post(port,'space_token',{'spaceId':work,'role':'read','label':'Leitura'}));wt=ok(post(port,'space_token',{'spaceId':work,'role':'write','label':'Editor'}));br=ok(post(port,'bridge_token',{'label':'PC'}));br2=ok(post(port,'bridge_token',{'label':'Outro PC'}))
    read,write,bridge,bridge2=rt['token'],wt['token'],br['token'],br2['token']
    ses=ok(get(port,'session',read));expect(ses['role']=='read' and ses['spaces']==[w] and ses['storage']['quotaBytes'] is None and ses['storage']['availableBytes'] is None and len(ses['storage']['breakdown'])==1,'scoped session only own space/no quota leak')
    expect(isinstance(session['storage']['physicalFreeBytes'],int) and session['storage']['physicalFreeBytes']>=0 and ses['storage']['physicalFreeBytes'] is None and not ses['storage']['physicalWarning'],'real disk space owner-only')
    expect(get(port,'state',read,sid)[0]==403 and get(port,'state',write,sid)[0]==403,'cross-space reads blocked')
    expect(get(port,'state',read,work)[0]==200,'read permitted assigned space')
    expect(mutate(port,work,'note',{'title':'Blocked'},token=read)[0]==403,'read role cannot mutate')
    expect(mutate(port,sid,'note',{'title':'Blocked'},token=write)[0]==403,'write role cannot other space')
    expect(post(port,'space_create',{'name':'X','kind':'work'},write)[0]==403 and get(port,'space_tokens',read)[0]==403,'owner-only controls')
    expect(post(port,'storage_config',{'quotaBytes':1,'warningBytes':0},write)[0]==403,'scoped quota forbidden')
    # Widget projection and atomic completion: scoped access, no note/file/chat payload, recurrence exactly once.
    recurring=ok(mutate(port,work,'task',{'title':'Widget monthly','description':'PRIVATE DETAILS','status':'todo','startDate':'2027-01-31','dueDate':'2027-01-31','startTime':'09:15','dueTime':'17:45','recurrence':'monthly'},token=write))['item']
    read_widget=ok(get(port,'widget_tasks',read,work))
    expect(set(read_widget)=={'space','role','tasks','revision'} and read_widget['role']=='read' and len(read_widget['tasks'])==1 and set(read_widget['tasks'][0])=={'id','title','dueDate','startDate','dueTime','startTime','status','priority','project','recurrence','order'} and 'PRIVATE DETAILS' not in str(read_widget),'widget minimal task projection')
    expect(get(port,'widget_tasks',read,sid)[0]==403 and get(port,'widget_tasks',write,sid)[0]==403 and get(port,'widget_tasks',bridge,work)[0]==403,'widget scope enforced')
    expect(post(port,'task_complete',{'id':recurring['id']},read,work)[0]==403 and post(port,'task_complete',{'id':recurring['id']},write,sid)[0]==403 and post(port,'task_complete',{'id':recurring['id']},bridge,work)[0]==403,'widget write permission enforced')
    expect(get(port,'task_complete',write,work)[0]>=400,'completion GET rejected')
    expect(post(port,'task_complete',{'id':uuid.uuid4().hex},write,work)[0]==404,'widget stale/missing task rejected')
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
     completed=list(pool.map(lambda _:ok(post(port,'task_complete',{'id':recurring['id']},write,work)),range(4)))
    expect(sum(not x['alreadyDone'] for x in completed)==1 and len({x['next']['id'] for x in completed})==1,'atomic concurrent completion exactly one recurrence')
    nxt=completed[0]['next'];expect(nxt['startDate']=='2027-02-28' and nxt['dueDate']=='2027-02-28' and nxt['status']=='todo' and nxt['startTime']=='09:15' and nxt['dueTime']=='17:45','monthly recurrence clamps day and preserves times')
    expect([t['id'] for t in ok(get(port,'widget_tasks',write,work))['tasks']]==[nxt['id']],'completed task immediately removed from widget')
    ok(mutate(port,work,'task',{'id':recurring['id'],'status':'todo','title':'Widget reopened'},token=write))
    again=ok(post(port,'task_complete',{'id':recurring['id']},write,work))
    expect(again['next']['id']==nxt['id'] and len(ok(get(port,'state',write,work))['tasks'])==2,'reopening and recompleting does not duplicate recurrence')
    basic=ok(mutate(port,work,'task',{'title':'Widget plain'},token=write))['item']
    normal=ok(post(port,'task_complete',{'id':basic['id']},write,work))
    expect(normal['next'] is None and normal['item']['status']=='done','nonrecurring completion')
    edit=ok(mutate(port,work,'task',{'title':'Completion dialog','recurrence':'weekly','dueDate':'2027-01-01'},token=write))['item']
    edited=ok(post(port,'task_complete',{'id':edit['id'],'item':{'title':'Changed','dueDate':'2027-01-05'}},write,work))
    expect(edited['item']['title']=='Changed' and edited['next']['dueDate']=='2027-01-12','edited completion and recurrence in one transaction')
    ok(mutate(port,work,'task',{'id':edit['id']},op='delete',token=write))
    expect(post(port,'task_complete',{'id':edit['id']},write,work)[0]==409,'deleted task cannot be completed')
    expect(mutate(port,work,'task',{'title':'Bad time','dueDate':'2027-01-01','dueTime':'25:00'},token=write)[0]==400,'invalid task time denied')
    expect(mutate(port,work,'task',{'title':'No date','dueTime':'10:30'},token=write)[0]==400,'task time requires corresponding date')
    expect(mutate(port,work,'task',{'title':'Wrong order','startDate':'2027-01-05','dueDate':'2027-01-05','startTime':'16:00','dueTime':'15:00'},token=write)[0]==400,'same-day due time cannot precede start')
    timed=ok(mutate(port,work,'task',{'title':'Timed','startDate':'2027-01-05','dueDate':'2027-01-05','startTime':'10:00','dueTime':'12:00'},token=write))['item']
    expect(timed['startTime']=='10:00' and timed['dueTime']=='12:00','optional task times persisted')
    expect(any(t['id']==timed['id'] and t['dueTime']=='12:00' for t in ok(get(port,'widget_tasks',write,work))['tasks']),'widget sees due time')
    ws=ok(get(port,'widget_session',read));expect(set(ws)=={'role','spaces'} and ws['spaces']==[w] and ws['role']=='read','lightweight widget session scope and no storage data')
    expect(get(port,'widget_session',bridge)[0]==403,'widget session rejects bridge')
    undated=ok(mutate(port,work,'task',{'title':'Unscheduled'},token=write))['item']
    event_widget=ok(mutate(port,work,'event',{'title':'Agenda privada','start':'2027-01-05T10:00:00-03:00','end':'2027-01-05T11:00:00-03:00','notes':'PRIVATE EVENT NOTES'},token=write))['item']
    calendar=ok(get(port,'widget_calendar',read,work))
    expect(set(calendar)=={'space','role','tasks','events','revision'} and calendar['role']=='read' and calendar['events']==[{'id':event_widget['id'],'title':'Agenda privada','start':'2027-01-05T13:00:00Z','end':'2027-01-05T14:00:00Z'}],'calendar widget returns minimal UTC event projection')
    expect(any(t['id']==timed['id'] for t in calendar['tasks']) and not any(t['id']==undated['id'] for t in calendar['tasks']) and 'PRIVATE EVENT NOTES' not in str(calendar),'calendar widget only dated pending tasks, no notes')
    expect(get(port,'widget_calendar',read,sid)[0]==403 and get(port,'widget_calendar',bridge,work)[0]==403,'calendar widget scope enforced')
    ok(mutate(port,work,'event',{'id':event_widget['id']},op='delete',token=write))
    expect(ok(get(port,'widget_calendar',read,work))['events']==[],'calendar widget excludes deleted events')
    # Clean fixture tasks before subsequent workspace-deletion test; preserve unrelated state.
    for task in ok(get(port,'state',write,work))['tasks']:
     if not task.get('deletedAt'):ok(mutate(port,work,'task',{'id':task['id']},op='delete',token=write))

    tokens=ok(get(port,'space_tokens'))['tokens'];expect(len(tokens)==4 and all('hash'not in t and 'token'not in t for t in tokens),'token metadata no plaintext/hash')
    expect(get(port,'session',bridge)[0]==403 and get(port,'state',bridge,sid)[0]==403 and get(port,'download',bridge,sid,{'id':'a'*32})[0]==403,'bridge no arbitrary access')
    expect(get(port,'ai_claim')[0]==403,'owner bearer cannot claim bridge job')
    n1=ok(mutate(port,sid,'note',{'id':str(uuid.uuid4()),'title':'Nota escolhida','body':'SELECTED_SECRET\nMemo privado'}))['item']
    n2=ok(mutate(port,sid,'note',{'title':'Nota não selecionada','body':'UNSELECTED_SECRET'}))['item']
    nw=ok(mutate(port,work,'note',{'title':'Trabalho','body':'WORK_SECRET'},token=write))['item']
    expect(get(port,'state',read,work)[0]==200 and len(ok(get(port,'state',read,work))['notes'])==1,'write scoped success')
    expect(mutate(port,sid,'note',{'title':'bad','links':[nw['id']]})[0]==400,'cross-space note link rejected')
    rev=ok(get(port,'state',space=sid))['revision'];note3=ok(mutate(port,sid,'note',{'title':'Conectada','links':[n1['id']],'body':'Texto'}));expect(note3['revision']==rev+1 and note3['item']['links']==[n1['id']],'note link and revisions')
    task=ok(mutate(port,sid,'task',{'title':'Fazer mix','description':'Escolhida','status':'doing','priority':'high','startDate':'2026-12-22','dueDate':'2026-12-24','noteId':n1['id'],'project':'Álbum','recurrence':'weekly','order':2}))['item']
    sub=ok(mutate(port,sid,'task',{'title':'Master','parentId':task['id'],'order':3}))['item']
    expect(mutate(port,sid,'task',{'id':task['id'],'parentId':sub['id']})[0]==400,'task hierarchy cycles blocked')
    expect(mutate(port,sid,'task',{'title':'Date invalid','startDate':'2026-02-30'})[0]==400,'calendar date validated')
    expect(mutate(port,sid,'task',{'title':'Wrong ref','noteId':nw['id']})[0]==400,'cross-workspace task reference rejected')
    event=ok(mutate(port,sid,'event',{'title':'Mix sessão','start':'2026-12-22T14:00:00-03:00','end':'2026-12-22T15:00:00-03:00','taskId':task['id'],'noteId':n1['id']}))['item']
    expect(event['start']=='2026-12-22T17:00:00Z' and event['end']=='2026-12-22T18:00:00Z','calendar UTC normalization')
    folder=ok(mutate(port,sid,'folder',{'name':'Materiais'}))['item'];child=ok(mutate(port,sid,'folder',{'name':'Fotos','parentId':folder['id']}))['item']
    expect(mutate(port,sid,'folder',{'id':folder['id'],'parentId':child['id']})[0]==400,'folder hierarchy cycles blocked')
    expect(mutate(port,sid,'folder',{'id':folder['id']},op='delete')[0]==409,'nonempty folder not silently cascaded')
    board=ok(mutate(port,sid,'board',{'title':'Referências'}))['item'];bt=ok(mutate(port,sid,'boardItem',{'boardId':board['id'],'kind':'text','text':'Uma ideia','x':-22.5,'y':120,'w':160,'h':80,'z':1}))['item']
    expect(bt['x']==-22.5 and bt['boardId']==board['id'],'board item positions')
    item=ok(mutate(port,sid,'note',{'id':n2['id']},op='delete'))['item'];expect('deletedAt'in item,'soft delete note')
    expect(mutate(port,sid,'note',{'id':n2['id'],'title':'bad'})[0]==409,'deleted note cannot edit')
    restored=ok(mutate(port,sid,'note',{'id':n2['id']},op='restore'))['item'];expect('deletedAt'not in restored,'restore note')
    expect(mutate(port,sid,'aiMessage',{'role':'system','text':'No'})[0]==400,'AI message role constrained')
    # Exact byte upload, resumable out of order, SHA and quota.
    blob=os.urandom(1901);s=ok(start(port,sid,blob,'Arquivo é.txt','text/plain',333,folder['id']));uid=s['uploadId']
    expect(ok(start(port,sid,blob,'Arquivo é.txt','text/plain',333,folder['id']))['uploadId']==uid,'upload start idempotent')
    u=ok(get(port,'storage'));expect(u['usedBytes']==0 and u['reservedBytes']==len(blob),'reservation blocks overcommit without claiming used bytes')
    expect(part(port,sid,uid,0,blob[:333],hash_override='f'*64)[0]==422,'bad chunk hash rejected')
    expect(part(port,sid,uid,0,blob[:200])[0]==422,'wrong chunk length rejected')
    expect(part(port,work,uid,0,blob[:333],write)[0]==404,'scope prevents cross-space upload ID use')
    expect(part(port,sid,uid,0,blob[:333],read)[0]==403,'read or other scope cannot upload')
    expect(ok(part(port,sid,uid,4,blob[1332:1665]))['received']==4,'out-of-order chunk accepted')
    expect(ok(start(port,sid,blob,'Arquivo é.txt','text/plain',333,folder['id']))['received']==[4],'resumption returns received indexes')
    expect(ok(get(port,'storage'))['usedBytes']==333 and ok(get(port,'storage'))['stagedBytes']==333,'staged bytes counted')
    expect(ok(part(port,sid,uid,4,blob[1332:1665]))['received']==4 and ok(get(port,'storage'))['usedBytes']==333,'chunk retry idempotent')
    expect(part(port,sid,uid,4,b'x'*333)[0]==409,'conflicting duplicate chunk rejected')
    expect(finish(port,sid,uid)[0]==409,'incomplete upload cannot finish')
    for i in [5,0,3,1,2]:ok(part(port,sid,uid,i,blob[i*333:(i+1)*333]))
    u=ok(get(port,'storage'));expect(u['usedBytes']==len(blob) and u['stagedBytes']==len(blob) and u['reservedBytes']==0,'complete stage counted once')
    file=ok(finish(port,sid,uid))['file'];fid=file['id']
    expect(file['sha256']==sha(blob) and file['bytes']==len(blob) and file['filename']=='Arquivo é.txt','final assembled metadata exact')
    u=ok(get(port,'storage'));expect(u['usedBytes']==len(blob) and u['committedBytes']==len(blob) and u['stagedBytes']==0,'finish moves stage to committed without double count')
    expect(ok(finish(port,sid,uid))['file']['id']==fid,'finish retry idempotent')
    expect(ok(start(port,sid,blob,'Arquivo é.txt','text/plain',333,folder['id']))['received']==list(range(6)),'completed start detects exact existing file')
    full=req(port,'download',params={'space':sid,'id':fid});expect(full[0]==200 and full[2]==blob and 'attachment' in full[1]['content-disposition'] and 'no-store'in full[1]['cache-control'],'full authenticated file exact attachment')
    r=req(port,'download',params={'space':sid,'id':fid},headers={'Range':'bytes=40-109'});expect(r[0]==206 and r[2]==blob[40:110] and r[1]['content-range']==f'bytes 40-109/{len(blob)}','byte range exact')
    r=req(port,'download',params={'space':sid,'id':fid},headers={'Range':'bytes=-33'});expect(r[0]==206 and r[2]==blob[-33:],'suffix range exact')
    expect(req(port,'download',params={'space':sid,'id':fid},headers={'Range':'bytes=99999999-'})[0]==416,'invalid byte range rejected')
    r=req(port,'download','HEAD',params={'space':sid,'id':fid});expect(r[0]==200 and int(r[1]['content-length'])==len(blob) and r[2]==b'','HEAD metadata exact')
    expect(req(port,'download',token=write,params={'space':sid,'id':fid})[0]==403,'scoped token no cross-space download')
    expect(req(port,'download',token=write,params={'space':work,'id':fid})[0]==404,'guessed file ID does not cross space')
    expect(req(port,'download',params={'space':sid,'id':'../../config.php'})[0]==400,'path traversal rejected')
    expect(start(port,sid,blob,'../../evil','text/plain')[0]==400,'unsafe filename rejected')
    expect(start(port,sid,blob,'bad','text/plain\nX:evil')[0]==400,'unsafe MIME rejected')
    message=ok(mutate(port,sid,'message',{'text':'Ver arquivo','fileIds':[fid]}))['item'];expect(message['fileIds']==[fid],'chat attachment linked')
    # Passive images inline only when independently validated.
    b=io.BytesIO();Image.new('RGB',(80,70),(100,80,20)).save(b,'PNG');png=b.getvalue()
    image=load(port,sid,png,'capa.png','image/png',40)
    inline=req(port,'download',params={'space':sid,'id':image['id'],'inline':'1'})
    expect(inline[0]==200 and inline[2]==png and inline[1]['content-type']=='image/png' and inline[1]['content-disposition'].startswith('inline'),'verified image inline')
    html=b'<html><script>alert(1)</script></html>';fake=load(port,sid,html,'fake.png','image/png',12)
    r=req(port,'download',params={'space':sid,'id':fake['id'],'inline':'1'});expect(r[1]['content-disposition'].startswith('attachment') and r[2]==html,'fake image never inline')
    svg=load(port,sid,b'<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>','evil.svg','image/svg+xml',50)
    r=req(port,'download',params={'space':sid,'id':svg['id'],'inline':'1'});expect(r[1]['content-disposition'].startswith('attachment') and r[1]['content-type']=='application/octet-stream','active SVG never inline')
    bi=ok(mutate(port,sid,'boardItem',{'boardId':board['id'],'kind':'image','fileId':image['id'],'x':5,'y':5,'w':200,'h':200}))['item'];expect(bi['fileId']==image['id'],'board image references private binary')
    # Trash restore then purge only when explicitly confirmed.
    expect(post(port,'file_purge',{'id':fid,'confirm':True},space=sid)[0]==409,'no active purge')
    ok(post(port,'file_move',{'id':fid,'folderId':child['id']},space=sid));expect(ok(get(port,'state',space=sid))['files'][0]['folderId']==child['id'],'file move')
    trash=ok(post(port,'file_trash',{'id':fid},space=sid))['file'];expect('deletedAt'in trash,'file soft trash')
    used=ok(get(port,'storage'))['usedBytes'];expect(post(port,'file_purge',{'id':fid},space=sid)[0]==409,'explicit confirmation required')
    restore=ok(post(port,'file_restore',{'id':fid},space=sid))['file'];expect('deletedAt'not in restore and ok(get(port,'storage'))['usedBytes']==used,'file restore and retained allocation')
    ok(post(port,'file_trash',{'id':fid},space=sid));ok(post(port,'file_purge',{'id':fid,'confirm':True},space=sid))
    expect(get(port,'download',space=sid,params={'id':fid})[0]==404 and not(data/'blobs'/(fid+'.blob')).exists(),'purged bytes physically removed')
    st=ok(get(port,'state',space=sid));expect(st['messages'][0]['fileIds']==[],'purge removes chat binary references')
    # Quota reservations and low free warning.
    base=ok(get(port,'storage'))['usedBytes'];ok(post(port,'storage_config',{'quotaBytes':base+1000,'warningBytes':900}))
    a=b'a'*800;aa=ok(start(port,sid,a,'a.bin','application/octet-stream',200));expect(start(port,work,b'b'*300,'b.bin','application/octet-stream',100,token=write)[0]==507,'parallel reservations enforce global quota')
    ok(part(port,sid,aa['uploadId'],0,a[:200]));warn=ok(get(port,'storage'));expect(warn['warning'] and warn['freeBytes']==800 and warn['reservedBytes']==600,'low-space warning includes staged actual bytes')
    scoped=ok(get(port,'storage',read));expect(scoped['usedBytes']==0 and scoped['freeBytes']is None and scoped['breakdown'][0]['spaceId']==work,'scoped storage no personal leakage')
    ok(post(port,'upload_cancel',{'uploadId':aa['uploadId']},space=sid));expect(ok(get(port,'storage'))['usedBytes']==base and ok(get(port,'storage'))['reservedBytes']==0,'cancel releases staged bytes and reservation')
    ok(post(port,'storage_config',{'quotaBytes':150000,'warningBytes':30000}))
    # False final digest despite valid per-chunk digest cannot commit.
    bad=b'bad final digest'
    bs=ok(start(port,sid,bad,'bad.bin','application/octet-stream',50,hash_override='0'*64));ok(part(port,sid,bs['uploadId'],0,bad))
    expect(finish(port,sid,bs['uploadId'])[0]==422,'final SHA mismatch rejected')
    expect(ok(get(port,'storage'))['stagedBytes']==len(bad),'failed finish retains staged bytes for explicit cancel/retry')
    ok(post(port,'upload_cancel',{'uploadId':bs['uploadId']},space=sid))
    # AI: explicit selected context, bridge scoped, claims and result.
    expect(post(port,'ai_submit',{'mode':'online','model':'gpt-4.1-mini','prompt':'Test','consent':False,'apiKey':'abc'*20},space=sid)[0]==400,'online requires explicit consent')
    fake_key='sk-test-NOT-A-REAL-KEY-01234567890123456789'
    expect(post(port,'ai_submit',{'mode':'online','model':'gpt-4.1-mini','prompt':'Test','consent':True,'apiKey':fake_key},space=sid)[0]==503,'online off by default, no spending')
    expect(post(port,'ai_submit',{'mode':'local','model':'qwen2.5:7b','prompt':'Test','noteIds':[nw['id']]},space=sid)[0]==400,'AI cross-workspace reference rejected')
    expect(post(port,'ai_submit',{'mode':'local','model':'qwen2.5:7b','prompt':'Test','excerpts':[{'label':'none','text':'foo'}]},space=sid)[0]==400,'AI file excerpts require explicit file selection')
    expect(post(port,'ai_submit',{'mode':'local','model':'qwen2.5:7b','prompt':'Read-only'},read,work)[0]==403,'read token cannot submit AI work')
    job=ok(post(port,'ai_submit',{'mode':'local','model':'qwen2.5:7b','prompt':'Resuma','noteIds':[n1['id']],'taskIds':[task['id']],'fileIds':[image['id']],'excerpts':[{'label':'Imagem','text':'EXPLICIT_EXCERPT'}]},space=sid))['jobId']
    expect(ok(get(port,'ai_status',space=sid,params={'jobId':job}))=={'status':'queued'},'local job queued')
    expect(get(port,'ai_status',read,work,{'jobId':job})[0]==404,'AI job scoped')
    claim=ok(get(port,'ai_claim',bridge))['job'];expect(claim['id']==job and set(claim)=={'id','model','prompt','context'} and claim['model']=='qwen2.5:7b','bridge claim only job')
    expect('SELECTED_SECRET'in claim['context'] and 'EXPLICIT_EXCERPT'in claim['context'] and 'UNSELECTED_SECRET'not in claim['context'] and 'WORK_SECRET'not in claim['context'],'only explicitly selected context, no unrelated data')
    expect(ok(get(port,'ai_claim',bridge))['job']['id']==job,'lost claim response idempotent')
    expect(ok(get(port,'ai_claim',bridge2))['job']is None,'second bridge cannot steal live claim')
    expect(post(port,'ai_result',{'id':job,'answer':'Intrusion'},bridge2)[0]==403,'wrong bridge cannot publish result')
    expect(ok(get(port,'session'))['ai']['localAvailable'],'bridge poll marks local availability')
    before_tasks=ok(get(port,'state',space=sid))['tasks']
    expect(ok(post(port,'ai_result',{'id':job,'answer':'Resultado de teste; não execute um comando.'},bridge))['accepted'],'claimed bridge result accepted')
    expect(ok(get(port,'ai_status',space=sid,params={'jobId':job}))=={'status':'done','answer':'Resultado de teste; não execute um comando.'},'result visible to owner')
    after=ok(get(port,'state',space=sid));expect(after['tasks']==before_tasks and after['aiMessages'][-1]['role']=='assistant','model output is text, no auto mutation')
    # Revoke claimed bridge: queued job can be picked up by another authorized bridge.
    j2=ok(post(port,'ai_submit',{'mode':'local','model':'qwen2.5:7b','prompt':'Outro'},space=work))['jobId'];ok(get(port,'ai_claim',bridge))
    expect(ok(post(port,'space_token_revoke',{'id':br['id']}))['revoked'],'revoke bridge')
    expect(get(port,'ai_claim',bridge)[0]==401 and ok(get(port,'ai_claim',bridge2))['job']['id']==j2,'revoked bridge denied; claim reclaimed')
    ok(post(port,'ai_result',{'id':j2,'error':'Sem modelo local'},bridge2));expect(ok(get(port,'ai_status',space=work,params={'jobId':j2}))['status']=='error','bridge errors reflected')
    config(True)
    expect(post(port,'ai_submit',{'mode':'online','model':'gpt-4.1-mini','prompt':'Test','consent':True},space=sid)[0]==400,'configured online still requires one-time key')
    # Run PHP -n (no cURL) so no provider connection occurs, even with enabled config.
    expect(post(port,'ai_submit',{'mode':'online','model':'gpt-4.1-mini','prompt':'Test','consent':True,'apiKey':fake_key},space=sid)[0]==503,'test fixture has no cURL; no live provider request')
    config(False)
    expect(fake_key not in(data/'index.json').read_text() and fake_key not in(d/'server.log').read_text(),'API key not stored or logged')
    # Parallel state writes retain each revision.
    before=ok(get(port,'state',space=sid))['revision']
    with concurrent.futures.ThreadPoolExecutor(max_workers=5)as ex: rs=list(ex.map(lambda n:mutate(port,sid,'note',{'title':'Paralela '+str(n)}),range(5)))
    expect(all(r[0]==200 for r in rs) and ok(get(port,'state',space=sid))['revision']==before+5,'concurrent mutation revisions lossless')
    ok(post(port,'space_token_revoke',{'id':rt['id']}));expect(get(port,'state',read,work)[0]==401,'read code revoked immediately')
    # Confirmed non-default cleanup only removes safe metadata.
    expect(post(port,'space_delete',{'spaceId':sid,'confirm':True})[0]==409,'default personal cannot be deleted')
    expect(post(port,'space_delete',{'spaceId':work,'confirm':True},write)[0]==403,'scoped writer cannot delete space')
    qa=ok(post(port,'space_create',{'name':'QA isolado','kind':'project'}))['space']['id']
    qa_token=ok(post(port,'space_token',{'spaceId':qa,'role':'read','label':'QA leitura'}))['token']
    expect(post(port,'space_delete',{'spaceId':qa})[0]==409,'space delete requires explicit confirmation')
    qn=ok(mutate(port,qa,'note',{'title':'Fixture'}))['item']['id']
    expect(post(port,'space_delete',{'spaceId':qa,'confirm':True})[0]==409,'space with active note cannot delete')
    ok(mutate(port,qa,'note',{'id':qn},op='delete'))
    qdata=b'fixture data';up=ok(start(port,qa,qdata,'qa.txt','text/plain',8))
    expect(post(port,'space_delete',{'spaceId':qa,'confirm':True})[0]==409,'space with staged upload cannot delete')
    ok(post(port,'upload_cancel',{'uploadId':up['uploadId']},space=qa))
    qfile=load(port,qa,qdata,'qa.txt','text/plain',8)['id']
    ok(post(port,'file_trash',{'id':qfile},space=qa))
    expect(post(port,'space_delete',{'spaceId':qa,'confirm':True})[0]==409,'space delete cannot implicitly purge retained trash bytes')
    ok(post(port,'file_purge',{'id':qfile,'confirm':True},space=qa))
    expect(ok(post(port,'space_delete',{'spaceId':qa,'confirm':True}))['deleted'],'confirmed non-default metadata-only cleanup')
    expect(get(port,'state',qa_token,qa)[0]==401 and all(x['id']!=qa for x in ok(get(port,'session'))['spaces']),'space delete revokes scoped access')
    # Work scope can upload own content and read/download from read bearer when authorized.
    own=load(port,work,b'WORK_FILE','work.txt','text/plain',5,token=write)
    rt2=ok(post(port,'space_token',{'spaceId':work,'role':'read','label':'Read again'}))['token']
    expect(req(port,'download',token=rt2,params={'space':work,'id':own['id']})[2]==b'WORK_FILE','assigned read bearer can download own files')
    expect(ok(get(port,'storage',rt2))['usedBytes']==len(b'WORK_FILE'),'scoped storage only own committed bytes')
    expect(post(port,'file_trash',{'id':own['id']},rt2,work)[0]==403,'read bearer cannot trash file')
    ok(post(port,'file_trash',{'id':own['id']},write,work));ok(post(port,'file_purge',{'id':own['id'],'confirm':True},write,work))
    # Previously created note links can be retained after related note soft-delete.
    linknote=ok(mutate(port,sid,'note',{'title':'Referência histórica','links':[n1['id']]}))['item']
    ok(mutate(port,sid,'note',{'id':n1['id']},op='delete'))
    expect(mutate(port,sid,'note',{'id':linknote['id'],'body':'Editado com referência histórica'})[0]==200,'historical links do not block unrelated edits')
    expect(mutate(port,sid,'note',{'title':'Nova referência inválida','links':[n1['id']]})[0]==400,'new links to trash denied')
    ok(mutate(port,sid,'note',{'id':n1['id']},op='restore'))
    # Simulate missing/corrupt internal staged part to exercise safe resume.
    fixture=b'0123456789'*30;u3=ok(start(port,sid,fixture,'resume.bin','application/octet-stream',100));uid3=u3['uploadId']
    for i in range(3):ok(part(port,sid,uid3,i,fixture[i*100:(i+1)*100]))
    (data/'uploads'/uid3/'1.part').write_bytes(b'x'*100)
    expect(finish(port,sid,uid3)[0]==422,'corrupt staged chunk detected')
    expect(ok(start(port,sid,fixture,'resume.bin','application/octet-stream',100))['received']==[0,2],'corrupt part excluded on resume')
    ok(part(port,sid,uid3,1,fixture[100:200]));f3=ok(finish(port,sid,uid3))['file']
    expect(get(port,'download',space=sid,params={'id':f3['id']})[2]==fixture,'recovered upload byte exact')
    # Private app update byte routes, using dummy binary fixtures only.
    expect(ok(get(port,'update'))=={'versionCode':0},'no installer initial')
    binary=b'PK\x03\x04test';meta={'versionName':'1.0.0','versionCode':1,'bytes':len(binary),'sha256':sha(binary)}
    (data/'update.apk').write_bytes(binary);(data/'update.json').write_text(json.dumps(meta))
    expect(ok(get(port,'update'))==meta and get(port,'apk')[2]==binary and get(port,'apk',token=None)[0]==401,'private APK route and exact bytes')
    exe=b'MZtest';meta2={'versionName':'1.0.0','versionCode':1,'bytes':len(exe),'sha256':sha(exe)};(data/'desktop.exe').write_bytes(exe);(data/'desktop-update.json').write_text(json.dumps(meta2))
    expect(ok(get(port,'desktop_update'))==meta2 and get(port,'desktop_exe')[2]==exe,'private desktop route')
    for path in ['/index.json','/config.php','/update.apk','/desktop.exe','/data/index.json','/blobs/'+image['id']+'.blob']:
     expect(req(port,'x',path=path,token=None)[0]>=400,'no direct URL '+path)
    hashes=(data/'index.json').read_text();expect(OWNER not in hashes and read not in hashes and write not in hashes and bridge not in hashes,'plaintext owner/scoped/bridge tokens not stored')
    print(f'{CHECK}/{CHECK} checks passed',flush=True)
   except: print((d/'server.log').read_text());raise
   finally:os.killpg(srv.pid,signal.SIGTERM);srv.wait(10)
if __name__=='__main__':main()
