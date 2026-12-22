#!/usr/bin/env python3
"""Actual HTTP test: customized per-space Kanban columns, authorization and safe completion."""
from pathlib import Path
from urllib.request import Request,urlopen
from urllib.error import HTTPError
import hashlib,json,os,secrets,socket,subprocess,tempfile,time,uuid
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
 d=Path(tmp); data=d/'data';data.mkdir();cfg=d/'config.php';owner=secrets.token_urlsafe(32)
 cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(owner.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data','initial_space_name'=>'Equipe'];")
 with socket.socket() as sk:sk.bind(('127.0.0.1',0));port=sk.getsockname()[1]
 p=subprocess.Popen([os.environ.get('PHP','php'),'-n','-S',f'127.0.0.1:{port}','-t',str(ROOT/'public')],env={**os.environ,'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 def req(action,space='',body=None,token=owner):
  r=Request(f'http://127.0.0.1:{port}/api.php?action='+action+('&space='+space if space else ''),headers={'Authorization':'Bearer '+token,**({'Content-Type':'application/json'} if body is not None else {})},data=None if body is None else json.dumps(body).encode())
  try:
   with urlopen(r,timeout=6) as f:return f.status,json.load(f)
  except HTTPError as e:return e.code,json.load(e)
 def ok(*a,**k):
  st,r=req(*a,**k);assert st in (200,201),(a,st,r);return r
 n=0
 def check(x,label):
  global n
  assert x,label;n+=1;print('PASS',label)
 def col(id,title,kind):return {'id':id,'title':title,'kind':kind}
 def change(space,cols,moves={},expected=None,token=owner):
  return req('kanban_columns',space,{'columns':cols,'moves':moves,**({'expectedColumns':expected} if expected is not None else {})},token)
 def task(space,item,token=owner,op='upsert'):return req('mutate',space,{'entity':'task','op':op,'item':item},token)
 try:
  for _ in range(100):
   try:s=ok('session');break
   except OSError:time.sleep(.05)
  sid=s['spaces'][0]['id'];other=ok('space_create',body={'name':'Outro','kind':'team'})['space']['id']
  defaults=ok('state',sid)['kanbanColumns'];check([x['id'] for x in defaults]==['todo','doing','done'],'default columns')
  backlog=uuid.uuid4().hex;sprint=uuid.uuid4().hex;approved=uuid.uuid4().hex
  cs=[col(backlog,'Backlog','todo'),col('todo','A fazer','todo'),col(sprint,'Sprint','doing'),defaults[1],col(approved,'Aprovado','done'),defaults[2]]
  check(change(sid,cs,expected=defaults)[0]==200,'create/reorder custom columns')
  check(ok('state',other)['kanbanColumns']==defaults,'space isolation')
  status,r=task(sid,{'title':'Marketing','kanbanColumnId':backlog,'status':'doing','recurrence':'weekly','dueDate':'2027-01-01'})
  t=r['item'];check(status==200 and t['status']=='todo' and t['kanbanColumnId']==backlog,'column determines lifecycle')
  status,r=task(sid,{'id':t['id'],'kanbanColumnId':sprint})
  check(status==200 and r['item']['status']=='doing' and r['item']['kanbanColumnId']==sprint,'move to custom sprint')
  check(task(sid,{'id':t['id'],'kanbanColumnId':uuid.uuid4().hex})[0]==400,'unknown column denied')
  done=ok('task_complete',sid,{'id':t['id'],'item':{'kanbanColumnId':approved}});check(done['item']['status']=='done' and done['item']['kanbanColumnId']==approved and done['next']['status']=='todo' and done['next']['kanbanColumnId']=='todo','custom completion and recurrence')
  check(ok('task_complete',sid,{'id':t['id']})['next']['id']==done['next']['id'],'idempotent completion')
  status,r=task(sid,{'title':'Complete via mutate','recurrence':'daily','dueDate':'2027-02-01','kanbanColumnId':backlog})
  x=r['item'];status,r=task(sid,{'id':x['id'],'kanbanColumnId':approved});check(status==200 and r['next']['status']=='todo','direct move complete also generates recurrence')
  status,r=task(sid,{'title':'Fila','kanbanColumnId':backlog});y=r['item'];task(sid,{'id':y['id']},op='delete')
  renamed=[{**c,'title':'Sprint de janeiro'} if c['id']==sprint else c for c in cs]
  check(change(sid,renamed,expected=cs)[0]==200,'rename retains id')
  check(change(sid,cs,expected=cs)[0]==409,'stale column update rejected')
  without=[c for c in renamed if c['id']!=backlog]
  check(change(sid,without)[0]==409,'cannot remove column with trashed cards without destination')
  check(change(sid,without,{backlog:sprint})[0]==400,'cross-lifecycle deletion rejected')
  check(change(sid,without,{backlog:'todo'})[0]==200,'safe removal relocates trashed cards')
  restored=task(sid,{'id':y['id']},op='restore')[1]['item'];check(restored['kanbanColumnId']=='todo','restored card preserved')
  check(change(sid,[c for c in without if c['kind']!='done'])[0]==400,'keep at least one lifecycle category')
  read=ok('space_token',body={'spaceId':sid,'role':'read','label':'Leitura'})['token']
  write=ok('space_token',body={'spaceId':sid,'role':'write','label':'Edição'})['token']
  check(change(sid,without,token=read)[0]==403 and change(other,defaults,token=write)[0]==403,'read-only and cross-space configuration denied')
  check(change(sid,without,token=write)[0]==403,'team writer cannot configure columns')
  check(ok('widget_tasks',sid)['tasks'][0]['status']=='todo','widget canonical status maintained')
  print(f'{n}/{n} custom Kanban tests passed')
 finally:p.terminate();p.wait()
