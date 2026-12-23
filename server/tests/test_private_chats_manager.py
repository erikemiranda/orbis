#!/usr/bin/env python3
"""Real PHP restricted chats, scoped attachments, owner branding and honest task metrics."""
from pathlib import Path
from urllib.request import Request,urlopen
from urllib.error import HTTPError
from hashlib import sha256
from PIL import Image
import os,json,secrets,socket,subprocess,tempfile,time,uuid,io,base64
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
 d=Path(tmp);data=d/'data';data.mkdir();cfg=d/'config.php';owner=secrets.token_urlsafe(32)
 cfg.write_text("<?php return ['token_sha256'=>'"+sha256(owner.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data','initial_space_name'=>'Empresa'];")
 with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
 p=subprocess.Popen([os.environ.get('PHP','php'),'-n','-S',f'127.0.0.1:{port}','-t',str(ROOT/'public')],env={**os.environ,'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 n=0
 def call(action,space='',body=None,token=owner,raw=False,headers=None):
  h={'Authorization':'Bearer '+token,**(headers or {})};payload=body if isinstance(body,bytes) else (json.dumps(body).encode() if body is not None else None)
  if body is not None and not isinstance(body,bytes):h['Content-Type']='application/json'
  r=Request(f'http://127.0.0.1:{port}/api.php?action='+action+('&space='+space if space else ''),headers=h,data=payload)
  try:
   with urlopen(r,timeout=5) as f:return f.status,f.read() if raw else json.load(f)
  except HTTPError as e:return e.code,json.load(e)
 def ok(*a,**k):
  st,r=call(*a,**k);assert st in (200,201),(a,st,r);return r
 def check(x,label):
  global n
  assert x,label;n+=1;print('PASS',label)
 def invite(sid,role,name):return ok('space_token',body={'spaceId':sid,'role':role,'label':name})
 def mutate(sid,token,entity,item,op='upsert'):return call('mutate',sid,{'entity':entity,'op':op,'item':item},token)
 def upload(sid,token,name,raw,cid='general',mime='text/plain'):
  body={'filename':name,'mime':mime,'bytes':len(raw),'chunkSize':len(raw),'totalChunks':1,'sha256':sha256(raw).hexdigest(),'channelId':cid,'uploadedByName':'Nome forjado','uploadedBy':'fake'}
  u=ok('upload_start',sid,body,token)['uploadId']
  ok(f'upload_chunk&uploadId={u}&index=0',sid,raw,token,headers={'Content-Type':'application/octet-stream','X-Content-SHA256':sha256(raw).hexdigest()})
  return ok('upload_finish',sid,{'uploadId':u},token)['file']
 try:
  for _ in range(100):
   try:s=ok('session');break
   except OSError:time.sleep(.05)
  sid=s['spaces'][0]['id'];other=ok('space_create',body={'name':'Outro','kind':'team'})['space']['id']
  a=invite(sid,'write','A');b=invite(sid,'write','B');c=invite(sid,'read','C');foreign=invite(other,'write','Fora')
  pa=ok('profile_update',body={'name':'Aline','avatar':'leaf','position':'Designer','company':'Empresa','role':'owner'},token=a['token'])['profile']
  check(pa['position']=='Designer' and pa['company']=='Empresa' and ok('session',token=a['token'])['role']=='write','profile fields do not grant authority')
  avatar=io.BytesIO();Image.new('RGB',(128,128),(30,80,140)).save(avatar,format='JPEG',quality=85);photo=base64.b64encode(avatar.getvalue()).decode('ascii')
  pa=ok('profile_update',body={'name':'Aline','avatar':'leaf','avatarImage':photo},token=a['token'])['profile'];check(pa['avatarImage']==photo,'bounded sanitized JPEG avatar accepted')
  roster=ok('team_members',sid,token=b['token'])['members'];check(next(x for x in roster if x['id']==a['id'])['avatarImage']==photo,'authorized team sees avatar')
  check(call('team_members',sid,token=foreign['token'])[0]==403,'avatar roster is scoped')
  bad=io.BytesIO();Image.new('RGB',(256,128)).save(bad,format='JPEG');check(call('profile_update',body={'name':'Aline','avatar':'leaf','avatarImage':base64.b64encode(bad.getvalue()).decode('ascii')},token=a['token'])[0]==400,'reject oversized or nonsquare avatar')
  check(call('profile_update',body={'name':'Aline','avatar':'leaf','avatarImage':'PHN2Zz4='},token=a['token'])[0]==400,'reject non-JPEG content')

  general={'id':'general','title':'Geral','memberIds':[],'restricted':False};room1=uuid.uuid4().hex;room2=uuid.uuid4().hex
  rooms=[general,{'id':room1,'title':'Criativo','memberIds':[a['id'],c['id']],'restricted':True},{'id':room2,'title':'Marketing','memberIds':[b['id']],'restricted':True}]
  check(call('chat_channels',sid,{'channels':rooms},a['token'])[0]==403,'member cannot create channels')
  check(call('chat_channels',sid,{'channels':[general,{'id':room1,'title':'Fora','memberIds':[foreign['id']],'restricted':True}]})[0]==400,'foreign member rejected')
  ok('chat_channels',sid,{'channels':rooms})
  check([r['id'] for r in ok('state',sid,token=a['token'])['chatChannels']]==['general',room1],'A only assigned chat')
  check([r['id'] for r in ok('state',sid,token=b['token'])['chatChannels']]==['general',room2],'B only assigned chat')
  file=upload(sid,a['token'],'segredo.txt',b'arquivo privado',room1)
  check(file['uploadedBy']==a['id'] and file['uploadedByName']=='Aline' and file['uploadedByAvatar']=='leaf','immutable server uploader snapshot rejects spoofed actor')
  st,m=mutate(sid,a['token'],'message',{'text':'Confidencial','channelId':room1,'fileIds':[file['id']]})
  check(st==200 and m['item']['channelId']==room1 and m['item']['authorName']=='Aline','private attachment and message')
  changed=ok('profile_update',body={'name':'Aline nome novo','avatar':'moon'},token=a['token'])['profile'];check(changed['avatarImage']==photo,'older clients preserve custom avatar unless explicitly cleared')
  historic=next(x for x in ok('state',sid,token=a['token'])['files'] if x['id']==file['id'])
  check(historic['uploadedByName']=='Aline' and historic['uploadedByAvatar']=='leaf','historic file author remains stable after profile edit')
  check(not ok('state',sid,token=b['token'])['messages'] and not ok('state',sid,token=b['token'])['files'],'private content excluded from state')
  check(ok('download&id='+file['id'],sid,token=c['token'],raw=True)==b'arquivo privado','read member allowed file bytes')
  check(call('download&id='+file['id'],sid,token=b['token'],raw=True)[0]==403,'unassigned cannot download guessed id')
  check(call('file_trash',sid,{'id':file['id']},b['token'])[0]==403,'unassigned cannot mutate file')
  check(mutate(sid,b['token'],'message',{'text':'forged','channelId':room1})[0]==403,'cannot post hidden channel')
  check(mutate(sid,a['token'],'message',{'text':'leak','channelId':'general','fileIds':[file['id']]})[0]==403,'private attachments cannot be exposed in general')
  check(mutate(sid,c['token'],'message',{'text':'no','channelId':room1})[0]==403,'read member cannot post')
  check(mutate(sid,a['token'],'message',{'id':m['item']['id'],'channelId':'general','text':'moved'})[0]==400,'cannot move message into public room')
  check(call('chat_channels',sid,{'channels':[general,rooms[2]]})[0]==409,'nonempty room cannot be deleted')
  # Remove A; private content and old access vanish even with credentials still valid.
  newrooms=[general,{**rooms[1],'memberIds':[c['id']]},rooms[2]]
  ok('chat_channels',sid,{'channels':newrooms,'expectedChannels':rooms})
  check(call('download&id='+file['id'],sid,token=a['token'],raw=True)[0]==403 and not ok('state',sid,token=a['token'])['files'],'membership removal revokes future access')
  check(call('chat_channels',sid,{'channels':rooms,'expectedChannels':rooms})[0]==409,'concurrent channel config rejected')
  # Shared company branding via authenticated image.
  stream=io.BytesIO();Image.new('RGBA',(640,160),(0,0,0,0)).save(stream,format='PNG')
  logo=upload(sid,owner,'logo.png',stream.getvalue(),mime='image/png')
  check(call('workspace_branding',sid,{'name':'Empresa X','logoFileId':logo['id']},b['token'])[0]==403,'branding owner only')
  ok('workspace_branding',sid,{'name':'Empresa X','logoFileId':logo['id']})
  check(ok('state',sid,token=b['token'])['branding']=={'name':'Empresa X','logoFileId':logo['id']},'branding visible to members')
  check(call('workspace_branding',sid,{'name':'X','logoFileId':file['id']})[0]==400,'cannot expose private file as logo')
  check(call('file_trash',sid,{'id':logo['id']},b['token'])[0]==409,'active company logo protected')
  # Manager real timestamps, assigned worker versus completion actor, no client spoof.
  st,r=mutate(sid,a['token'],'task',{'title':'Campanha','assigneeId':b['id'],'status':'doing','workStartedAt':'2000-01-01T00:00:00Z'})
  t=r['item'];check(st==200 and t['workStartedAt'].startswith(time.strftime('%Y-%m-%d',time.gmtime())),'actual server work start timestamp')
  result=ok('task_complete',sid,{'id':t['id']},a['token'])['item']
  check(result['completedBy']==a['id'] and result['completedAssigneeId']==b['id'] and 'completedAt' in result,'completion actor vs assignee')
  check(call('manager_report&days=7',sid,token=a['token'])[0]==403,'manager report owner-only')
  report=ok('manager_report&days=7',sid)
  ranks={x['id']:x for x in report['members']}
  check(report['totals']['done']==1 and report['totals']['completedInPeriod']==1 and ranks[b['id']]['completedInPeriod']==1 and ranks[a['id']]['completedBy']==1 and len(report['daily'])==7,'manager counts and per-member attribution')
  check(report['totals']['avgElapsedHours'] is not None and report['totals']['avgFlowHours'] is not None,'real timings available')
  check('hash' not in str(report) and a['token'] not in str(report),'manager report excludes credentials')
  print(f'{n}/{n} restricted chat, branding and management checks passed')
 finally:p.terminate();p.wait()
