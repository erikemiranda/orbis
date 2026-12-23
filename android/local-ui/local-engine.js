'use strict';
/* Bundled local workspace only. Never fetches networks, never sees pairing credentials.
 * Native persists a single encrypted, revision-checked catalog and independently authenticated file chunks. */
(() => {
  const T=window.OrbisI18n.t;
const native=window.OrbisLocalNative;
if(!native) return;
// In portrait the drawer overlays the toolbar itself. Provide the same
// toggle within the drawer so closing never requires tapping behind it.
const drawerHeader=document.getElementById('workspace-brand-sidebar');
if(drawerHeader&&!document.getElementById('android-drawer-close')){
 const close=document.createElement('button');close.id='android-drawer-close';close.type='button';close.className='icon android-drawer-close';close.textContent='×';close.setAttribute('aria-label',T("Recolher navegação"));close.title=T("Recolher navegação");
 close.addEventListener('click',()=>document.getElementById('menu')?.click());drawerHeader.appendChild(close);
}
const LOCAL_TOKEN='orbis-device-local-session', CHUNK=256*1024, MAX_FILE=100*1024*1024;
const collections={note:'notes',task:'tasks',event:'events',message:'messages',folder:'folders',board:'boards',boardItem:'boardItems'};
const now=()=>new Date().toISOString(), uuid=()=>crypto.randomUUID?crypto.randomUUID():[...crypto.getRandomValues(new Uint8Array(16))].map(b=>b.toString(16).padStart(2,'0')).join(''), clone=x=>JSON.parse(JSON.stringify(x)), fail=(message,status=400)=>{throw Object.assign(new Error(message),{status})};
const id=v=>{if(typeof v!=='string'||!/^[A-Za-z0-9_-]{16,80}$/.test(v))fail(T("Identificador inválido."));return v};
const text=(v,max,required=false)=>{if(typeof v!=='string'||v.length>max||(required&&!v.trim()))fail(T("Confira os campos e seus limites."));return v};
const one=(v,list)=>{if(!list.includes(v))fail(T("Valor inválido."));return v};
const num=(v,min,max)=>{if(typeof v!=='number'||!Number.isFinite(v)||v<min||v>max)fail(T("Número inválido."));return v};
const sha=v=>{if(typeof v!=='string'||!/^[a-f0-9]{64}$/.test(v))fail(T("SHA-256 inválido."));return v};
const active=x=>!x.deletedAt, find=(a,i)=>a.find(x=>x.id===i), snap=x=>({title:String(x?.title||''),body:String(x?.body||''),links:[...new Set(x?.links||[])].sort()});
const defaults={note:{title:'',body:'',links:[]},task:{title:'',description:'',status:'todo',priority:'normal',startDate:'',dueDate:'',startTime:'',dueTime:'',noteId:'',project:'',recurrence:'none',parentId:'',order:0,kanbanColumnId:'todo',assigneeId:''},event:{title:'',start:'',end:'',notes:'',taskId:'',noteId:''},message:{text:'',fileIds:[],channelId:'general'},folder:{name:'',parentId:''},board:{title:''},boardItem:{boardId:'',fileId:'',kind:'text',text:'',x:0,y:0,w:200,h:120,z:0}};
const columns=()=>[{id:'todo',title:'A fazer',kind:'todo'},{id:'doing',title:'Em andamento',kind:'doing'},{id:'done',title:'Concluído',kind:'done'}];
function state(space){return {revision:0,space,notes:[],tasks:[],events:[],messages:[],folders:[],files:[],boards:[],boardItems:[],aiMessages:[],kanbanColumns:columns(),kanbanColumnColors:{},chatChannels:[{id:'general',title:'Meus lembretes',memberIds:[],restricted:false}],branding:{name:'',logoFileId:''}}}
function migration(legacy){
 const d={schema:1,revision:0,profile:legacy.profile||{},states:{},drafts:{},preferences:{},uploads:{},quotaBytes:2*1024**3,warningBytes:128*1024**2};
 if(!d.profile.id)d.profile.id=uuid();if(!d.profile.avatar)d.profile.avatar='initials';
 for(const p of legacy.projects||[]){
  const sp={id:id(p.id),name:p.name,kind:p.kind,createdAt:now()},s=state(sp),stamp=now();d.states[sp.id]=s;d.drafts[sp.id]={};
  for(const n of p.notes||[])s.notes.push({id:id(n.id),title:n.title||'Sem título',body:n.detail||'',links:[],createdAt:stamp,updatedAt:stamp});
  for(const t of p.tasks||[])s.tasks.push({...defaults.task,id:id(t.id),title:t.title,description:t.detail||'',status:t.status||'todo',kanbanColumnId:t.status||'todo',dueDate:t.date||'',createdAt:stamp,updatedAt:stamp});
  for(const e of p.events||[])s.events.push({...defaults.event,id:id(e.id),title:e.title,notes:e.detail||'',start:e.date+'T12:00:00',end:e.date+'T12:00:00',createdAt:stamp,updatedAt:stamp});
  d.preferences['auto:'+sp.id]=p.noteAutosave===false?'off':'on';
  for(const [key,n] of Object.entries(p.noteDrafts||{})){let old=find(s.notes,key);d.drafts[sp.id][id(key)]={schema:1,space:sp.id,id:key,base:snap(old),value:{title:n.title||'',body:n.detail||'',links:[]},at:Date.now()};if(!old)d.preferences['ids:'+sp.id]=JSON.stringify([...JSON.parse(d.preferences['ids:'+sp.id]||'[]'),key])}
 }
 if(!Object.keys(d.states).length){const sp={id:uuid(),name:T('Pessoal'),kind:'personal',createdAt:now()};d.states[sp.id]=state(sp);d.drafts[sp.id]={}}
 d.defaultSpaceId=Object.keys(d.states)[0];return d;
}
let db;
function load(){if(db)return db;let raw=native.readCatalog();if(raw==='!')fail(T("Não foi possível abrir o catálogo protegido. Nenhum dado foi substituído."),500);if(raw){db=JSON.parse(raw);if(db.schema!==1||!db.states||!db.drafts||!db.preferences)fail(T("Catálogo local inválido."),500);return db}
 const original=native.readLegacy();if(!original||original==='!')fail(T("Não foi possível abrir os dados pessoais. Nada será substituído."),500);
 const d=migration(JSON.parse(original));if(!native.commitCatalog(-1,JSON.stringify(d)))fail(T("Não foi possível preparar o workspace. Seus dados anteriores foram mantidos."),500);db=d;return db}
function transact(fn){const old=load(),d=clone(old),result=fn(d);d.revision=old.revision+1;if(!native.commitCatalog(old.revision,JSON.stringify(d)))fail(T("Não foi possível gravar neste aparelho. Os dados anteriores permanecem protegidos."),507);db=d;return result}
function scope(d,space){id(space);const s=d.states[space];if(!s||s.space.id!==space)fail(T("Espaço local não encontrado."),404);return s}
function actor(d){return d.profile}
function ref(s,key,v,required=false,historical=''){if(v===''){if(required)fail(T("Escolha um registro."));return ''}id(v);const item=find(s[key],v);if(!item||(!active(item)&&historical!==v))fail(T("Registro relacionado indisponível."),404);return v}
function refs(s,key,values,max,historical=[]){if(!Array.isArray(values)||values.length>max)fail(T("Referências inválidas."));return [...new Set(values.map(v=>ref(s,key,v,true,historical.includes(v)?v:'')))]}
function cycle(s,key,rid,parent){const seen=new Set([rid]);while(parent){if(seen.has(parent))fail(T("Referência circular."));seen.add(parent);parent=find(s[key],parent)?.parentId||''}}
function date(v){if(v!==''&&(!/^\d{4}-\d{2}-\d{2}$/.test(v)||!Number.isFinite(Date.parse(v))||new Date(v).toISOString().slice(0,10)!==v))fail(T("Data inválida."));return v}
function time(v){return v===''?v:/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(v)?v:fail(T("Horário inválido."))}
function datetime(v){if(typeof v!=='string'||v.length>32||!Number.isFinite(Date.parse(v)))fail(T("Data e hora inválidas."));return new Date(v).toISOString()}
function bump(s){s.revision++}
function mutation(d,s,body){
 const {entity,op='upsert',item={}}=body,key=collections[entity];if(!key)fail(T("Ferramenta não disponível localmente."),403);const rid=id(item.id),a=s[key],i=a.findIndex(x=>x.id===rid),old=a[i],stamp=now(),me=actor(d);
 if(op==='delete'||op==='restore'){if(!old)fail(T("Registro não encontrado."),404);
  if(op==='delete'&&entity==='folder'&&(s.folders.some(x=>active(x)&&x.parentId===rid)||s.files.some(x=>active(x)&&x.folderId===rid)))fail(T("Esvazie a pasta antes de removê-la."));
  if(op==='restore'&&entity==='folder'){ref(s,'folders',old.parentId||'');cycle(s,'folders',rid,old.parentId)}
  if(op==='restore'&&entity==='task'&&old.parentId&&!s.tasks.some(x=>x.id===old.parentId&&active(x)))old.parentId='';
  if(op==='delete')old.deletedAt=stamp;else delete old.deletedAt;old.updatedAt=stamp;bump(s);return {item:old,revision:s.revision}}
 if(op!=='upsert')fail(T("Operação inválida."));if(old?.deletedAt)fail(T("Registro na lixeira."),409);
 if('expectedNoteAbsent'in body&&(entity!=='note'||body.expectedNoteAbsent!==true||'expectedNote'in body))fail(T("Condição de criação inválida."));
 if(entity==='note'){if(body.expectedNoteAbsent===true&&old)fail(T("Outra versão encontrada."),409);if(body.expectedNote&&(!old||JSON.stringify(snap(old))!==JSON.stringify(snap(body.expectedNote))))fail(T("Outra versão encontrada."),409)}
 if(!old&&a.length>=10000)fail(T("Limite local de registros."),507);
 let r={id:rid,...defaults[entity]};for(const k of Object.keys(defaults[entity])){if(old&&k in old)r[k]=old[k];if(k in item)r[k]=item[k]}
 r.createdAt=old?.createdAt||stamp;r.updatedAt=stamp;
 if(entity==='note'&&!String(r.title||'').trim())r.title=T('Sem título');if(['note','task','event','board'].includes(entity))r.title=text(r.title,240,true);
 switch(entity){
 case 'note':r.body=text(r.body,262144);r.links=refs(s,'notes',r.links,300,old?.links);if(r.links.includes(rid))fail(T("Uma nota não pode referenciar a si mesma."));break;
 case 'task':r.description=text(r.description,65536);r.priority=one(r.priority,['low','normal','high']);r.recurrence=one(r.recurrence,['none','daily','weekly','monthly']);r.startDate=date(r.startDate);r.dueDate=date(r.dueDate);r.startTime=time(r.startTime);r.dueTime=time(r.dueTime);if(r.startDate&&r.dueDate&&(r.startDate>r.dueDate||r.startDate===r.dueDate&&r.startTime&&r.dueTime&&r.startTime>r.dueTime)||r.startTime&&!r.startDate||r.dueTime&&!r.dueDate)fail(T("Datas ou horários inválidos."));r.noteId=ref(s,'notes',r.noteId,false,old?.noteId);r.parentId=ref(s,'tasks',r.parentId,false,old?.parentId);cycle(s,'tasks',rid,r.parentId);r.project=text(r.project,240);r.order=num(r.order,-1e9,1e9);let column=s.kanbanColumns.find(c=>c.id===r.kanbanColumnId);if(!column||('status'in item&&!('kanbanColumnId'in item)&&column.kind!==item.status))column=s.kanbanColumns.find(c=>c.kind===r.status);if(!column)fail(T("Coluna inválida."));r.kanbanColumnId=column.id;r.status=column.kind;r.createdBy=old?.createdBy||me.id;r.createdByName=old?.createdByName||me.name||'Você';r.createdByAvatar=old?.createdByAvatar||me.avatar;if(r.assigneeId&&r.assigneeId!==me.id)fail(T("Somente o perfil local está disponível."));if(r.assigneeId){r.assigneeName=me.name;r.assigneeAvatar=me.avatar}if(old?.recurrenceNextId)r.recurrenceNextId=old.recurrenceNextId;break;
 case 'event':r.start=datetime(r.start);r.end=datetime(r.end||r.start);if(r.end<r.start)fail(T("Fim anterior ao início."));r.notes=text(r.notes,65536);r.noteId=ref(s,'notes',r.noteId,false,old?.noteId);r.taskId=ref(s,'tasks',r.taskId,false,old?.taskId);break;
 case 'folder':r.name=text(r.name,180,true);if(/[\\/]/.test(r.name)||['.','..'].includes(r.name))fail(T("Nome inválido."));r.parentId=ref(s,'folders',r.parentId);cycle(s,'folders',rid,r.parentId);break;
 case 'boardItem':r.boardId=ref(s,'boards',r.boardId,true);r.fileId=ref(s,'files',r.fileId,r.kind==='image',old?.fileId);r.kind=one(r.kind,['text','image']);r.text=text(r.text,32768);if(r.kind==='image'&&!/^image\/(jpeg|png|webp|gif|bmp|avif)$/.test(find(s.files,r.fileId)?.mime||''))fail(T("Selecione uma imagem compatível."));for(const k of ['x','y','z'])num(r[k],-1e6,1e6);for(const k of ['w','h'])num(r[k],1,100000);break;
 case 'message':r.text=text(r.text,65536);r.fileIds=refs(s,'files',r.fileIds,100,old?.fileIds);if(!r.text.trim()&&!r.fileIds.length)fail(T("Mensagem vazia."));if(!s.chatChannels.some(c=>c.id===r.channelId))fail(T("Sala inexistente."));r.authorId=me.id;r.authorName=me.name||'Você';r.authorAvatar=me.avatar;break;
 }
 if(i>=0)a[i]=r;else a.push(r);bump(s);return {item:r,revision:s.revision};
}
function addDate(value,kind){if(!value)return '';let d=new Date(value+'T12:00:00Z');if(kind==='daily')d.setUTCDate(d.getUTCDate()+1);if(kind==='weekly')d.setUTCDate(d.getUTCDate()+7);if(kind==='monthly'){let day=d.getUTCDate();d.setUTCDate(1);d.setUTCMonth(d.getUTCMonth()+1);let last=new Date(Date.UTC(d.getUTCFullYear(),d.getUTCMonth()+1,0)).getUTCDate();d.setUTCDate(Math.min(day,last))}return d.toISOString().slice(0,10)}
function complete(d,s,b){let old=find(s.tasks,id(b.id)),done=s.kanbanColumns.find(c=>c.kind==='done');if(!old&&!b.item)fail(T("Tarefa não encontrada."),404);const out=mutation(d,s,{entity:'task',item:{...(b.item||{}),id:b.id,status:'done',kanbanColumnId:done.id}});let r=out.item;if(r.recurrence!=='none'&&!r.recurrenceNextId&&(r.startDate||r.dueDate)){let next=mutation(d,s,{entity:'task',item:{...r,id:uuid(),status:'todo',kanbanColumnId:s.kanbanColumns.find(c=>c.kind==='todo').id,startDate:addDate(r.startDate,r.recurrence),dueDate:addDate(r.dueDate,r.recurrence)}});r.recurrenceNextId=next.item.id}return out}
function used(d){return Object.values(d.states).reduce((n,s)=>n+s.files.reduce((t,f)=>t+f.bytes,0),0)+Object.values(d.uploads).reduce((n,u)=>n+u.bytes,0)}
function storage(d){let n=used(d);return {quotaBytes:d.quotaBytes,usedBytes:n,freeBytes:Math.max(0,d.quotaBytes-n),warningBytes:d.warningBytes,warning:d.quotaBytes-n<d.warningBytes}}
const base64=bytes=>{let s='';for(let i=0;i<bytes.length;i+=16384)s+=String.fromCharCode(...bytes.subarray(i,i+16384));return btoa(s)};
const un64=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0));
const hash=b=>new StreamSHA256().update(b).hex();
function uploadMeta(s,b){const bytes=num(b.bytes,0,MAX_FILE),filename=text(b.filename,240,true);if(!Number.isInteger(bytes)||/[\\/\x00-\x1f]/.test(filename)||['.','..'].includes(filename))fail(T("Arquivo inválido."));const mime=text(b.mime,120,true);if(!/^[\w.+-]+\/[\w.+-]+$/.test(mime))fail(T("Tipo inválido."));return {bytes,filename,mime,sha256:sha(b.sha256),folderId:ref(s,'folders',b.folderId||''),channelId:b.channelId||'',chunkSize:CHUNK,totalChunks:Math.max(1,Math.ceil(bytes/CHUNK))}}
async function request(action,{method='GET',body={},query={},space='',raw=false,signal,headers={}}={}){
 if(signal?.aborted)throw new DOMException(T("Cancelado"),'AbortError');
 const d=load(),s=space?scope(d,space):null;
 if(method==='GET'){
  if(action==='session')return {role:'owner',spaces:Object.values(d.states).map(s=>clone(s.space)),profile:clone(d.profile),storage:storage(d),ai:{localAvailable:false,onlineAvailable:false}};
  if(!s)fail(T("Escolha um espaço."));
  if(action==='state')return clone(s);
  if(action==='team_members')return {members:[{...d.profile,role:'owner',active:true}]};
  if(action==='pending_imports')return {imports:Object.values(d.uploads).filter(u=>u.space===space).map(u=>({id:u.id,filename:u.filename,bytes:u.bytes,received:u.received.length,totalChunks:u.totalChunks}))};
  if(action==='download'){
   const f=find(s.files,id(query.id));if(!f||f.deletedAt)fail(T("Arquivo indisponível."),404);
   let index=0;const stream=new ReadableStream({pull(controller){if(signal?.aborted){controller.error(new DOMException(T("Cancelado"),'AbortError'));return}if(index>=f.totalChunks){controller.close();return}try{let chunk=native.readChunk(f.id,index++);if(chunk===null||chunk==='!')fail(T("Arquivo incompleto."),500);controller.enqueue(un64(chunk))}catch(e){controller.error(e)}}});
   return new Response(stream,{headers:{'Content-Type':f.mime,'Content-Length':String(f.bytes)}});
  }
  fail(T("Recurso não disponível no modo pessoal."),403);
 }
 if(method!=='POST')fail(T("Método inválido."),405);
 if(action==='upload_chunk'){
  if(!s)fail(T("Escolha um espaço."));const u=d.uploads[id(query.uploadId)];if(!u||u.space!==space)fail(T("Envio inexistente."),404);let index=Number(query.index);if(!Number.isInteger(index)||index<0||index>=u.totalChunks)fail(T("Parte inválida."));
  const bytes=new Uint8Array(await body.arrayBuffer());if(bytes.length!==Math.min(CHUNK,u.bytes-index*CHUNK)||hash(bytes)!==headers['X-Content-SHA256'])fail(T("Conteúdo da parte divergente."));
  if(!native.writeChunk(u.id,index,base64(bytes)))fail(T("Não foi possível salvar parte do arquivo."),507);
  return transact(next=>{const up=next.uploads[u.id];if(!up||up.space!==space)fail(T("Envio não encontrado."));if(!up.received.includes(index))up.received.push(index);return {received:up.received}});
 }
 if(action==='upload_finish'){
  const u=d.uploads[id(body.uploadId)];if(!u||u.space!==space||u.received.length!==u.totalChunks)fail(T("Envio incompleto."));
  const h=new StreamSHA256();let size=0;for(let i=0;i<u.totalChunks;i++){const chunk=native.readChunk(u.id,i);if(chunk===null||chunk==='!')fail(T("Arquivo incompleto."));const bytes=un64(chunk);h.update(bytes);size+=bytes.length;if(i%16===15)await new Promise(r=>setTimeout(r,0));if(signal?.aborted)throw new DOMException(T("Cancelado"),'AbortError')}
  if(size!==u.bytes||h.hex()!==u.sha256)fail(T("Hash do original divergente."));
  return transact(next=>{const p=scope(next,space),up=next.uploads[u.id];if(!up)fail(T("Envio inexistente."));const {received,space:ignored,...meta}=up,f={...meta,createdAt:now(),updatedAt:now(),uploadedBy:next.profile.id,uploadedByName:next.profile.name||'Você',uploadedByAvatar:next.profile.avatar};p.files.push(f);delete next.uploads[u.id];bump(p);return {file:f}});
 }
 let purge='';
 const out=transact(next=>{
  const p=space?scope(next,space):null;
  if(action==='profile_update'){const profile={id:next.profile.id,name:text(body.name,80,true).trim(),position:text(body.position||'',120),company:text(body.company||'',160),avatar:one(body.avatar,['initials','planet','star','moon','leaf','cat','fox','bird','lightning','flame','wave','gem','sun']),avatarImage:text(body.avatarImage||'',65536)};if(profile.avatarImage&&(!/^\/9j\/[A-Za-z0-9+/]+={0,2}$/.test(profile.avatarImage)||!atob(profile.avatarImage).endsWith('\xff\xd9')))fail(T("Imagem inválida."));next.profile=profile;return {profile}}
  if(action==='space_create'){if(Object.keys(next.states).length>=128)fail(T("Limite de espaços."));const sp={id:uuid(),name:text(body.name,180,true),kind:one(body.kind,['personal','project','work']),createdAt:now()};next.states[sp.id]=state(sp);next.drafts[sp.id]={};return {space:sp}}
  if(action==='space_delete'){const target=scope(next,body.spaceId);if(body.confirm!==true||body.spaceId===next.defaultSpaceId||Object.values(collections).some(k=>target[k].length)||target.files.length||Object.keys(next.drafts[body.spaceId]||{}).length||Object.values(next.uploads).some(u=>u.space===body.spaceId))fail(T("Somente espaços vazios não padrão podem ser removidos."));delete next.states[body.spaceId];delete next.drafts[body.spaceId];return {}}
  if(action==='storage_config'){next.quotaBytes=num(body.quotaBytes,1024**3,128*1024**3);next.warningBytes=num(body.warningBytes,0,next.quotaBytes);if(next.quotaBytes<used(next))fail(T("Cota inferior aos dados existentes."));return {storage:storage(next)}}
  if(!p)fail(T("Escolha um espaço."));
  if(action==='mutate')return mutation(next,p,body);
  if(action==='task_complete')return complete(next,p,body);
  if(action==='workspace_branding'){p.branding={name:text(body.name||'',180),logoFileId:ref(p,'files',body.logoFileId||'')};bump(p);return {branding:p.branding}}
  if(action==='kanban_columns'){
   if(body.expectedColumns&&JSON.stringify(p.kanbanColumns)!==JSON.stringify(body.expectedColumns))fail(T("Colunas alteradas."),409);
   const cs=body.columns;if(!Array.isArray(cs)||cs.length<3||cs.length>60)fail(T("Use entre 3 e 60 colunas."));const ids=new Set(),kinds=new Set();
   const newCols=cs.map(c=>{const cid=['todo','doing','done'].includes(c.id)?c.id:id(c.id);if(ids.has(cid))fail(T("Coluna duplicada."));ids.add(cid);kinds.add(one(c.kind,['todo','doing','done']));return {id:cid,title:text(c.title,160,true),kind:c.kind}});
   if(kinds.size!==3)fail(T("Mantenha uma coluna de cada categoria."));for(const t of p.tasks){let c=newCols.find(v=>v.id===(body.moves?.[t.kanbanColumnId]||t.kanbanColumnId));if(!c)c=newCols.find(v=>v.kind===t.status);if(!c)fail(T("Selecione o destino das tarefas."));t.kanbanColumnId=c.id;t.status=c.kind}p.kanbanColumns=newCols;bump(p);return {columns:newCols}}
  if(action==='kanban_column_color'){const c=p.kanbanColumns.find(c=>c.id===body.columnId);if(!c)fail(T("Coluna inexistente."),404);if(body.expectedTitle!==undefined&&body.expectedTitle!==c.title)fail(T("Coluna alterada."),409);if(body.title)c.title=text(body.title,160,true);if(body.color&&!/^#[a-fA-F0-9]{6}$/.test(body.color))fail(T("Cor inválida."));if(body.color)p.kanbanColumnColors[c.id]=body.color;else delete p.kanbanColumnColors[c.id];bump(p);return {columnId:c.id,color:body.color}}
  if(action==='chat_channels'){const values=body.channels;if(!Array.isArray(values)||!values.length||values.length>40)fail(T("Salas inválidas."));const ids=new Set();p.chatChannels=values.map(c=>{const cid=c.id==='general'?'general':id(c.id);if(ids.has(cid))fail(T("Sala duplicada."));ids.add(cid);return {id:cid,title:text(c.title,100,true),memberIds:[],restricted:false}});if(!ids.has('general'))fail(T("Mantenha a sala geral."));if(p.messages.some(m=>active(m)&&!ids.has(m.channelId||'general')))fail(T("Não remova uma sala com mensagens."));bump(p);return {channels:p.chatChannels}}
  if(action==='discard_import'){const u=next.uploads[id(body.id)];if(!u||u.space!==space||body.confirm!==true)fail(T("Importação não encontrada ou não confirmada."));delete next.uploads[u.id];purge=u.id;return {discarded:true}}
  if(action==='upload_start'){const meta=uploadMeta(p,body);if(meta.channelId&&!p.chatChannels.some(c=>c.id===meta.channelId))fail(T("Sala inexistente."));let u=Object.values(next.uploads).find(u=>u.space===space&&u.filename===meta.filename&&u.sha256===meta.sha256&&u.bytes===meta.bytes&&u.folderId===meta.folderId&&u.channelId===meta.channelId);if(!u){if(used(next)+meta.bytes>next.quotaBytes)fail(T("Limite local de armazenamento atingido."),507);if(Object.keys(next.uploads).length>=128)fail(T("Limite de envios pendentes."),507);u={id:uuid(),space,...meta,received:[]};next.uploads[u.id]=u}return {uploadId:u.id,chunkSize:CHUNK,received:u.received}}
  if(action.startsWith('file_')){const f=find(p.files,id(body.id));if(!f)fail(T("Arquivo inexistente."),404);if(p.branding.logoFileId===f.id&&['file_trash','file_purge'].includes(action))fail(T("Remova a associação do logotipo antes de excluir."),409);if(action==='file_move'&&!f.deletedAt)f.folderId=ref(p,'folders',body.folderId||'');else if(action==='file_trash'&&!f.deletedAt)f.deletedAt=now();else if(action==='file_restore'&&f.deletedAt){delete f.deletedAt;if(f.folderId&&!p.folders.some(x=>x.id===f.folderId&&active(x)))f.folderId=''}else if(action==='file_purge'&&f.deletedAt&&body.confirm===true){p.files=p.files.filter(x=>x.id!==f.id);for(const m of p.messages)if(m.fileIds?.includes(f.id)){m.fileIds=m.fileIds.filter(x=>x!==f.id);m.updatedAt=now()}for(const b of p.boardItems)if(b.fileId===f.id){b.fileId='';b.kind='text';b.text=b.text||'[Imagem excluída]';b.deletedAt=b.deletedAt||now();b.updatedAt=now()}purge=f.id}else fail(T("Operação de arquivo inválida."));f.updatedAt=now();bump(p);return {file:f}}
  fail(T("Recurso não disponível no modo pessoal."),403);
 });
 if(purge)native.deleteChunks(purge);

 return clone(out);
}
function prefGet(key){return load().preferences[key]??null}
function prefSet(key,value){try{return transact(d=>{if(value===null)delete d.preferences[key];else d.preferences[key]=text(value,65536);return true})}catch{return false}}
function draftGet(space,rid){try{scope(load(),space);return JSON.stringify(load().drafts[space]?.[id(rid)]||'')||''}catch{return ''}}
function draftSet(space,rid,json){try{const record=JSON.parse(json);if(record.schema!==1||record.space!==space||record.id!==rid||!Number.isFinite(record.at))return false;for(const r of [record.base,record.value]){text(r.title,240);text(r.body,262144);if(!Array.isArray(r.links)||r.links.length>300||r.links.some(v=>!id(v)))return false}return transact(d=>{scope(d,space);(d.drafts[space]??={})[id(rid)]=record;return true})}catch{return false}}
function draftDelete(space,rid){try{return transact(d=>{scope(d,space);delete d.drafts[space]?.[id(rid)];return true})}catch{return false}}
window.OrbisLocalAPI={request,prefGet,prefSet,localIds(space){const d=load(),s=scope(d,space),saved=JSON.parse(prefGet('ids:'+space)||'[]');return [...new Set([...saved,...Object.keys(d.drafts[space]||{}).filter(id=>!find(s.notes,id))])]},token:LOCAL_TOKEN,chunkSize:CHUNK};
window.MirandeskAndroid={
 getAppLocale:()=>native.getAppLocale?.()||window.OrbisI18n.code,setAppLocale:value=>native.setAppLocale?.(value),restoreSession:()=>LOCAL_TOKEN,rememberSession(){},sessionReady(){},storeNoteDraft:(token,space,rid,json)=>token===LOCAL_TOKEN&&draftSet(space,rid,json),readNoteDraft:(token,space,rid)=>token===LOCAL_TOKEN?draftGet(space,rid):'',deleteNoteDraft:(token,space,rid)=>token===LOCAL_TOKEN&&draftDelete(space,rid),
 downloadFile:(space,rid,name,token)=>{try{if(token!==LOCAL_TOKEN)return false;const f=find(scope(load(),space).files,id(rid));return !!f&&!f.deletedAt&&native.exportFile(f.id,f.filename,f.mime,f.bytes,f.totalChunks,f.sha256)}catch{return false}},
 openInternalBrowser:(url)=>native.openBrowser(url),connectComputer:()=>native.connectComputer(),checkPublicUpdate:()=>native.checkUpdate(),closeLocal:()=>native.closeLocal()
};
})();
