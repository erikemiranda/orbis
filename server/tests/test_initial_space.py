#!/usr/bin/env python3
"""Fresh local installations: authenticated, persistent first-run space and isolated profiles."""
from pathlib import Path
import os, hashlib, json, secrets, socket, subprocess, tempfile, time
from urllib.request import Request, urlopen
from urllib.error import HTTPError
ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp); data=d/'data';data.mkdir(); cfg=d/'config.php'
    token=secrets.token_urlsafe(32); token2=secrets.token_urlsafe(32)
    cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data','initial_space_name'=>'Pessoal'];")
    with socket.socket() as sock:
        sock.bind(('127.0.0.1',0)); port=sock.getsockname()[1]
    url=f'http://127.0.0.1:{port}/api.php?action='
    p=subprocess.Popen([os.environ.get('PHP','php'),'-n','-S',f'127.0.0.1:{port}','-t',str(ROOT/'public')],env={**os.environ,'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    def get(action, auth=None, body=None):
        h={} if auth is None else {'Authorization':'Bearer '+auth}
        if body is not None:h['Content-Type']='application/json'
        r=Request(url+action,headers=h,data=None if body is None else json.dumps(body).encode())
        try:
            with urlopen(r,timeout=5) as f: return f.status,json.load(f)
        except HTTPError as e:return e.code,json.load(e)
    try:
        for i in range(100):
            try: code,_=get('session'); break
            except OSError:time.sleep(.05)
        assert code==401 and not (data/'index.json').exists()
        assert get('session',token2)[0]==401 and not (data/'index.json').exists()
        code,s=get('session',token);assert code==200 and len(s['spaces'])==1 and s['spaces'][0]['name']=='Pessoal'
        sid=s['spaces'][0]['id'];assert get('session',token)[1]['spaces']==s['spaces']
        assert get('mutate&space='+sid,token,{'entity':'task','op':'upsert','item':{'title':'Teste local'}})[0]==200
        assert get('widget_tasks&space='+sid,token)[1]['tasks'][0]['title']=='Teste local'
        assert get('state&space='+sid,token2)[0]==401
        assert get('space_delete',token,{'spaceId':sid,'confirm':True})[0]==409
        assert token not in (data/'index.json').read_text()
        print('PASS local first-run authenticated; default space stable; task visible via widget; profile isolated.')
    finally:p.terminate();p.wait()
