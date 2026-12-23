import os,sys,tempfile,pathlib,secrets,socket,subprocess,time,hashlib,json,urllib.request,urllib.error
root=pathlib.Path(__file__).resolve().parents[2];php=os.environ.get('PHP','php');lib=os.environ.get('LD_LIBRARY_PATH','')
for app in [root.name]:
 with tempfile.TemporaryDirectory() as td:
  d=pathlib.Path(td);(d/'data').mkdir();token=secrets.token_urlsafe(32);cfg=d/'config.php';cfg.write_text("<?php return ['token_sha256'=>'"+hashlib.sha256(token.encode()).hexdigest()+"','data_dir'=>__DIR__.'/data','initial_space_name'=>'Test'];")
  with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
  p=subprocess.Popen([str(php),'-n','-S',f'127.0.0.1:{port}','-t',str(root/'server/public')],env={**os.environ,'LD_LIBRARY_PATH':str(lib),'MIRANDESK_CONFIG':str(cfg),'ORBIS_CONFIG':str(cfg)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  def call(action,space='',body=None):
   q='?action='+action+('&space='+space if space else '');r=urllib.request.Request(f'http://127.0.0.1:{port}/api.php'+q,data=None if body is None else json.dumps(body).encode(),headers={'Authorization':'Bearer '+token,'Content-Type':'application/json'})
   try:
    with urllib.request.urlopen(r,timeout=3) as f:return f.status,json.load(f)
   except urllib.error.HTTPError as e:return e.code,json.load(e)
  try:
   for _ in range(60):
    try:st,ss=call('session');break
    except OSError:time.sleep(.07)
   if not ss['spaces']:call('space_create',body={'name':'Test','kind':'personal'});_,ss=call('session')
   sp=ss['spaces'][0]['id'];mut=lambda item,base=None:call('mutate',sp,{'entity':'note','op':'upsert','item':item,**({'expectedNote':base} if base is not None else {})})
   st,x=mut({'title':'A','body':'first','links':[]});item=x['item'];base={i:item[i] for i in ['title','body','links']}
   st,x=mut({'id':item['id'],'title':'A','body':'second','links':[]},base);assert st==200,(app,x)
   st,x=mut({'id':item['id'],'title':'A','body':'would overwrite','links':[]},base);assert st==409,(app,x)
   _,state=call('state',sp);assert state['notes'][0]['body']=='second'
   print('PASS',app,'atomic CAS rejects stale concurrent write and preserves committed body')
  finally:p.terminate();p.wait()
