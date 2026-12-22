#!/usr/bin/env python3
"""Isolated actual PHP API tests for scoped members, identity and assignments."""
from pathlib import Path
import json,os,secrets,socket,subprocess,tempfile,time,hashlib
from urllib.request import Request,urlopen
from urllib.error import HTTPError
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp);data=d/'data';data.mkdir();cfg=d/'config.php';own=secrets.token_urlsafe(32)
    cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(own.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data','initial_space_name'=>'Pessoal'];")
    with socket.socket() as sock:sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
    p=subprocess.Popen([os.environ.get('PHP','php'),'-n','-S',f'127.0.0.1:{port}','-t',str(ROOT/'public')],env={**os.environ,'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    base=f'http://127.0.0.1:{port}/api.php?action='
    count=0
    def call(action,token=own,space='',body=None):
        h={'Authorization':'Bearer '+token}
        if body is not None:h['Content-Type']='application/json'
        r=Request(base+action+('&space='+space if space else ''),headers=h,data=None if body is None else json.dumps(body).encode())
        try:
            with urlopen(r,timeout=5) as f:return f.status,json.load(f)
        except HTTPError as e:return e.code,json.load(e)
    def ok(action,token=own,space='',body=None):
        c,r=call(action,token,space,body)
        assert c in (200,201), (action,c,r)
        return r
    def check(b,msg):
        global count
        assert b,msg
        count+=1;print('PASS',msg)
    def invite(space,role,label):return ok('space_token',body={'spaceId':space,'role':role,'label':label})
    def change(space,token,entity,item,op='upsert'):return call('mutate',token,space,{'entity':entity,'op':op,'item':item})
    try:
        for i in range(100):
            try:s=ok('session');break
            except OSError:time.sleep(.05)
        check(s['profile']=={'id':'owner','name':'','avatar':'initials','position':'','company':''},'fresh owner profile')
        personal=s['spaces'][0]['id']
        team=ok('space_create',body={'name':'Equipe de teste','kind':'team'})['space']['id']
        other=ok('space_create',body={'name':'Outro time','kind':'team'})['space']['id']
        a=invite(team,'write','Convite A');b=invite(team,'write','Convite B');read=invite(team,'read','Leitor');foreign=invite(other,'write','Fora')
        check(ok('session',a['token'])['profile']['id']==a['id'] and ok('session',a['token'])['spaces'][0]['id']==team,'invite identity stable/scoped')
        check(call('team_members',a['token'],personal)[0]==403 and call('state',a['token'],other)[0]==403,'cross workspace denied')
        check(call('space_token',a['token'],body={'spaceId':team,'role':'write'})[0]==403,'member cannot invite')
        check(call('profile_update',a['token'],body={'name':'Aline','avatar':'leaf','id':b['id']})[0]==200 and ok('session',b['token'])['profile']['name']=='','cannot modify other profile')
        ok('profile_update',own,body={'name':'Admin','avatar':'planet'})
        ok('profile_update',b['token'],body={'name':'Bruno','avatar':'star'})
        ok('profile_update',read['token'],body={'name':'Leitor','avatar':'sun'})
        check(call('profile_update',a['token'],body={'name':'Aline','avatar':'<svg>'})[0]==400,'avatar allowlist')
        roster=ok('team_members',a['token'],team)['members']
        check(len(roster)==4 and not any('token' in x or 'hash' in x for x in roster) and {x['name'] for x in roster}=={'Admin','Aline','Bruno','Leitor'},'roster only team, no credentials')
        c,m=change(team,a['token'],'message',{'text':'Olá equipe','authorId':b['id'],'authorName':'Falso','authorAvatar':'flame'})
        msg=m['item'];check(c==200 and msg['authorId']==a['id'] and msg['authorName']=='Aline' and msg['authorAvatar']=='leaf','server attributes chat author, ignores spoof')
        check(change(team,b['token'],'message',{'id':msg['id'],'text':'Alterado'})[0]==403,'member cannot alter others message')
        check(change(team,b['token'],'message',{'id':msg['id']},'delete')[0]==403,'member cannot delete others message')
        check(change(team,read['token'],'message',{'text':'x'})[0]==403,'read-only cannot chat')
        c,r=change(team,a['token'],'task',{'title':'Projeto','assigneeId':b['id'],'createdBy':foreign['id'],'assigneeName':'Falso'})
        t=r['item'];check(c==200 and t['createdBy']==a['id'] and t['createdByName']=='Aline' and t['assigneeId']==b['id'] and t['assigneeName']=='Bruno','task attribution and assignment from roster')
        check(change(team,b['token'],'task',{'id':t['id'],'assigneeId':foreign['id']})[0]==400,'foreign assignee rejected')
        check(change(team,b['token'],'task',{'id':t['id'],'assigneeId':read['id']})[0]==400,'read-only assignee rejected')
        c,r=change(team,b['token'],'task',{'id':t['id'],'title':'Editada','createdBy':b['id']})
        check(c==200 and r['item']['createdBy']==a['id'] and r['item']['assigneeId']==b['id'],'editing preserves original creator and responsible')
        check(ok('state',b['token'],team)['messages'][0]['authorName']=='Aline','other member sees chat')
        done=ok('task_complete',b['token'],team,{'id':t['id']})['item'];check(done['createdBy']==a['id'] and done['assigneeId']==b['id'] and done['status']=='done','widget completion preserves attribution')
        prior=ok('state',a['token'],team)['revision'];ok('profile_update',b['token'],body={'name':'B. Silva','avatar':'moon'})
        check(ok('state',a['token'],team)['revision']>prior and any(x['name']=='B. Silva' for x in ok('team_members',a['token'],team)['members']),'profile change increments scope revision')
        ok('space_token_revoke',body={'id':b['id']});check(call('session',b['token'])[0]==401 and call('widget_session',b['token'])[0]==401,'revocation denies former member')
        check(any(x['id']==b['id'] and not x['active'] for x in ok('team_members',a['token'],team)['members']),'historical member remains labeled inactive')
        check(change(team,a['token'],'task',{'title':'Não atribuir a revogado','assigneeId':b['id']})[0]==400,'new assignment to revoked member denied')
        check(change(team,own,'message',{'id':msg['id']},'delete')[0]==200,'owner moderation delete')
        check(own not in (data/'index.json').read_text() and a['token'] not in (data/'index.json').read_text(),'secret tokens never in catalog')
        print(f'{count}/{count} team integration checks passed')
    finally:p.terminate();p.wait()
