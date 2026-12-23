'use strict';
(() => {
  const $ = id => document.getElementById(id);
  const el = (tag, cls='', text='') => {const n=document.createElement(tag);if(cls)n.className=cls;if(text!==''&&text!=null)n.textContent=String(text);return n};
  const append=(parent,...nodes)=>{for(const n of nodes)if(n!=null)parent.append(typeof n==='string'?document.createTextNode(n):n);return parent};
  const box=(cls,...nodes)=>append(el('div',cls),...nodes);
  const btn=(title,fn,cls='subtle',label='')=>{let b=el('button',cls,title);b.type='button';if(label){b.title=label;b.setAttribute('aria-label',label)}b.onclick=fn;return b};
  const input=(type,val='',placeholder='')=>{let n=el('input');n.type=type;n.value=val;n.placeholder=placeholder;return n};
  const textarea=(val='',placeholder='')=>{let n=el('textarea');n.value=val;n.placeholder=placeholder;return n};
  const select=(values,val)=>{let n=el('select');values.forEach(v=>{const o=el('option','',v[1]);o.value=v[0];n.append(o)});n.value=val??values[0]?.[0]??'';return n};
  const field=(label,n)=>{let p=el('label','field');p.append(el('span','muted tiny',label),n);return p};
  const row=(...nodes)=>box('row',...nodes);
  const empty=(title,desc,action)=>append(box('empty',el('strong','',title),el('div','',desc)),action);
  const normalId=()=>crypto.randomUUID?crypto.randomUUID():[...crypto.getRandomValues(new Uint8Array(16))].map(b=>b.toString(16).padStart(2,'0')).join('');
  const iso=()=>new Date().toISOString();
  const fmtSize=b=>{if(b==null)return '—';let units=['B','KiB','MiB','GiB','TiB'],v=Number(b)||0,i=0;while(v>=1024&&i<units.length-1){v/=1024;i++}return (i===0?v.toFixed(0):v.toFixed(v>=100?0:1)).replace('.',',')+' '+units[i]};
  const fmtDate=d=>d?new Date(d.length===10?d+'T12:00:00':d).toLocaleDateString('pt-BR',{day:'2-digit',month:'short',year:'numeric'}):'—';
  const localDate=d=>{let a=d.getFullYear(),m=String(d.getMonth()+1).padStart(2,'0'),n=String(d.getDate()).padStart(2,'0');return a+'-'+m+'-'+n};
  const taskWhen=(date,time)=>date?fmtDate(date)+(time?' às '+time:''):'—';
  const today=()=>localDate(new Date());const difference=(a,b)=>Math.round((Date.parse(a+'T00:00:00Z')-Date.parse(b+'T00:00:00Z'))/86400000);
  const statusNames={todo:'A fazer',doing:'Em andamento',done:'Concluído'};
  const prioNames={low:'Baixa',normal:'Normal',high:'Alta'};
  const views=[['home','⌂','Visão geral'],['notes','▤','Notas'],['tasks','☑','Tarefas'],['kanban','▥','Kanban'],['calendar','▦','Calendário'],['timeline','≋','Cronograma'],['chat','◫','Chat'],['team','◎','Equipes'],['manager','▥','Gestão'],['files','▱','Arquivos'],['graph','◎','Rede de notas'],['boards','▧','Referências'],['ai','◇','IA opcional']];
  const titles=Object.fromEntries(views.map(v=>[v[0],v[2]]));
  const S={token:'',session:null,space:'',data:null,view:'home',lastRevision:-1,busy:false,viewEpoch:0,notesQuery:'',taskQuery:'',taskFilter:'all',fileQuery:'',fileSort:'date',fileFolder:'',fileTrash:false,noteId:'',noteDirty:false,calendarMode:'month',calendarDate:new Date(),timelineZoom:31,boardId:'',selectedItem:'',boardPan:{x:40,y:40,k:1},graphPan:{x:30,y:30,k:1},graphQuery:'',chatFiles:[],chatDraft:'',chatChannel:'general',aiDraft:'',aiMode:'off',aiModel:'',aiKey:'',aiContext:{notes:new Set(),tasks:new Set(),files:new Set()},aiJob:null,upload:null,storage:null,urls:new Map(),poll:null,rendering:false,offline:false,members:[],membersAt:0};
  let toastTimeout, recording=null, recordEl;
  const active=(key)=> (S.data?.[key]||[]).filter(n=>!n.deletedAt);
  const find=(key,id)=>(S.data?.[key]||[]).find(n=>n.id===id);
  const canWrite=()=>!S.offline&&(S.session?.role==='owner'||S.session?.role==='write');
  const owner=()=>S.session?.role==='owner';
  const viewAllowed=v=>!!titles[v]&&(v!=='manager'||owner());
  function writeBtn(text,fn,cls='primary',label=''){let b=btn(text,fn,cls,label);b.disabled=!canWrite();return b}
  function notify(msg){$('toast').textContent=String(msg);$('toast').hidden=false;clearTimeout(toastTimeout);toastTimeout=setTimeout(()=>$('toast').hidden=true,4200)}
  function syncState(ok,txt){let d=$('sync');d.className='sync'+(ok?' ok':'');d.replaceChildren(el('i'),document.createTextNode(txt))}
  async function request(action,{method='GET',body,query={},space=S.space,raw=false,signal,headers={}}={}){
    if(S.offline&&method!=='GET')throw Error('O computador está desconectado. As alterações não foram enviadas. Reconecte antes de salvar.');
    let u=new URL('api.php',location.href);u.searchParams.set('action',action);if(space)u.searchParams.set('space',space);Object.entries(query).forEach(([k,v])=>{if(v!==''&&v!=null)u.searchParams.set(k,v)});
    let opts={method,cache:'no-store',headers:{Authorization:'Bearer '+S.token,...headers},signal};
    if(body!==undefined){if(raw)opts.body=body;else{opts.body=JSON.stringify(body);opts.headers['Content-Type']='application/json'}}
    let res=await fetch(u,opts);
    if(!res.ok){let details='';try{let j=await res.json();details=j.error||j.message||''}catch{};if(res.status===401)details='Código inválido ou acesso revogado.';throw Object.assign(new Error(details||'Erro HTTP '+res.status),{status:res.status})}
    if(raw&&method==='GET')return res;
    let j=await res.json();if(j.error)throw new Error(j.error);return j;
  }
  const guarded=fn=>async(...args)=>{try{return await fn(...args)}catch(e){if(e.name!=='AbortError')notify(e.message||'Não foi possível concluir.')}};
  async function refreshSession(){S.session=await request('session',{space:''});S.storage=S.session.storage;updateChrome()}
  async function refreshMembers(sp=S.space,force=false){
    if(!sp||sp!==S.space||(!force&&Date.now()-S.membersAt<8000))return false;
    try{const r=await request('team_members',{space:sp});if(sp!==S.space)return false;const arr=Array.isArray(r.members)?r.members:[];const changed=JSON.stringify(arr)!==JSON.stringify(S.members);S.members=arr;S.membersAt=Date.now();return changed}catch{return false}
  }
  const avatars={initials:'',planet:'🪐',star:'⭐',moon:'🌙',leaf:'🌿',cat:'🐈',fox:'🦊',bird:'🐦',lightning:'⚡',flame:'🔥',wave:'🌊',gem:'💎',sun:'☀️'};
  const roleLabel=role=>role==='owner'?'Proprietário':role==='write'?'Editor':'Leitura';
  const member=id=>S.members.find(m=>m.id===id)||(S.session?.profile?.id===id?{...S.session.profile,role:S.session.role,active:true}:null);
  const validAvatarImage=s=>{if(typeof s!=='string'||s.length>48*1024||s.length<16||s.length%4!==0||!s.startsWith('/9j/')||! /^[A-Za-z0-9+/]+={0,2}$/.test(s))return false;try{return atob(s.slice(-8)).endsWith('\xff\xd9')}catch{return false}};
  function avatarNode(profile={},small=false){let name=(profile.name||'Membro').trim(),initial=(name.split(/\s+/).filter(Boolean).slice(0,2).map(x=>Array.from(x)[0]||'').join('').toUpperCase()||'?');let mark=el('span','team-avatar'+(small?' small':''),avatars[profile.avatar]||initial);mark.title=name;mark.setAttribute('aria-hidden','true');if(validAvatarImage(profile.avatarImage)){const img=el('img','avatar-photo');img.alt='';img.decoding='async';img.src='data:image/jpeg;base64,'+profile.avatarImage;img.onerror=()=>mark.replaceChildren(document.createTextNode(avatars[profile.avatar]||initial));mark.replaceChildren(img)}return mark}
  async function cropAvatarPhoto(file){
    if(!file||file.size<12||file.size>20*1024*1024)throw Error('Escolha uma imagem de até 20 MB.');const b=new Uint8Array(await file.slice(0,16).arrayBuffer());const text=String.fromCharCode(...b),isJPEG=b[0]===255&&b[1]===216&&b[2]===255,isPNG=b[0]===137&&text.slice(1,4)==='PNG',isWebP=text.slice(0,4)==='RIFF'&&text.slice(8,12)==='WEBP',isGIF=text.startsWith('GIF87a')||text.startsWith('GIF89a'),isBMP=text.startsWith('BM'),isAVIF=text.slice(4,8)==='ftyp'&&['avif','avis'].includes(text.slice(8,12));if(!(isJPEG||isPNG||isWebP||isGIF||isBMP||isAVIF))throw Error('Use uma imagem JPEG, PNG, WebP, GIF, BMP ou AVIF.');
    let bitmap,url;try{if(typeof createImageBitmap==='function')bitmap=await createImageBitmap(file);else{url=URL.createObjectURL(file);bitmap=await new Promise((resolve,reject)=>{const img=new Image();img.onload=()=>resolve(img);img.onerror=()=>reject(Error('Imagem inválida.'));img.src=url})}
      const w=bitmap.width,h=bitmap.height;if(!w||!h||w>8192||h>8192||w*h>32000000)throw Error('Imagem muito grande; escolha uma foto menor.');const canvas=document.createElement('canvas');canvas.width=canvas.height=128;const ctx=canvas.getContext('2d');if(!ctx)throw Error('Não foi possível preparar a imagem.');ctx.fillStyle='#ffffff';ctx.fillRect(0,0,128,128);const side=Math.min(w,h);ctx.drawImage(bitmap,(w-side)/2,(h-side)/2,side,side,0,0,128,128);for(const quality of [.88,.72,.55,.4]){const data=canvas.toDataURL('image/jpeg',quality).slice('data:image/jpeg;base64,'.length);if(validAvatarImage(data))return data}throw Error('Não foi possível compactar a foto.');
    }finally{bitmap?.close?.();if(url)URL.revokeObjectURL(url)}
  }
  function profileName(profile={}){return profile.name?.trim()||'Membro'}
  function personBadge(profile={},prefix='',small=true){const roster=profile.id?member(profile.id):null;return box('person-badge',avatarNode({...profile,avatarImage:roster?.active!==false&&roster?.avatarImage||profile.avatarImage},small),el('span','',prefix+profileName(profile)))}
  function taskPeople(t){let creator=t.createdBy?{id:t.createdBy,name:t.createdByName||member(t.createdBy)?.name||'Membro',avatar:t.createdByAvatar||member(t.createdBy)?.avatar}:null;let assigned=t.assigneeId?{id:t.assigneeId,name:t.assigneeName||member(t.assigneeId)?.name||'Membro',avatar:t.assigneeAvatar||member(t.assigneeId)?.avatar}:null;return box('task-people',creator?personBadge(creator,'Criado por '):el('span','person-muted','Criador não registrado'),assigned?personBadge(assigned,'Responsável: '):el('span','person-muted','Sem responsável'))}

  // Native stores this intentionally limited last-synced snapshot encrypted for the paired PC.
  // No chat/files or tokens. Deleted records are excluded; long note bodies are visibly shortened.
  function cacheNativeSnapshot(state){
    if(!window.MirandeskAndroid?.cacheOfflineSnapshot||state?.space?.id!==S.space)return;
    try{
      const clean=(v,limit)=>{const text=typeof v==='string'?v:'';return text.length>limit?text.slice(0,Math.max(0,limit-25))+'\n[Prévia abreviada]':text};
      const shortlist=(xs,n)=>(Array.isArray(xs)?xs:[]).filter(x=>x&&!x.deletedAt).slice().sort((a,b)=>(b.updatedAt||'').localeCompare(a.updatedAt||'')).slice(0,n);
      const snap={space:{id:state.space.id,name:clean(state.space.name,240)},revision:state.revision,
        notes:shortlist(state.notes,60).map(n=>({id:n.id,title:clean(n.title,240),body:clean(n.body,3200),updatedAt:n.updatedAt||''})),
        tasks:shortlist(state.tasks,250).map(t=>({id:t.id,title:clean(t.title,240),status:t.status,dueDate:t.dueDate||'',startDate:t.startDate||'',dueTime:t.dueTime||'',startTime:t.startTime||'',priority:t.priority})),
        events:shortlist(state.events,200).map(e=>({id:e.id,title:clean(e.title,240),start:e.start||'',end:e.end||''}))};
      const encoder=new TextEncoder();
      let value=JSON.stringify(snap);
      while(encoder.encode(value).length>900000&&snap.notes.length){snap.notes.pop();value=JSON.stringify(snap)}
      while(encoder.encode(value).length>900000&&(snap.tasks.length||snap.events.length)){if(snap.tasks.length>snap.events.length)snap.tasks.pop();else snap.events.pop();value=JSON.stringify(snap)}
      if(encoder.encode(value).length<=900000)window.MirandeskAndroid.cacheOfflineSnapshot(value);
    }catch{}
  }
  // Draft journal: encrypted on the device; scoped to the authenticated bearer and
  // space. Never persist the bearer, a plain-text title/body, or another user's data.
  let noteDrafts=new Map(),noteBases=new Map(),noteLoaded=new Set(),draftContext=null,draftTimer=0,draftSending=false,draftEpoch=0;
  const draftHash=s=>new StreamSHA256().update(new TextEncoder().encode(s)).hex();
  const draftKey=(space,id)=>JSON.stringify([space,id]);
  const noteSnapshot=n=>({title:String(n?.title||''),body:String(n?.body||''),links:[...new Set(Array.isArray(n?.links)?n.links.filter(x=>typeof x==='string'):[])].sort()});
  const noteEqual=(a,b)=>JSON.stringify(noteSnapshot(a))===JSON.stringify(noteSnapshot(b));
  const draftStorageKey=(c,space,id)=>c.prefix+draftHash(draftKey(space,id));
  const draftValid=(r,space,id)=>r&&r.schema===1&&r.space===space&&r.id===id&&Number.isFinite(r.at)&&[r.base,r.value].every(v=>v&&typeof v.title==='string'&&typeof v.body==='string'&&Array.isArray(v.links)&&v.links.every(x=>typeof x==='string'));
  function toB64(v){let s='';for(let i=0;i<v.length;i+=16384)s+=String.fromCharCode(...v.subarray(i,i+16384));return btoa(s)}
  function fromB64(v){return Uint8Array.from(atob(v),c=>c.charCodeAt(0))}
  async function initNoteDrafts(token){
    const e=++draftEpoch;clearTimeout(draftTimer);noteDrafts.clear();noteBases.clear();noteLoaded.clear();draftSending=false;draftContext=null;
    const native=window.MirandeskAndroid,c={epoch:e,prefix:'orbis-note-draft-v1:'+draftHash(location.origin+'\0draft-scope\0'+token)+':',key:null,native:!!(native?.storeNoteDraft&&native?.readNoteDraft&&native?.deleteNoteDraft)};
    if(!c.native&&crypto.subtle){try{const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(location.origin+'\0orbis-public-draft-key\0'+token));c.key=await crypto.subtle.importKey('raw',bytes,'AES-GCM',false,['encrypt','decrypt'])}catch{}}
    if(e===draftEpoch&&S.token===token)draftContext=c;
  }
  function draftStatus(r){if(!r)return 'Salvo automaticamente';if(r.conflict)return '● Outra versão encontrada. Rascunho mantido.';if(r.sending)return '● Salvando…';if(r.error)return r.durable?'● Sem sincronização · rascunho protegido':'● Sem sincronização · mantenha o app aberto';return r.durable?'● Rascunho protegido · sincronizando…':'● Alteração pendente'}
  function paintDraftStatus(){let node=document.querySelector('.note-save-status');if(!node)return;const r=noteDrafts.get(draftKey(S.space,S.noteId));node.textContent=draftStatus(r);S.noteDirty=!!r;let copy=document.querySelector('.note-recovery-copy');if(copy)copy.hidden=!r?.conflict}
  async function persistNoteDraft(r){
    const c=draftContext,k=draftKey(r.space,r.id),json=JSON.stringify({schema:1,space:r.space,id:r.id,base:r.base,value:r.value,at:r.at});
    if(!c||!S.token||noteDrafts.get(k)!==r)return;
    try{
      if(c.native){r.durable=window.MirandeskAndroid.storeNoteDraft(S.token,r.space,r.id,json)===true}
      else if(c.key){const name=draftStorageKey(c,r.space,r.id),iv=crypto.getRandomValues(new Uint8Array(12)),cipher=new Uint8Array(await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:new TextEncoder().encode(name)},c.key,new TextEncoder().encode(json)));
        if(c!==draftContext||noteDrafts.get(k)!==r)return;localStorage.setItem(name,JSON.stringify({v:1,iv:toB64(iv),data:toB64(cipher)}));r.durable=true}
    }catch{r.durable=false}
    if(c===draftContext&&noteDrafts.get(k)===r)paintDraftStatus()
  }
  async function recoverNoteDrafts(data,space){
    const c=draftContext;if(!c||!S.session?.spaces?.some(x=>x.id===space)||!['owner','write'].includes(S.session.role))return;
    for(const n of data.notes||[]){if(n.deletedAt)continue;const k=draftKey(space,n.id);if(noteLoaded.has(k))continue;noteLoaded.add(k);
      try{let json='';
        if(c.native)json=window.MirandeskAndroid.readNoteDraft(S.token,space,n.id)||'';
        else if(c.key){const name=draftStorageKey(c,space,n.id),v=JSON.parse(localStorage.getItem(name)||'null');if(v?.v===1)json=new TextDecoder().decode(await crypto.subtle.decrypt({name:'AES-GCM',iv:fromB64(v.iv),additionalData:new TextEncoder().encode(name)},c.key,fromB64(v.data)))}
        if(c!==draftContext||!json||noteDrafts.has(k))continue;const r=JSON.parse(json);
        if(draftValid(r,space,n.id)){r.durable=true;r.conflict=!noteEqual(n,r.base)&&!noteEqual(n,r.value);noteDrafts.set(k,r)}
      }catch{}
    }
    if(c===draftContext){S.noteDirty=noteDrafts.has(draftKey(S.space,S.noteId));if(noteDrafts.size)scheduleNoteDrafts(80)}
  }
  function deleteNoteDraft(r){
    const c=draftContext,k=draftKey(r.space,r.id);if(noteDrafts.get(k)!==r)return;noteDrafts.delete(k);
    try{if(c?.native)window.MirandeskAndroid.deleteNoteDraft(S.token,r.space,r.id);else if(c?.key)localStorage.removeItem(draftStorageKey(c,r.space,r.id))}catch{}
    paintDraftStatus()
  }
  function clearNoteDrafts(){
    const c=draftContext;++draftEpoch;clearTimeout(draftTimer);draftContext=null;
    if(c){try{if(c.native){for(const r of noteDrafts.values())window.MirandeskAndroid.deleteNoteDraft(S.token,r.space,r.id)}
      else for(let i=localStorage.length-1;i>=0;i--){const key=localStorage.key(i);if(key?.startsWith(c.prefix))localStorage.removeItem(key)}}catch{}}
    noteDrafts.clear();noteBases.clear();noteLoaded.clear();draftSending=false
  }
  function scheduleNoteDrafts(ms=750){clearTimeout(draftTimer);draftTimer=setTimeout(()=>void flushNoteDrafts(),ms)}
  function editNoteDraft(space,id,base,value){if(!S.session?.spaces?.some(x=>x.id===space)||!['owner','write'].includes(S.session.role))return null;const k=draftKey(space,id),previous=noteDrafts.get(k);
    const r={schema:1,space,id,base:previous?.base||noteBases.get(k)||noteSnapshot(base),value:noteSnapshot(value),at:Date.now(),conflict:previous?.conflict||false,durable:false};
    noteDrafts.set(k,r);void persistNoteDraft(r);paintDraftStatus();scheduleNoteDrafts();return r
  }
  async function flushNoteDrafts(){
    if(draftSending||!draftContext||!S.token||!['owner','write'].includes(S.session?.role)||S.offline)return;
    const c=draftContext,token=S.token;
    const r=[...noteDrafts.values()].find(r=>!r.conflict&&!r.error&&S.session.spaces?.some(x=>x.id===r.space));
    if(!r)return;draftSending=true;r.sending=true;paintDraftStatus();const k=draftKey(r.space,r.id);
    try{
      const state=await request('state',{space:r.space});if(c!==draftContext||token!==S.token)return;
      const current=state.notes?.find(n=>n.id===r.id&&!n.deletedAt);
      if(!current||(!noteEqual(current,r.base)&&!noteEqual(current,r.value))){const latest=noteDrafts.get(k);if(latest){latest.conflict=true;latest.sending=false;void persistNoteDraft(latest)}return}
      let saved=current;
      if(!noteEqual(current,r.value)){const result=await request('mutate',{method:'POST',space:r.space,body:{entity:'note',op:'upsert',item:{id:r.id,...r.value},expectedNote:noteSnapshot(current)}});if(c!==draftContext||token!==S.token)return;saved=result.item||{id:r.id,...r.value}}
      noteBases.set(k,noteSnapshot(saved));if(S.space===r.space&&S.data){const at=S.data.notes?.findIndex(n=>n.id===r.id);if(at>=0)S.data.notes[at]=saved}
      const latest=noteDrafts.get(k);if(latest===r)deleteNoteDraft(r);else if(latest){latest.base=noteSnapshot(saved);latest.sending=false;void persistNoteDraft(latest)}
    }catch(e){if(c!==draftContext)return;const latest=noteDrafts.get(k);if(latest){latest.sending=false;latest.conflict=e.status===409;latest.error=!latest.conflict;void persistNoteDraft(latest)}if(e.status===401||e.status===403){logout(false);return}}
    finally{if(c===draftContext){draftSending=false;paintDraftStatus();if([...noteDrafts.values()].some(x=>!x.conflict&&!x.error))scheduleNoteDrafts(60)}}
  }
  function retryNoteDrafts(){for(const r of noteDrafts.values())r.error=false;if(noteDrafts.size)scheduleNoteDrafts(80)}
  async function saveRecoveredCopy(space,id){
    const r=noteDrafts.get(draftKey(space,id));if(!r||!r.conflict||!canWrite()||S.space!==space)return;
    if(!confirm('Criar uma nova nota com seu rascunho, mantendo a versão do outro dispositivo?'))return;
    await mutate('note',{id:normalId(),...r.value,title:r.value.title+' (rascunho recuperado)'});deleteNoteDraft(r);dockBodies.delete('notes');render();notify('Cópia recuperada salva.')
  }
  async function fetchState(force=false){
    if(!S.space||!S.token||S.busy)return;const sp=S.space;S.busy=true;try{
      let d=await request('state',{space:sp});if(sp!==S.space)return;const reconnect=S.offline;S.offline=false;const rosterChanged=await refreshMembers(sp,force||reconnect||S.lastRevision!==d.revision);if(sp!==S.space)return;
      await recoverNoteDrafts(d,sp);if(sp!==S.space)return;retryNoteDrafts();
      const lostRoom=(S.data?.chatChannels||[]).some(c=>c.restricted&&!(d.chatChannels||[]).some(n=>n.id===c.id));
      if(lostRoom){stopRecorder();S.upload?.controller?.abort();revokeURLs();if($('dialog').open)$('dialog').close();for(const v of ['chat','files','boards','ai'])dockBodies.get(v)?.replaceChildren();if(!(d.chatChannels||[]).some(c=>c.id===S.chatChannel)){S.chatChannel='general';S.chatDraft='';S.chatFiles=[]}notify('O acesso a uma sala foi alterado.')}
      if(force||reconnect||rosterChanged||S.lastRevision!==d.revision||lostRoom){S.data=d;if(pdfReaderGuard&&!pdfReaderGuard())closePdfReader(true);S.lastRevision=d.revision;S.pendingRender=true;cacheNativeSnapshot(d);updateChrome();if(lostRoom)render()}if(S.pendingRender&&!document.querySelector('dialog[open]')&&!S.rendering&&!dockDrag&&!dockPress&&!dockResize&&!S.noteDirty&&!document.activeElement?.matches('.note-title,.note-body')&&!(document.activeElement?.closest('.dock-panel[data-view=ai]')&&document.activeElement?.tagName==='TEXTAREA')&&!(window.__dragCanvas)){let chatId=document.activeElement?.id,chatFocus=chatId==='chat-compose'||chatId?.startsWith('monitor-chat-'),room=chatFocus?document.activeElement.dataset.room:null,start=chatFocus?document.activeElement.selectionStart:0,end=chatFocus?document.activeElement.selectionEnd:0;S.pendingRender=false;render();if(chatFocus){let ta=$(chatId);if(ta&&(!room||ta.dataset.room===room)){ta.focus();ta.setSelectionRange(start,end)}}}
      syncState(true,'Sincronizado');
    }catch(e){const wasOnline=!S.offline;S.offline=true;syncState(false,'PC desconectado');if(e.status===401||e.status===403){try{window.MirandeskAndroid?.revokeSession?.()}catch{};logout(false);notify('Acesso revogado. Entre novamente.')}else if(wasOnline){if(S.data&&!S.noteDirty&&!document.querySelector('dialog[open]')&&!dockDrag&&!dockResize)render();notify('PC desconectado. Os dados já carregados permanecem disponíveis para consulta; alterações não são sincronizadas.')}else if(force)notify('Não foi possível conectar. Confira se o Orbis está aberto no computador e se ambos estão na mesma rede.')}finally{S.busy=false}
  }
  async function reload(){// avoid a poll already in flight swallowing a mutation refresh
    for(let i=0;S.busy&&i<100;i++)await new Promise(r=>setTimeout(r,30));
    await fetchState(true);
  }
  async function mutate(entity,item,op='upsert'){if(!canWrite())throw new Error(S.offline?'PC desconectado; reconecte para salvar.':'Este acesso é somente leitura.');const sp=S.space;let r=await request('mutate',{method:'POST',space:sp,body:{entity,op,item}});if(sp===S.space)await reload();if(entity==='task'||entity==='event')try{window.MirandeskAndroid?.refreshTasksWidget?.()}catch{}return r}
  function updateChrome(){let session=S.session;if(!session)return;refreshBrandChrome();let spaces=$('spaces');spaces.replaceChildren(...(session.spaces||[]).map(s=>{let o=el('option','',s.name);o.value=s.id;return o}));spaces.value=S.space;$('new-space').hidden=!owner();let profileButton=$('my-profile');if(profileButton){let me=session.profile||{};profileButton.replaceChildren(avatarNode(me),box('profile-chip-label',el('strong','',me.name?.trim()||'Meu perfil'),el('small','',roleLabel(session.role))),el('span','dim','✎'));profileButton.onclick=()=>profileDialog()}$('crumb-space').textContent=session.spaces?.find(s=>s.id===S.space)?.name||'Espaço privado';$('crumb-view').textContent=titles[S.view];if(!dockDrag&&!dockPress)$('nav').replaceChildren(...views.filter(v=>viewAllowed(v[0])).map(v=>{let b=btn('',()=>navigate(v[0]),'nav-item'+(S.view===v[0]?' active':''));b.append(el('span','nav-icon',v[1]),el('span','',v[2]));b.dataset.view=v[0];if(leafViews(dock).includes(v[0])&&S.view!==v[0])b.classList.add('dock-open');if(v[0]==='ai')b.append(el('small','',S.aiMode==='off'?'OFF':'ON'));let grip=el('span','nav-grip','⠿');b.append(grip);b.title='Clique para abrir · arraste para encaixar';dragSource(b,v[0],b);return b}));let st=S.storage||{};const b=$('storage-mini');b.replaceChildren(el('strong','',st.quotaBytes==null?'Armazenamento do espaço':'Armazenamento'));if(st.quotaBytes!=null){let p=el('progress');p.max=1;p.value=Math.min(1,st.usedBytes/st.quotaBytes);b.append(p,el('small','',fmtSize(st.freeBytes)+' livres / '+fmtSize(st.quotaBytes)))}else b.append(el('small','',fmtSize(st.usedBytes)+' em uso'));if(Number.isFinite(st.physicalFreeBytes))b.append(el('small','',fmtSize(st.physicalFreeBytes)+' livres no disco'));$('warning').hidden=!st.warning&&!st.physicalWarning;$('warning').textContent=st.physicalWarning?'Atenção: '+fmtSize(st.physicalFreeBytes)+' livres no disco do computador. Revise os arquivos armazenados.':st.warning?'Atenção: menos de '+fmtSize(st.warningBytes)+' disponíveis no limite alocado. Revise os maiores arquivos.':'';}
  async function login(token){S.token=token.trim();if(!S.token)return;try{await refreshSession();S.offline=false;if(S.session.role==='bridge')throw new Error('Use o código de acesso ao espaço, não ao assistente local.');await initNoteDrafts(S.token);S.space=S.session.spaces?.[0]?.id||'';const link=readWidgetLink();if(link&&S.session.spaces?.some(sp=>sp.id===link.space))S.space=link.space;restoreDock();$('gate').hidden=true;$('app').hidden=false;try{if(window.MirandeskAndroid){window.MirandeskAndroid.rememberSession(S.token);window.MirandeskAndroid.sessionReady(S.token)}else sessionStorage.setItem('orbis_session',S.token)}catch{};await fetchState(true);render();handleWidgetLink(link);if(S.session.profile&&!S.session.profile.name?.trim()&&!link)profileDialog(true);else {const setup=await firstOpenStorage().catch(()=>false);if(!setup&&!link&&(window.MirandeskAndroid||isHost()))maybeTour()}checkDesktopVersion().catch(()=>{});clearInterval(S.poll);let count=0;S.poll=setInterval(()=>{if(document.visibilityState!=='visible')return;fetchState();if(++count%10===0)refreshSession().catch(()=>{})},2000)}catch(e){S.token='';$('login-status').textContent=e.status===401||e.status===403?'Acesso inválido. Confira ou refaça o pareamento.':'Não foi possível conectar ao computador. Abra o Orbis no PC e confirme a rede Wi-Fi.';if(e.status===401||e.status===403){sessionStorage.removeItem('orbis_session');try{window.MirandeskAndroid?.revokeSession?.();window.MirandeskAndroid?.forgetSession(false)}catch{}}}}
  function readWidgetLink(){const q=new URLSearchParams(location.search),view=q.get('widget');if(!['tasks','calendar','chat'].includes(view))return null;return {view,space:q.get('space')||'',task:view==='tasks'?q.get('task')||'':'',create:view==='tasks'&&q.get('new')==='1'}}
  function handleWidgetLink(link){if(!link)return;const u=new URL(location.href);for(const k of ['widget','space','task','new'])u.searchParams.delete(k);history.replaceState(null,'',u.href);
    if(!S.space||(link.space&&link.space!==S.space)){notify('Este espaço não está disponível na sessão atual.');return}
    if(link.view==='calendar'){S.calendarDate=new Date();navigate('calendar');render();return}
    if(link.view==='chat'){navigate('chat');render();return}
    S.taskQuery='';S.taskFilter='open';navigate('tasks');render();
    if(link.task){const task=find('tasks',link.task);if(task&&!task.deletedAt)taskDialog(task);else notify('Esta tarefa não está mais disponível.')}
    else if(link.create){if(canWrite())taskDialog();else notify('Este acesso é somente leitura.')}
  }
  function logout(manual=true){if(manual&&localInstance.team){returnLocal();return}if(manual&&!confirm(noteDrafts.size?'Existem rascunhos ainda não sincronizados. Encerrar a sessão e remover esses rascunhos do aparelho?':'Encerrar esta sessão?'))return;closePdfReader(true);clearNoteDrafts();resetChatMonitor();clearInterval(S.poll);S.token='';S.session=null;S.data=null;S.offline=false;managerReport=null;managerRequest=null;desktopRelease=null;desktopCheckFailed=false;$('desktop-version').hidden=true;S.space='';S.members=[];S.membersAt=0;dockBodies.clear();dock={view:'home'};S.view='home';S.lastRevision=-1;S.noteDirty=false;S.aiKey='';S.aiMode='off';S.aiDraft='';S.aiManual='';S.aiModel='';S.chatFiles=[];S.chatDraft='';S.chatChannel='general';S.aiContext={notes:new Set(),tasks:new Set(),files:new Set()};S.aiJob=null;S.upload?.controller?.abort();stopRecorder();revokeURLs();try{sessionStorage.removeItem('orbis_session');window.MirandeskAndroid?.forgetSession(manual)}catch{};$('app').hidden=true;$('gate').hidden=false;$('code').value='';$('page').replaceChildren()}
  function revokeURLs(){for(let v of S.urls.values())URL.revokeObjectURL(v);S.urls.clear();for(let v of thumbCache.values())URL.revokeObjectURL(v);thumbCache.clear()}
  async function changeSpace(sp){if(!sp||sp===S.space)return;if(S.offline){$('spaces').value=S.space;notify('Reconecte ao computador para trocar de espaço.');return}if(S.noteDirty){scheduleNoteDrafts(0);dockBodies.delete('notes')}if(S.upload&&!confirm('Há um envio em andamento. Pausar e trocar de espaço?')){$('spaces').value=S.space;return}closePdfReader(true);S.upload?.controller?.abort();stopRecorder();resetChatMonitor();S.space=sp;managerReport=null;managerRequest=null;S.members=[];S.membersAt=0;restoreDock();S.lastRevision=-1;S.data=null;refreshBrandChrome();S.noteDirty=false;S.noteId='';S.boardId='';S.fileFolder='';S.chatFiles=[];S.chatDraft='';S.chatChannel='general';S.aiDraft='';S.aiManual='';S.aiContext={notes:new Set(),tasks:new Set(),files:new Set()};S.aiJob=null;revokeURLs();$('sidebar').classList.remove('open');await reload();render()}
  // A bounded binary split tree: one live instance of each tool, independent ratios.
  let dock={view:'home'},dockDrag='',dockResize=false,dockBodies=new Map(),dockHighlight=null,dockPress=false;
  const MAX_PANELS=4;
  const leafViews=n=>!n?[]:n.view?[n.view]:[...leafViews(n.a),...leafViews(n.b)];
  const dockKey=()=> 'orbis_dock_v1:'+S.space;
  // Named presentation-only presets, local to the authenticated space. Existing
  // current-layout autosave is unchanged; no credential or note/chat data stored.
  function layoutPresetKey(){if(!S.token||!S.space)throw Error('Abra um espaço de trabalho primeiro.');return 'orbis_layout_presets_v1:'+draftHash(location.origin+'\0'+S.token+'\0'+S.space)}
  function readLayoutPresets(){const raw=localStorage.getItem(layoutPresetKey());if(!raw)return[];const list=JSON.parse(raw);if(!Array.isArray(list)||list.some(x=>!x||typeof x.id!=='string'||typeof x.name!=='string'||typeof x.focus!=='string'||typeof x.tree!=='object'))throw Error('Os perfis locais não puderam ser lidos. O arquivo de configuração não foi alterado.');return list}
  function writeLayoutPresets(list){try{localStorage.setItem(layoutPresetKey(),JSON.stringify(list))}catch{throw Error('Não há espaço local para gravar os perfis. Os perfis existentes foram mantidos.')}}
  function cleanLayoutTree(n,seen=new Set(),depth=0){if(!n||typeof n!=='object'||depth>3)throw Error('Layout inválido.');if(n.view){if(!viewAllowed(n.view)||seen.has(n.view)||seen.size>=MAX_PANELS)throw Error('Este perfil contém uma ferramenta que não está disponível nesta sessão.');seen.add(n.view);return {view:n.view}}
    if(!['x','y'].includes(n.axis)||!Number.isFinite(n.ratio)||n.ratio<.1||n.ratio>.9)throw Error('Proporção do layout inválida.');return {axis:n.axis,ratio:n.ratio,a:cleanLayoutTree(n.a,seen,depth+1),b:cleanLayoutTree(n.b,seen,depth+1)}}
  function layoutPresetDialog(){
    if(!S.space||!S.token){notify('Abra um espaço para configurar perfis de tela.');return}
    const scope=layoutPresetKey(),list=readLayoutPresets(),same=()=>scope===layoutPresetKey();
    const cards=list.map(profile=>{let tree=null;try{tree=cleanLayoutTree(profile.tree)}catch{}const available=!!tree,views=available?leafViews(tree).map(v=>titles[v]||'Ferramenta').join(' · '):'';
      const restore=btn('Restaurar',guarded(()=>{if(!same())throw Error('Espaço alterado.');const tree=cleanLayoutTree(profile.tree);
        if(dockDrag||dockResize||S.upload||recording){notify('Conclua ou pause o trabalho em andamento antes de trocar o layout.');return}
        if(S.noteDirty)scheduleNoteDrafts(0);S.noteDirty=false;dockBodies.clear();dock=tree;const leaves=leafViews(tree);S.view=leaves.includes(profile.focus)?profile.focus:leaves[0];saveDock();$('dialog').close();$('sidebar').classList.remove('open');updateChrome();render();notify('Perfil restaurado: '+profile.name)
      }),'primary');restore.disabled=!available;
      return box('card layout-preset-card',el('h3','',profile.name),el('p','muted tiny',available?views:'Algumas ferramentas não estão disponíveis nesta sessão.'),box('actions',restore,btn('Renomear',()=>editLayoutPreset(profile),'outlined'),btn('Excluir',guarded(()=>{if(!same())throw Error('Espaço alterado.');if(confirm('Excluir o perfil de tela “'+profile.name+'”? A disposição atual e os dados do projeto serão mantidos.')){writeLayoutPresets(readLayoutPresets().filter(x=>x.id!==profile.id));layoutPresetDialog()}}),'danger')))
    });
    dialog('Perfis de tela',[el('p','notice','Salve e recupere disposições com nomes próprios neste espaço e aparelho. Os registros do projeto e os rascunhos não fazem parte de um perfil.'),btn('＋ Salvar layout atual',()=>editLayoutPreset(),'primary'),...(cards.length?cards:[empty('Nenhum perfil salvo.','Organize seus painéis e salve sua primeira disposição.')])],null,{kicker:'WORKSPACE / DISPOSIÇÕES'})
  }
  function editLayoutPreset(profile=null){
    const scope=layoutPresetKey(),name=input('text',profile?.name||'','Ex.: Planejamento semanal');name.required=true;name.maxLength=80;name.autofocus=true;
    dialog(profile?'Renomear perfil':'Salvar layout atual',[field('Nome do perfil',name)],()=>{if(scope!==layoutPresetKey())throw Error('Espaço alterado.');const value=name.value.trim();if(!value)throw Error('Escreva um nome para o perfil.');const list=readLayoutPresets();if(list.some(x=>x.id!==profile?.id&&x.name.toLocaleLowerCase()===value.toLocaleLowerCase()))throw Error('Já existe um perfil com este nome.');
      if(profile){const target=list.find(x=>x.id===profile.id);if(!target)throw Error('O perfil foi removido.');target.name=value}
      else list.push({id:normalId(),name:value,tree:cleanLayoutTree(dock),focus:S.view});
      writeLayoutPresets(list);notify('Perfil de tela salvo.');layoutPresetDialog();return false
    },{submit:'Salvar perfil'})
  }
  function saveDock(){if(S.space)try{localStorage.setItem(dockKey(),JSON.stringify({tree:dock,focus:S.view}))}catch{}}
  function restoreDock(){dockBodies.clear();dock={view:'home'};S.view='home';try{
    const saved=JSON.parse(localStorage.getItem(dockKey())||'null'),seen=new Set();
    function valid(n,depth=0){if(!n||typeof n!=='object'||depth>3)return false;
      if(n.view){if(!viewAllowed(n.view)||seen.has(n.view)||seen.size>=MAX_PANELS)return false;seen.add(n.view);return true}
      return ['x','y'].includes(n.axis)&&Number.isFinite(n.ratio)&&n.ratio>=.1&&n.ratio<=.9&&valid(n.a,depth+1)&&valid(n.b,depth+1)}
    if(saved&&valid(saved.tree)){dock=saved.tree;S.view=seen.has(saved.focus)?saved.focus:leafViews(dock)[0]}
  }catch{}}
  function replaceLeaf(n,v,replacement){if(n.view)return n.view===v?replacement:n;return {...n,a:replaceLeaf(n.a,v,replacement),b:replaceLeaf(n.b,v,replacement)}}
  function removeLeaf(n,v){if(n.view)return n.view===v?null:n;let a=removeLeaf(n.a,v),b=removeLeaf(n.b,v);return a&&b?{...n,a,b}:a||b}
  function discardNoteIfNeeded(v){if(v==='notes'){if(S.noteDirty)scheduleNoteDrafts(0);S.noteDirty=false;dockBodies.delete('notes')}return true}
  function focusPanel(v,scroll=false){if(!leafViews(dock).includes(v))return;S.view=v;document.querySelectorAll('.dock-panel').forEach(p=>p.classList.toggle('focused',p.dataset.view===v));document.querySelectorAll('#nav .nav-item').forEach(p=>p.classList.toggle('active',p.dataset.view===v));$('crumb-view').textContent=titles[v];saveDock();if(scroll)document.querySelector('.dock-panel[data-view="'+v+'"]')?.scrollIntoView({block:'nearest',inline:'nearest'})}
  function navigate(v){if(!viewAllowed(v))return;if(leafViews(dock).includes(v)){focusPanel(v,true);$('sidebar').classList.remove('open');return}
    if(!discardNoteIfNeeded(S.view))return;dock=replaceLeaf(dock,S.view,{view:v});S.view=v;saveDock();$('sidebar').classList.remove('open');updateChrome();render()}
  function closePanel(v){if(leafViews(dock).length<2||!discardNoteIfNeeded(v))return;dock=removeLeaf(dock,v);if(S.view===v)S.view=leafViews(dock)[0];dockBodies.delete(v);saveDock();updateChrome();render()}
  function dockTool(v,target,side){if(!viewAllowed(v)||!leafViews(dock).includes(target)||v===target)return;let existing=leafViews(dock).includes(v);
    if(side==='center'){if(existing){focusPanel(v,true);return}if(!discardNoteIfNeeded(target))return;dock=replaceLeaf(dock,target,{view:v})}
    else {if(!existing&&leafViews(dock).length>=MAX_PANELS){notify('Máximo de quatro painéis. Feche um para abrir outro.');return}if(existing)dock=removeLeaf(dock,v);let axis=['left','right'].includes(side)?'x':'y',first=['left','top'].includes(side),a={view:first?v:target},b={view:first?target:v};dock=replaceLeaf(dock,target,{axis,ratio:.5,a,b})}
    S.view=v;saveDock();$('sidebar').classList.remove('open');updateChrome();render()}
  function resetDock(){if(leafViews(dock).length===1)return;if(S.view!=='notes'&&!discardNoteIfNeeded('notes'))return;dock={view:S.view};saveDock();updateChrome();render()}
  function dockPicker(target){let other=views.filter(v=>v[0]!==target&&viewAllowed(v[0])),tool=select(other.map(v=>[v[0],v[2]+(leafViews(dock).includes(v[0])?' (aberto)':'')]));
    let side=select([['right','À direita'],['left','À esquerda'],['top','Acima'],['bottom','Abaixo']],'right');
    dialog('Encaixar painel',[field('Ferramenta',tool),field('Posição',side),el('p','muted tiny','Você também pode arrastar um item do menu ou o título de um painel até uma borda. Máximo de quatro painéis.')],()=>{dockTool(tool.value,target,side.value)},{submit:'Encaixar'})}
  const DOCK_MIME='application/x-orbis-panel';
  function clearDockHighlight(){dockHighlight?.classList.remove('show');dockHighlight=null}
  function stopDockDrag(){clearDockHighlight();dockDrag='';document.documentElement.classList.remove('docking')}
  function startDockDrag(v){dockDrag=v;document.documentElement.classList.add('docking')}
  function dragSource(n,v,touchGrip=n){n.draggable=true;n.addEventListener('dragstart',e=>{startDockDrag(v);e.dataTransfer.setData(DOCK_MIME,v);e.dataTransfer.effectAllowed='move'});n.addEventListener('dragend',stopDockDrag);
    let swallow=0;n.addEventListener('click',e=>{if(Date.now()<swallow){e.preventDefault();e.stopImmediatePropagation()}},true);
    // Entire surface: tap opens; swipe vertically in sidebar scrolls; horizontal drag
    // or a brief hold can dock in any direction. Keep the grip as a visual hint only.
    const nav=n.classList.contains('nav-item');touchGrip.addEventListener('pointerdown',e=>{
      if(e.pointerType!=='touch'||e.button!==0||!e.isPrimary)return;e.stopPropagation();dockPress=true;
      let x=e.clientX,y=e.clientY,lastY=y,held=false,kind='',target=null,side=null,tid=e.pointerId;
      let scrollBox=[n.closest('nav'),n.closest('.sidebar')].find(e=>e&&e.scrollHeight>e.clientHeight+1);const timer=setTimeout(()=>{held=true},250);
      try{touchGrip.setPointerCapture(tid)}catch{}
      function move(ev){if(ev.pointerId!==tid)return;const dx=ev.clientX-x,dy=ev.clientY-y;
        if(!kind&&Math.hypot(dx,dy)<12)return;
        if(!kind){kind=nav&&!held&&Math.abs(dy)>Math.abs(dx)*1.25?'scroll':'dock';clearTimeout(timer);
          if(kind==='dock'){startDockDrag(v);$('sidebar').classList.remove('open')}}
        ev.preventDefault();
        if(kind==='scroll'){scrollBox?.scrollBy({top:lastY-ev.clientY,behavior:'instant'});lastY=ev.clientY;return}
        let p=document.elementFromPoint(ev.clientX,ev.clientY)?.closest('.dock-panel');target=p?.dataset.view||null;side=p?dropSide(p,ev.clientX,ev.clientY):null;if(p&&canDock(v,target,side))highlightDock(p,side);else clearDockHighlight()
      }
      function finish(ev){if(ev.pointerId!==tid)return;clearTimeout(timer);dockPress=false;touchGrip.removeEventListener('pointermove',move);touchGrip.removeEventListener('pointerup',finish);touchGrip.removeEventListener('pointercancel',finish);touchGrip.removeEventListener('lostpointercapture',finish);
        if(kind){ev.preventDefault();swallow=Date.now()+500}if(kind==='dock'){stopDockDrag();if(ev.type==='pointerup'&&target&&canDock(v,target,side))dockTool(v,target,side)}}
      touchGrip.addEventListener('pointermove',move);touchGrip.addEventListener('pointerup',finish);touchGrip.addEventListener('pointercancel',finish);touchGrip.addEventListener('lostpointercapture',finish)
    })
  }
  function dropSide(p,x,y){let r=p.getBoundingClientRect(),nx=(x-r.left)/r.width,ny=(y-r.top)/r.height;let ds=[['left',nx],['right',1-nx],['top',ny],['bottom',1-ny]].sort((a,b)=>a[1]-b[1]);return ds[0][1]<.28?ds[0][0]:'center'}
  function canDock(v,target,side){return !!(viewAllowed(v)&&target&&v!==target&&(side==='center'||leafViews(dock).includes(v)||leafViews(dock).length<MAX_PANELS))}
  function highlightDock(p,side){let o=p.querySelector(':scope > .dock-overlay');if(dockHighlight!==o)clearDockHighlight();dockHighlight=o;o.dataset.side=side;o.classList.add('show');o.textContent=side==='center'?'Abrir aqui':({left:'Encaixar à esquerda',right:'Encaixar à direita',top:'Encaixar acima',bottom:'Encaixar abaixo'})[side]}
  function panelDrop(p,v){p.addEventListener('dragover',e=>{if(!dockDrag||!e.dataTransfer.types.includes(DOCK_MIME))return;e.stopPropagation();let side=dropSide(p,e.clientX,e.clientY);if(!canDock(dockDrag,v,side)){clearDockHighlight();return}e.preventDefault();e.dataTransfer.dropEffect='move';highlightDock(p,side)},true);
    p.addEventListener('dragleave',e=>{if(dockDrag&&!p.contains(e.relatedTarget))clearDockHighlight()});
    p.addEventListener('drop',e=>{if(!dockDrag||!e.dataTransfer.types.includes(DOCK_MIME))return;e.preventDefault();e.stopPropagation();let source=dockDrag,side=dropSide(p,e.clientX,e.clientY);stopDockDrag();if(canDock(source,v,side))dockTool(source,v,side)},true)}
  const motionCard=(node,key)=>{node.dataset.motionKey=key;return node};
  let previousMotionSpace='';
  function renderDockNode(n,epoch){if(n.view){let v=n.view,p=box('dock-panel'+(v===S.view?' focused':''));p.dataset.view=v;
      let grip=el('span','dock-grip','⠿');grip.title='Arrastar painel';let handle=box('dock-title',grip,el('span','',titles[v]));dragSource(handle,v,handle);
      let add=btn('＋',()=>dockPicker(v),'dock-control','Encaixar outra ferramenta');let close=btn('×',()=>closePanel(v),'dock-control','Fechar painel '+titles[v]);close.hidden=leafViews(dock).length===1;
      let header=box('dock-header',handle,box('top-spacer'),add,close),body=dockBodies.get(v)||box('page dock-body');body.dataset.view=v;
      let preserve=v==='notes'&&dockBodies.has(v)&&(S.noteDirty||body.contains(document.activeElement)&&document.activeElement?.matches('.note-title,.note-body'));
      if(!preserve){let top=body.scrollTop,left=body.scrollLeft;let innerScroll=[...body.querySelectorAll('.timeline-scroll,.kanban,.messages')].map(x=>[x.scrollLeft,x.scrollTop]);body.onkeydown=null;body.ondragover=null;body.ondrop=null;body.replaceChildren();try{const fn={home:renderHome,notes:renderNotes,tasks:renderTasks,kanban:renderKanban,calendar:renderCalendar,timeline:renderTimeline,chat:renderChat,files:renderFiles,graph:renderGraph,boards:renderBoards,ai:renderAI,team:renderTeam,manager:renderManager}[v];fn(body,epoch)}catch(e){console.error(e);body.append(empty('Não foi possível exibir esta tela.',e.message,btn('Atualizar',guarded(reload),'outlined')))}requestAnimationFrame(()=>{body.scrollTop=top;body.scrollLeft=left;[...body.querySelectorAll('.timeline-scroll,.kanban,.messages')].forEach((x,i)=>{if(innerScroll[i]&& !x.classList.contains('messages'))[x.scrollLeft,x.scrollTop]=innerScroll[i]})})}
      dockBodies.set(v,body);p.append(header,body,box('dock-overlay'));p.addEventListener('pointerdown',()=>focusPanel(v));p.addEventListener('focusin',()=>focusPanel(v));panelDrop(p,v);return p}
    let branch=box('dock-branch dock-'+n.axis),a=renderDockNode(n.a,epoch),b=renderDockNode(n.b,epoch),sep=box('dock-divider');sep.tabIndex=0;sep.setAttribute('role','separator');sep.setAttribute('aria-orientation',n.axis==='x'?'vertical':'horizontal');sep.setAttribute('aria-label','Redimensionar painéis');sep.title='Arraste para redimensionar';
    const apply=()=>{branch.style.setProperty('--dock-ratio',(n.ratio*100)+'%');sep.setAttribute('aria-valuenow',String(Math.round(n.ratio*100)));};sep.setAttribute('aria-valuemin','10');sep.setAttribute('aria-valuemax','90');apply();
    let start=null;function resize(ev){if(start===null)return;let r=branch.getBoundingClientRect(),len=n.axis==='x'?r.width:r.height,pos=n.axis==='x'?ev.clientX-r.left:ev.clientY-r.top,min=Math.min(.45,Math.max(.1,(n.axis==='x'?140:110)/Math.max(1,len)));n.ratio=Math.max(min,Math.min(1-min,pos/len));apply()}
    sep.onpointerdown=e=>{if(e.button!==0)return;e.preventDefault();start=n.ratio;dockResize=true;sep.setPointerCapture(e.pointerId);document.documentElement.classList.add('dock-resizing')};sep.onpointermove=resize;sep.onpointerup=sep.onpointercancel=()=>{if(start===null)return;start=null;dockResize=false;document.documentElement.classList.remove('dock-resizing');saveDock()};
    sep.onkeydown=e=>{let delta=(n.axis==='x'?['ArrowLeft','ArrowRight']:['ArrowUp','ArrowDown']).indexOf(e.key);if(delta<0)return;e.preventDefault();n.ratio=Math.max(.1,Math.min(.9,n.ratio+(delta===0?-.05:.05)));apply();saveDock()};sep.ondblclick=()=>{n.ratio=.5;apply();saveDock()};branch.append(a,sep,b);return branch}
  function heading(title,desc,kicker,actions=[]){return box('headline',box('',el('div','eyebrow',kicker),el('h1','',title),el('p','',desc)),box('actions',...actions))}
  function subTabs(tabs,selected,fn){return box('subtabs',...tabs.map(t=>btn(t[1],()=>fn(t[0]),t[0]===selected?'active':'')))}
  function dialog(title,fields,save,opts={}){let d=$('dialog');if(pdfReaderCleanup&&!opts.pdfReader)closePdfReader();d.classList.toggle('pdf-dialog',!!opts.pdfReader);d.classList.toggle('settings-dialog',!!opts.settings);$('dialog-title').textContent=title;$('dialog-kicker').textContent=opts.kicker||'ORBIS / EDITAR';$('dialog-body').replaceChildren(...fields);$('dialog-status').textContent='';$('dialog-submit').textContent=opts.submit||'Salvar';$('dialog-submit').hidden=!save;$('dialog-cancel').hidden=false;$('dialog-cancel').textContent=save?'Cancelar':'Fechar';$('dialog-form').onsubmit=async e=>{e.preventDefault();if(!save){d.close();return}$('dialog-submit').disabled=true;try{let keep=await save();if(keep!==false)d.close()}catch(err){$('dialog-status').textContent=err.message||'Falha ao salvar.'}finally{$('dialog-submit').disabled=false}};if(d.open)d.close();d.showModal();d.querySelector('[autofocus]')?.focus()}
  $('dialog-close').onclick=$('dialog-cancel').onclick=()=>$('dialog').close();
  function render(){if(!owner()&&leafViews(dock).includes('manager')){dock=removeLeaf(dock,'manager')||{view:'home'};S.view=leafViews(dock)[0];dockBodies.delete('manager')}if(!$('app')||$('app').hidden||dockDrag||dockPress||dockResize)return;if(recording&&!recording.released){if(leafViews(dock).includes('chat')){S.pendingRender=true;return}stopRecorder()}S.rendering=true;S.pendingRender=false;let p=$('page');const epoch=++S.viewEpoch;
    try{p.className='dock-root';if(!S.space){p.replaceChildren(box('page',heading('Seu espaço de trabalho.','Crie um espaço para começar.','ORBIS'),empty('Nenhum espaço','Use espaços independentes para projetos e trabalho.',owner()?btn('＋ Criar espaço',newSpace,'primary'):null)));return}
      if(!S.data){p.replaceChildren(box('page',empty('Sincronizando…','Aguarde um instante.')));return}
      for(let v of dockBodies.keys())if(!leafViews(dock).includes(v))dockBodies.delete(v);
      const oldPanels=new Map();if(previousMotionSpace===S.space)for(const panel of p.querySelectorAll('.dock-panel'))oldPanels.set(panel.dataset.view,new Set([...panel.querySelectorAll('[data-motion-key]')].map(n=>n.dataset.motionKey)));
      let node=renderDockNode(dock,epoch);p.replaceChildren(node);previousMotionSpace=S.space;
      for(const panel of p.querySelectorAll('.dock-panel')){const old=oldPanels.get(panel.dataset.view);if(!old){panel.classList.add('motion-enter');continue}for(const card of panel.querySelectorAll('[data-motion-key]'))if(!old.has(card.dataset.motionKey))card.classList.add('motion-enter')}p.classList.toggle('multi',leafViews(dock).length>1);$('dock-reset').hidden=leafViews(dock).length===1;
      $('crumb-view').textContent=titles[S.view];updateChrome()
    }finally{S.rendering=false}}
  $('dock-reset').onclick=resetDock;$('layout-presets').onclick=guarded(layoutPresetDialog);
  function newSpace(team=false){let name=input('text','',team===true?'Ex.: Equipe de produção':'Ex.: Meu projeto');name.required=true;let kind=select([['personal','Pessoal'],['work','Trabalho'],['project','Projeto'],['team','Equipe compartilhada']],team===true?'team':'project');kind.setAttribute('aria-label','Tipo de espaço');dialog(team===true?'Criar equipe':'Novo espaço',[field('Nome',name),field('Tipo',kind),el('p','notice tiny','Cada espaço tem seus próprios registros e arquivos. Códigos de acesso podem ser limitados a um espaço.')],async()=>{const r=await request('space_create',{method:'POST',space:'',body:{name:name.value.trim(),kind:kind.value}});await refreshSession();if(r.space?.id)await changeSpace(r.space.id);else await reload();if(team===true)navigate('team');notify(team===true?'Equipe criada. Convide os membros na aba Equipes.':'Espaço criado.')})}
  $('new-space').onclick=newSpace;$('spaces').onchange=e=>guarded(changeSpace)(e.target.value);$('menu').onclick=()=>$('sidebar').classList.toggle('open');$('refresh').onclick=guarded(async()=>{await refreshSession();await reload()});$('logout').onclick=()=>logout();$('storage-mini').onclick=()=>navigate('files');$('login-form').onsubmit=e=>{e.preventDefault();login($('code').value)};$('settings').onclick=()=>settings();
  document.addEventListener('visibilitychange',()=>{if(document.hidden)stopRecorder();if(!document.hidden&&S.token){fetchState();refreshSession().catch(()=>{});checkDesktopVersion().catch(()=>{})}});
  function renderHome(p){let tasks=active('tasks'),notes=active('notes'),files=active('files'),events=active('events'),messages=active('messages'),open=tasks.filter(t=>t.status!=='done'),due=open.filter(t=>t.dueDate&&t.dueDate<=today());p.append(heading('Seu espaço de trabalho.','Organize ideias, projetos e referências num único plano.','VISÃO GERAL / '+(S.data.space?.name||''),[writeBtn('＋ Tarefa',()=>taskDialog()),writeBtn('＋ Nota',()=>newNote(),'outlined')]));let cards=[['A fazer',open.length,'tasks','Tarefas em aberto'],['Prazos próximos',due.length,'calendar','Até hoje, inclusive'],['Notas',notes.length,'notes','Conhecimento conectado'],['Arquivos',files.length,'files',fmtSize(files.reduce((a,b)=>a+(b.bytes||0),0))],['Referências',active('boards').length,'boards','Quadros visuais'],['Mensagens',messages.length,'chat','Entre seus dispositivos']];p.append(box('grid',...cards.map(c=>{let b=btn('',()=>navigate(c[2]),'card overview-card');b.append(el('div','eyebrow',c[0]),el('strong','number',c[1]),el('span','',c[3]));return b})));p.append(box('section-heading',el('h2','','Prioridades'),btn('Todas →',()=>navigate('tasks'))));let overdue=open.slice().sort((a,b)=>(a.dueDate||'9999').localeCompare(b.dueDate||'9999')).slice(0,5);p.append(overdue.length?box('card',...overdue.map(taskRow)):empty('Nenhuma pendência.','As tarefas abertas aparecerão aqui.',writeBtn('Criar tarefa',()=>taskDialog(),'outlined')));p.append(box('section-heading',el('h2','','Atividade recente'),btn('Notas →',()=>navigate('notes'))));const recent=notes.slice().sort((a,b)=>(b.updatedAt||'').localeCompare(a.updatedAt||'')).slice(0,4);p.append(recent.length?box('card',...recent.map(n=>row(box('grow',el('strong','',n.title||'Sem título'),el('small','',fmtDate(n.updatedAt))),btn('Abrir',()=>openNote(n.id),'outlined')))):empty('Nenhuma nota','Comece anotando uma ideia.'))}
  let localInstance={team:false,hostUrl:'',teamUrl:'',teamSaved:false};
  const isLoopback=()=>['127.0.0.1','localhost','[::1]'].includes(location.hostname)&&!window.MirandeskAndroid;
  const isHost=()=>isLoopback()&&!localInstance.team&&owner();
  let desktopRelease=null,desktopCheckFailed=false,desktopCheck=null,desktopDownloading=false;
  async function localConfig(){
    if(!isLoopback())throw Error('Abra o Orbis no computador para obter o código.');
    let lastError;
    for(let attempt=0;attempt<3;attempt++){
      const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),3500);
      try{
        const response=await fetch('/orbis/local',{method:'GET',headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin',signal:controller.signal});
        if(!response.ok){lastError=new Error('O serviço local respondeu HTTP '+response.status+'. Abra o executável do Orbis neste PC.');if(response.status<500)break;continue}
        const config=await response.json();
        if(!config||typeof config.token!=='string'||!/^[A-Za-z0-9_-]{32,160}$/.test(config.token)||!Array.isArray(config.pairingCodes))throw Error('Configuração local inválida. Reabra o Orbis.');
        localInstance={team:config.team===true,hostUrl:typeof config.hostUrl==='string'?config.hostUrl:'',teamUrl:typeof config.teamUrl==='string'?config.teamUrl:'',teamSaved:config.teamSaved===true,fingerprint:typeof config.fingerprint==='string'?config.fingerprint:''};return config;
      }catch(e){lastError=e instanceof TypeError||e.name==='AbortError'?Error('O servidor local não respondeu. Salve o que estiver editando, abra o Orbis no computador e tente novamente.'):e}
      finally{clearTimeout(timer)}
      if(attempt<2)await new Promise(r=>setTimeout(r,450*(attempt+1)))
    }
    throw lastError||Error('Servidor local indisponível.');
  }
  const releasePage='https://github.com/erikemiranda/orbis/releases';
  const updateLabels={checking:'Verificando…',current:'Atualizado',available:'Nova versão',offline:'Não verificado'};
  function updateIndicator(){
    const indicator=$('desktop-version');if(!S.token||!isLoopback()){indicator.hidden=true;return}
    const status=desktopRelease?.status||'offline',label=updateLabels[status]||updateLabels.offline;
    indicator.hidden=false;indicator.dataset.updateStatus=status;indicator.textContent='Orbis '+(desktopRelease?.currentVersion||'1.1.2')+' · '+label;indicator.title=indicator.textContent;
    indicator.setAttribute('aria-label','Atualizações: '+label);
  }
  function updateCard(){
    const status=desktopRelease?.status||'offline';let card=box('card update-card',el('div','eyebrow','ORBIS / ATUALIZAÇÕES'),el('h3','',updateLabels[status]||updateLabels.offline),el('p','muted tiny','Versão instalada: '+(desktopRelease?.currentVersion||'1.1.2')));
    if(status==='available'&&desktopRelease?.latestVersion)card.append(el('p','notice','Nova versão: '+desktopRelease.latestVersion));
    if(status==='offline')card.append(el('p','muted tiny','Não foi possível verificar a versão mais recente. Tente novamente quando houver internet.'));
    if(status==='checking')card.append(el('p','muted tiny','Consultando os lançamentos públicos do Orbis…'));
    if(desktopRelease?.checkedAt)card.append(el('p','muted tiny','Última consulta: '+new Date(desktopRelease.checkedAt).toLocaleString('pt-BR')));
    const actions=box('actions',btn('Verificar agora',guarded(async()=>{await checkDesktopVersion();refreshUpdateDialog()}),'outlined'));
    if(status==='available'&&desktopRelease.downloadAllowed===true&&isHost())actions.append(btn('Baixar nova versão',guarded(downloadDesktopUpdate),'primary'));
    else if(status==='available'&&localInstance.team)actions.append(btn('Voltar ao meu workspace',returnLocal,'outlined'));
    const releaseLink=el('a','outlined','Lançamentos públicos');releaseLink.href=releasePage;releaseLink.target='_blank';releaseLink.rel='noopener noreferrer';actions.append(releaseLink);card.append(actions,el('p','muted tiny','Nenhuma atualização é instalada automaticamente. Seus dados permanecem separados dos arquivos do programa.'));return card
  }
  function refreshUpdateDialog(){if($('dialog').open&&$('dialog-title').textContent==='Atualizações do Orbis')$('dialog-body').replaceChildren(updateCard())}
  async function checkDesktopVersion(){
    if(!isLoopback()||!S.token)return;
    if(desktopCheck)return desktopCheck;
    const token=S.token;desktopRelease={status:'checking',currentVersion:'1.1.2'};updateIndicator();refreshUpdateDialog();
    desktopCheck=(async()=>{try{
      for(let attempt=0;attempt<10;attempt++){
        const response=await fetch('/orbis/update/status'+(attempt===0?'?refresh=1':''),{headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin',signal:AbortSignal.timeout(6000)});
        if(!response.ok)throw Error('Não foi possível verificar a atualização.');
        const state=await response.json();
        if(!state||!Object.hasOwn(updateLabels,state.status)||typeof state.currentVersion!=='string')throw Error('Resposta de atualização inválida.');
        if(S.token!==token)return;
        desktopRelease=state;updateIndicator();refreshUpdateDialog();
        if(state.status!=='checking')return;
        await new Promise(r=>setTimeout(r,2000));
      }
      if(S.token===token){desktopRelease={status:'offline',currentVersion:'1.1.2'};updateIndicator();refreshUpdateDialog()}
    }catch{if(S.token===token){desktopRelease={status:'offline',currentVersion:'1.1.2'};updateIndicator();refreshUpdateDialog()}}finally{desktopCheck=null}})();
    return desktopCheck;
  }
  function desktopUpdateDialog(){dialog('Atualizações do Orbis',[updateCard()],null,{kicker:'ORBIS / VERSÃO'});if(!desktopRelease)checkDesktopVersion()}
  async function downloadDesktopUpdate(){
    if(!isHost()||desktopRelease?.status!=='available'||desktopRelease?.downloadAllowed!==true)throw Error('A atualização não está disponível para baixar neste workspace.');
    if(desktopDownloading)return;
    if(!confirm('Baixar a nova versão do Orbis para a pasta Downloads? O executável será verificado, mas não será aberto nem instalado automaticamente.'))return;
    const token=S.token;desktopDownloading=true;
    $('dialog-status').textContent='Baixando e verificando o executável…';
    try{
      const response=await fetch('/orbis/update/download',{method:'POST',headers:{'X-Orbis-Local':'1','Content-Type':'application/json'},body:JSON.stringify({confirm:true}),cache:'no-store',credentials:'same-origin'});
      const data=await response.json().catch(()=>({}));
      if(!response.ok||typeof data.path!=='string'||!data.path||!Number.isFinite(data.bytes)||!/^([a-f0-9]{64})$/i.test(data.sha256||''))throw Error(data.error||'Não foi possível baixar e verificar o executável.');
      if(S.token!==token)return;
      dialog('Atualização baixada',[el('p','notice','O executável foi baixado e verificado. Encerre o servidor local e abra o novo Orbis quando estiver pronto. Nenhuma instalação automática foi feita.'),el('div','token-result',data.path),el('p','muted tiny',fmtSize(data.bytes)),el('p','muted tiny','SHA-256: '+data.sha256)],null,{kicker:'ORBIS / VERSÃO'});
    }catch(e){$('dialog-status').textContent=e.message||'Falha no download.'}finally{desktopDownloading=false}
  }
  $('desktop-version').onclick=desktopUpdateDialog;
  async function copyPairing(code,text){
    if(navigator.clipboard?.writeText){try{await navigator.clipboard.writeText(code);notify('Código copiado.');return}catch{}}
    text.focus();text.select();try{if(document.execCommand('copy')){notify('Código copiado.');return}}catch{}
    notify('Código selecionado. Use Ctrl+C para copiar.');
  }
  async function pairingDialog(){
    let config;
    dialog('Parear com o celular',[el('p','notice','Consultando o servidor local…')],null,{kicker:'ORBIS / SINCRONIZAÇÃO LOCAL'});
    const session=S.token;
    try{config=await localConfig()}catch(e){
      if(S.token!==session||!$('dialog').open||$('dialog-title').textContent!=='Parear com o celular')return;
      dialog('Parear com o celular',[el('p','notice',e.message),el('p','muted tiny','O código não depende do GitHub nem da internet. Confirme que o executável está aberto e que o computador e celular estão na mesma rede.'),btn('Tentar novamente',guarded(pairingDialog),'primary')],null,{kicker:'ORBIS / SINCRONIZAÇÃO LOCAL'});return
    }
    if(S.token!==session||!$('dialog').open||$('dialog-title').textContent!=='Parear com o celular')return;
    const valid=config.pairingCodes.filter(x=>x&&typeof x.address==='string'&&typeof x.code==='string'&&validPairingCode(x.code));
    const instructions=el('ol','pairing-instructions');
    for(const step of ['Deixe o Orbis aberto neste computador e conecte os dois dispositivos à mesma rede Wi-Fi.','Abra o Orbis no Android e selecione parear com um computador.','Cole o código abaixo. A conexão verifica a identidade criptográfica deste computador.'])instructions.append(el('li','',step));
    let contents=[el('p','notice','Os dados permanecem no computador. Não é necessário criar uma conta nem usar um servidor externo.'),instructions,el('p','notice tiny','Guarde o código como uma senha: quem o possui pode acessar este workspace.')];
    if(valid.length){
      for(let x of valid){let code=textarea(x.code);code.className='pairing-code';code.readOnly=true;code.rows=4;code.setAttribute('aria-label','Código de pareamento '+x.address);let qr=el('canvas','pairing-qr');qr.setAttribute('role','img');qr.setAttribute('aria-label','QR Code de pareamento '+x.address);try{window.OrbisQR(x.code,qr)}catch{qr=null}contents.push(box('card pairing-card',el('strong','pairing-address',x.address),qr?box('pairing-visual',qr,el('p','muted tiny','Escaneie o QR Code para copiar o código no celular ou use o campo abaixo.')):null,code,btn('Copiar código',()=>copyPairing(x.code,code),'primary')))}
      contents.push(el('p','muted tiny','Se houver mais de um endereço, escolha o da rede à qual seu celular está conectado.'))
    }else contents.push(el('p','notice','Nenhuma interface de rede privada encontrada. Conecte este computador ao Wi-Fi ou à rede local e reabra o Orbis.'));
    contents.push(btn('Recarregar códigos',guarded(pairingDialog),'outlined'));
    dialog('Parear com o celular',contents,null,{kicker:'ORBIS / SINCRONIZAÇÃO LOCAL'});
  }
  async function stopLocalServer(){
    if(!isHost())throw Error('Apenas o computador que hospeda o workspace pode encerrar o servidor.');
    if(S.noteDirty&&!confirm('Sua nota tem alterações não salvas. Encerrar mesmo assim?'))return;
    if(S.upload&&!confirm('Um envio está em andamento. Encerrar mesmo assim?'))return;
    if(!confirm('Encerrar o servidor local do Orbis? O celular será desconectado até que você abra o Orbis novamente no computador.'))return;
    const response=await fetch('/orbis/stop',{method:'POST',headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin'});
    if(!response.ok)throw Error('Não foi possível encerrar o servidor.');
    $('dialog').close();logout(false);$('login-status').textContent='Servidor local encerrado. Abra o Orbis novamente no computador para continuar.';
  }
  // Appearance is a local preference; it is never transmitted to the workspace.
  const appearanceKey='orbis_appearance_v1',appearanceDefault={theme:'graphite',accent:'mint',custom:'#83d4c0',font:'jetbrains',size:'normal'};
  const themeChoices=[['graphite','Grafite'],['black','Preto puro'],['light','Claro'],['sepia','Sépia / quente']];
  const accentChoices=[['mint','Menta'],['blue','Azul'],['purple','Roxo'],['amber','Âmbar'],['red','Vermelho'],['green','Verde'],['cyan','Ciano'],['rose','Rosa'],['custom','Cor personalizada']];
  const fontChoices=[['jetbrains','JetBrains Mono'],['sans','Sans-serif do sistema'],['serif','Serifada do sistema'],['mono','Monoespaçada do sistema']];
  const sizeChoices=[['small','Pequeno'],['normal','Normal'],['large','Grande']];
  const accentColors={mint:'#83d4c0',blue:'#83b9ff',purple:'#c0a2ff',amber:'#f0ba69',red:'#f598a1',green:'#9dcc7a',cyan:'#79d8ed',rose:'#e5a0d1'};
  function cleanAppearance(a){a=a||{};const choice=(v,list,def)=>list.some(x=>x[0]===v)?v:def;return {theme:choice(a.theme,themeChoices,appearanceDefault.theme),accent:choice(a.accent,accentChoices,appearanceDefault.accent),custom:typeof a.custom==='string'&&/^#[a-f0-9]{6}$/i.test(a.custom)?a.custom.toLowerCase():appearanceDefault.custom,font:choice(a.font,fontChoices,appearanceDefault.font),size:choice(a.size,sizeChoices,appearanceDefault.size)}}
  let appearance=appearanceDefault;
  try{appearance=cleanAppearance(JSON.parse(localStorage.getItem(appearanceKey)||'null'))}catch{}
  const colorRGB=h=>[parseInt(h.slice(1,3),16),parseInt(h.slice(3,5),16),parseInt(h.slice(5,7),16)];
  const colorHex=a=>'#'+a.map(x=>Math.max(0,Math.min(255,Math.round(x))).toString(16).padStart(2,'0')).join('');
  const mixColor=(a,b,t)=>colorHex(colorRGB(a).map((x,i)=>x*(1-t)+colorRGB(b)[i]*t));
  const luminance=h=>colorRGB(h).map(v=>{v/=255;return v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4)}).reduce((n,x,i)=>n+x*[.2126,.7152,.0722][i],0);
  const contrast=(a,b)=>(Math.max(luminance(a),luminance(b))+.05)/(Math.min(luminance(a),luminance(b))+.05);
  function contrastColor(c,b,min){
    if(contrast(c,b)>=min)return c;
    const toward=contrast('#ffffff',b)>=contrast('#000000',b)?'#ffffff':'#000000';
    for(let i=1;i<=100;i++){let next=mixColor(c,toward,i/100);if(contrast(next,b)>=min)return next}
    return toward;
  }
  function applyAppearance(a,persist=false){
    a=cleanAppearance(a);const root=document.documentElement;
    root.dataset.theme=a.theme;root.dataset.font=a.font;root.dataset.size=a.size;
    const light=a.theme==='light'||a.theme==='sepia',bg=getComputedStyle(root).getPropertyValue('--tone-1b2227').trim()||'#1b2227';
    const raw=a.accent==='custom'?a.custom:accentColors[a.accent],accent=contrastColor(raw,bg,3);
    const ink=contrast('#000000',accent)>=contrast('#ffffff',accent)?'#000000':'#ffffff';
    const surface=mixColor(bg,accent,light?.16:.22),panel=mixColor(bg,accent,light?.08:.12);
    const fg=contrastColor(accent,surface,4.5),fgSoft=contrastColor(accent,bg,4.5);
    for(const [k,v] of Object.entries({'--accent':accent,'--accent-hover':contrastColor(mixColor(accent,light?'#000000':'#ffffff',.12),bg,3),'--accent-ink':ink,'--accent-surface':surface,'--accent-panel':panel,'--accent-border':contrastColor(accent,bg,3),'--accent-fg':fg,'--accent-fg-soft':fgSoft,'--accent-glow':accent+'2b'}))root.style.setProperty(k,v);
    if(persist){appearance=a;try{localStorage.setItem(appearanceKey,JSON.stringify(a))}catch{notify('A aparência foi aplicada, mas o dispositivo não conseguiu guardar a preferência.')}}
  }
  applyAppearance(appearance);
  function appearanceCard(){
    const before=cleanAppearance(appearance);
    const th=select(themeChoices,before.theme),ac=select(accentChoices,before.accent),font=select(fontChoices,before.font),size=select(sizeChoices,before.size),custom=input('color',before.custom);custom.className='appearance-custom';for(const [control,label] of [[th,'Tema'],[ac,'Cor de destaque'],[font,'Fonte'],[size,'Tamanho do texto'],[custom,'Cor personalizada']])control.setAttribute('aria-label',label);
    const customField=field('Cor de destaque personalizada',custom),sample=box('appearance-preview',el('div','eyebrow','PRÉVIA'),el('h2','','Seu espaço, do seu jeito.'),el('p','muted tiny','Notas, tarefas e calendário com a leitura que você preferir.'),box('preview-row',box('preview-dot'),el('span','', 'Conectado'),el('span','pill','Projeto'),el('span','primary','＋ Nova tarefa')),box('appearance-swatch'));
    function current(){return cleanAppearance({theme:th.value,accent:ac.value,custom:custom.value,font:font.value,size:size.value})}
    const palettes={graphite:['#1b2227','#253239','#e0eaeb'],black:['#020202','#0e0e0e','#e8e8e8'],light:['#f2f4f7','#eaecef','#2e353b'],sepia:['#f4ebdb','#ece3d3','#3c352b']};
    const thumbs=box('theme-tiles');const tiles=[];
    for(const [theme,themeLabel] of themeChoices)for(const [accent,accentLabel] of accentChoices.filter(x=>x[0]!=='custom')){const [bg,panel,ink]=palettes[theme],tint=contrastColor(accentColors[accent],bg,3);const thumb=box('theme-tile-art',box('theme-tile-side',el('i'),el('i'),el('i')),box('theme-tile-content',el('i'),box('theme-tile-row',el('i'),el('i')),el('i')));thumb.setAttribute('aria-hidden','true');const tile=btn('',()=>{th.value=theme;ac.value=accent;preview()},'theme-tile');tile.style.setProperty('--tile-bg',bg);tile.style.setProperty('--tile-panel',panel);tile.style.setProperty('--tile-ink',ink);tile.style.setProperty('--tile-accent',tint);tile.append(thumb,el('span','theme-tile-name',themeLabel+' / '+accentLabel));tile.setAttribute('aria-pressed','false');tiles.push({tile,theme,accent});thumbs.append(tile)}
    function preview(persist=true){customField.hidden=ac.value!=='custom';if(persist)applyAppearance(current(),true);for(const {tile,theme,accent} of tiles)tile.setAttribute('aria-pressed',String(theme===th.value&&accent===ac.value))}
    for(const node of [th,ac,font,size])node.onchange=preview;custom.oninput=preview;
    const reset=btn('Restaurar aparência padrão',()=>{th.value=appearanceDefault.theme;ac.value=appearanceDefault.accent;custom.value=appearanceDefault.custom;font.value=appearanceDefault.font;size.value=appearanceDefault.size;preview()},'outlined');
    preview(false);return box('card settings-appearance',el('h3','','Aparência'),el('p','notice tiny','As escolhas são aplicadas e salvas automaticamente neste aplicativo/navegador. A cor de destaque é ajustada automaticamente para manter contraste.'),el('h3','','Paletas prontas · 32 prévias'),thumbs,box('dialog-grid',field('Tema',th),field('Cor de destaque',ac)),customField,box('dialog-grid',field('Fonte',font),field('Tamanho do texto',size)),sample,reset,btn('Rever tour',showTour,'outlined'));
  }
  async function backupDialog(){
    if(!isHost())throw Error('Abra o Orbis no computador proprietário para criar o backup.');
    const endpoint='/orbis/backup',headers={'X-Orbis-Local':'1'};
    let r=await fetch(endpoint,{headers,cache:'no-store',credentials:'same-origin'});if(!r.ok)throw Error('O recurso de backup não está disponível.');
    let info=await r.json();if(!info.available)throw Error('O recurso de backup não está disponível.');
    let lastFolder='';try{lastFolder=localStorage.getItem('orbis_backup_folder_v1')||''}catch{};let folder=input('text',lastFolder,'Ex.: G:\\Meu Drive\\Backups\\Orbis');folder.required=true;
    let hints=box('stack');
    for(const path of (info.suggestedFolders||[]).filter(v=>typeof v==='string').slice(0,8))hints.append(btn(path,()=>{folder.value=path},'outlined'));
    const chooseFolder=btn('Escolher pasta…',guarded(async()=>{let picked=await fetch(endpoint+'/select',{method:'POST',headers,cache:'no-store',credentials:'same-origin'});let selection=await picked.json().catch(()=>({}));if(!picked.ok)throw Error(selection.error||'Não foi possível abrir o seletor. Informe o caminho manualmente.');if(typeof selection.folder==='string')folder.value=selection.folder}),'outlined');
    const consent=input('checkbox');const label=el('label','backup-consent');label.append(consent,el('span','','Entendo que o ZIP não é criptografado e pode conter dados pessoais. Se a pasta estiver sincronizada ao Drive, será enviado à minha conta do Google.'));
    dialog('Backup do workspace',[el('p','notice','Salve uma cópia manual dos dados e arquivos originais do Orbis em uma pasta local. Se você usa o Google Drive para computador, escolha uma pasta sincronizada para fazer o backup chegar ao Drive.'),field('Pasta existente no computador',folder),chooseFolder,hints,el('p','muted tiny','O backup não contém os códigos de acesso, credenciais ou transferências inacabadas. O arquivo não é usado para sincronizar o celular. Uma cópia grande pode pausar novas alterações enquanto é criada.'),label],async()=>{
      if(!folder.value.trim()||!consent.checked)throw Error('Escolha uma pasta e confirme que entende como o backup será armazenado.');
      $('dialog-status').textContent='Criando cópia local, aguarde…';
      const response=await fetch(endpoint,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({folder:folder.value.trim(),confirm:true}),cache:'no-store',credentials:'same-origin'});
      let data=await response.json().catch(()=>({}));if(!response.ok)throw Error(data.error||'Não foi possível criar o backup.');try{localStorage.setItem('orbis_backup_folder_v1',folder.value.trim())}catch{};
      dialog('Backup concluído',[el('p','notice','O ZIP foi criado no computador. Se esta pasta for sincronizada, o aplicativo Google Drive enviará a cópia à sua conta.'),el('div','token-result',data.path||'Arquivo criado'),el('p','muted tiny',fmtSize(data.bytes)+' · '+(data.files||0)+' arquivos originais'),el('p','muted tiny','SHA-256: '+(data.sha256||'—'))],null,{kicker:'ORBIS / BACKUP LOCAL'});return false
    },{submit:'Criar backup',kicker:'ORBIS / BACKUP LOCAL'});
  }
  function profileDialog(first=false){
    const current=S.session?.profile;if(!current){notify('Perfil indisponível. Conecte-se novamente.');return}
    let name=input('text',current.name||'','Seu nome'),chosen=current.avatar||'initials',photo=validAvatarImage(current.avatarImage)?current.avatarImage:'',photoEpoch=0,photoBusy=false;const token=S.token;name.required=true;name.maxLength=80;name.setAttribute('aria-label','Seu nome');
    let position=input('text',current.position||'','Ex.: Designer'),company=input('text',current.company||'','Ex.: Minha empresa');position.maxLength=120;company.maxLength=160;let avatarGrid=box('avatar-options'),preview=box('profile-preview'),pick=input('file'),photoStatus=el('p','muted tiny','A foto é recortada ao centro e compactada. Será visível aos membros deste espaço.');pick.accept='image/jpeg,image/png,image/webp,image/gif,image/bmp,image/avif';pick.setAttribute('aria-label','Escolher foto de perfil');const remove=btn('Remover foto',()=>{photoEpoch++;photo='';photoBusy=false;$('dialog-submit').disabled=false;pick.value='';draw()},'outlined');
    function draw(){preview.replaceChildren(avatarNode({name:name.value||'Seu nome',avatar:chosen,avatarImage:photo}),el('strong','',name.value||'Seu nome'));for(const b of avatarGrid.children){b.classList.toggle('selected',!photo&&b.dataset.avatar===chosen);b.setAttribute('aria-pressed',String(!photo&&b.dataset.avatar===chosen))}remove.hidden=!photo}
    for(const [key,icon] of Object.entries(avatars)){let b=btn(icon||'Aa',()=>{photoEpoch++;photoBusy=false;photo='';chosen=key;pick.value='';$('dialog-submit').disabled=false;draw()},'avatar-option',key==='initials'?'Iniciais':({planet:'Planeta',star:'Estrela',moon:'Lua',leaf:'Folha',cat:'Gato',fox:'Raposa',bird:'Pássaro',lightning:'Raio',flame:'Fogo',wave:'Onda',gem:'Gema',sun:'Sol'})[key]);b.dataset.avatar=key;avatarGrid.append(b)}name.oninput=draw;pick.onchange=async()=>{const file=pick.files?.[0];if(!file)return;const seq=++photoEpoch;photoBusy=true;$('dialog-submit').disabled=true;photoStatus.textContent='Preparando foto…';try{const data=await cropAvatarPhoto(file);if(seq!==photoEpoch||token!==S.token||!pick.isConnected)return;photo=data;photoStatus.textContent='Foto pronta. Salve o perfil para compartilhar.';draw()}catch(e){if(seq===photoEpoch&&pick.isConnected)photoStatus.textContent=e.message||'Não foi possível abrir a imagem.'}finally{if(seq===photoEpoch&&token===S.token&&pick.isConnected){photoBusy=false;$('dialog-submit').disabled=false;pick.value=''}}};draw();
    dialog(first?(owner()?'Configure seu perfil':'Bem-vindo à equipe'):'Meu perfil',[el('p','notice','Escolha como seus colegas verão você nas mensagens e nas tarefas.'),field('Seu nome',name),box('dialog-grid',field('Cargo (opcional)',position),field('Empresa (opcional)',company)),el('p','muted tiny','Cargo e empresa são informações de apresentação, não concedem permissões de administrador.'),el('div','eyebrow','AVATAR'),avatarGrid,field('Foto do dispositivo (opcional)',pick),photoStatus,remove,preview],async()=>{if(photoBusy)throw Error('Aguarde o preparo da foto.');let value=name.value.trim();if(value.length<1||value.length>80)throw Error('Informe um nome com até 80 caracteres.');let r=await request('profile_update',{method:'POST',space:'',body:{name:value,avatar:chosen,avatarImage:photo,position:position.value.trim(),company:company.value.trim()}});if(r.profile)S.session.profile=r.profile;await refreshSession();await refreshMembers(S.space,true);render();notify('Perfil atualizado.')},{submit:'Salvar perfil',kicker:'ORBIS / EQUIPE'});
    if(first){$('dialog-cancel').textContent='Decidir depois';$('dialog').addEventListener('close',async()=>{if($('dialog').open)return;const setup=owner()?await firstOpenStorage().catch(()=>false):false;if(!setup)maybeTour()},{once:true})}
  }
  function validPairingCode(code){return /^orbis1\|https:\/\/[^|]+\|[a-f0-9]{64}\|[A-Za-z0-9_-]{32,160}$/.test(code)}
  function inviteDialog(){
    if(!isHost()){notify('Crie os convites no computador proprietário, pela rede local.');return}
    if(!S.space)return;
    const sp=S.space,spaceName=S.session.spaces.find(x=>x.id===sp)?.name||'Espaço',name=input('text','','Ex.: Rafa'),role=select([['write','Editor · pode criar e editar'],['read','Leitura · somente consultar']],'write');
    name.required=true;name.maxLength=80;name.setAttribute('aria-label','Nome do convidado');role.setAttribute('aria-label','Permissão do convite');
    dialog('Convidar membro',[el('p','notice','Equipe: '+spaceName+'. Crie um código exclusivo para cada pessoa. Ela só terá acesso a este espaço.'),field('Nome do convidado',name),field('Permissão',role)],async()=>{
      if(S.space!==sp)throw Error('Espaço alterado. Abra o convite novamente.');
      const config=await localConfig(),addresses=config.pairingCodes.filter(x=>x&&typeof x.address==='string'&&validPairingCode(x.code));
      if(!addresses.length)throw Error('Nenhuma rede privada disponível. Conecte o computador à rede e reabra o Orbis.');
      const r=await request('space_token',{method:'POST',space:'',body:{spaceId:sp,role:role.value,label:name.value.trim()}});
      if(typeof r.token!=='string'||!/^[A-Za-z0-9_-]{32,160}$/.test(r.token))throw Error('Convite inválido.');
      await refreshMembers(sp,true);render();
      // Only scoped member token is emitted. Host pairing token never appears in this dialog.
      const codes=addresses.map(x=>({address:x.address,code:x.code.split('|').slice(0,3).concat(r.token).join('|')}));
      const content=[el('p','notice','Compartilhe este código somente com '+name.value.trim()+'. Ele não dá acesso aos seus espaços pessoais.'),el('p','muted tiny','No computador: Equipes → Participar de uma equipe. No Android: use o mesmo código na tela de pareamento. Ambos precisam ter acesso à rede local do computador anfitrião.')];
      for(const x of codes){const value=textarea(x.code);value.readOnly=true;value.className='pairing-code';value.setAttribute('aria-label','Código do convite');const qr=el('canvas','pairing-qr');qr.setAttribute('aria-label','QR do convite');try{window.OrbisQR(x.code,qr)}catch{}content.push(box('card pairing-card',el('strong','pairing-address',x.address),qr,value,btn('Copiar convite',()=>copyPairing(x.code,value),'primary')))}
      content.push(el('p','muted tiny','O convite só é exibido agora. Você pode revogar o acesso do membro na aba Equipes.'));
      dialog('Convite criado',content,null,{kicker:'ORBIS / CONVITE INDIVIDUAL'});return false;
    },{submit:'Gerar convite',kicker:'ORBIS / EQUIPE'});
  }
  function safeLoopbackURL(raw){try{const u=new URL(raw);return u.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(u.hostname)&&!u.username&&!u.password?u.href:''}catch{return ''}}
  async function joinTeamCode(value){
    if(!isHost())throw Error('Abra seu workspace local no computador.');
    const r=await fetch('/orbis/team/join',{method:'POST',headers:{'X-Orbis-Local':'1','Content-Type':'application/json'},body:JSON.stringify({code:value}),cache:'no-store',credentials:'same-origin'});
    const data=await r.json().catch(()=>({}));if(!r.ok)throw Error(data.error||'Não foi possível entrar na equipe.');
    const target=safeLoopbackURL(data.url);if(!target||new URL(target).origin===location.origin)throw Error('Endereço de conexão inválido.');location.assign(target);
  }
  async function rejoinSavedTeam(){const config=await localConfig();if(!config.teamSaved)throw Error('Nenhuma equipe salva.');const url=safeLoopbackURL(config.teamUrl);if(url&&new URL(url).origin!==location.origin){location.assign(url);return}await joinTeamCode('')}
  async function disconnectTeam(){if(!isHost())throw Error('Abra seu workspace local.');if(!confirm('Desconectar a equipe salva deste computador? Você poderá entrar novamente com um novo convite. O anfitrião mantém os dados.'))return;let r=await fetch('/orbis/team/leave',{method:'POST',headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin'});if(!r.ok)throw Error('Não foi possível desconectar a equipe.');await localConfig();render();notify('Conexão com a equipe removida.')}
  function joinTeamDialog(){
    if(!isHost()){notify('Abra a edição local do Orbis no seu computador para entrar em outra equipe.');return}
    const code=textarea('','Cole o código do convite (orbis1|https://...)');code.required=true;code.setAttribute('aria-label','Código do convite da equipe');
    dialog('Participar de uma equipe',[el('p','notice','Cole o convite individual recebido do anfitrião. Seu workspace local permanece separado. O computador anfitrião deve estar ligado e conectado à mesma rede privada.'),field('Código do convite',code)],async()=>{const value=code.value.trim();if(!validPairingCode(value))throw Error('Código de convite inválido. Confira com o anfitrião.');await joinTeamCode(value);return false},{submit:'Entrar na equipe',kicker:'ORBIS / REDE LOCAL'});
  }
  function returnLocal(){const url=safeLoopbackURL(localInstance.hostUrl);if(!url){notify('Reabra o Orbis no computador para voltar ao seu workspace.');return}if((S.noteDirty||S.upload)&&!confirm('Há trabalho em andamento. Voltar para seu workspace mesmo assim?'))return;location.assign(url)}
  async function revokeMember(m){if(!isHost()||m.role==='owner'||!m.active)return;if(!confirm('Revogar o acesso de '+profileName(m)+'? O histórico de mensagens e tarefas permanece.'))return;await request('space_token_revoke',{method:'POST',space:'',body:{id:m.id}});await refreshMembers(S.space,true);render();notify('Acesso revogado.')}
  function currentBrand(){const b=S.data?.branding||{};return {name:typeof b.name==='string'?b.name:'',logoFileId:typeof b.logoFileId==='string'?b.logoFileId:''}}
  function brandContent(target){
    const brand=currentBrand(),file=brand.logoFileId?find('files',brand.logoFileId):null,key=S.space+':'+brand.name+':'+brand.logoFileId+':'+(file?.updatedAt||'');
    if(target.dataset.brandKey===key)return;target.dataset.brandKey=key;target.replaceChildren();
    target.hidden=!brand.name&&!file;if(target.hidden)return;
    if(file&&!file.deletedAt&&['image/png','image/jpeg','image/webp'].includes(file.mime)){
      const img=el('img','workspace-logo');img.alt=brand.name?'Logo de '+brand.name:'Logo da empresa';img.hidden=true;target.append(img);
      const sp=S.space;getObjectURL(file,true).then(url=>{if(S.space===sp&&target.dataset.brandKey===key){img.src=url;img.hidden=false}}).catch(()=>{})
    }
    if(brand.name)target.append(el('strong','workspace-brand-name',brand.name))
  }
  function refreshBrandChrome(){const target=$('workspace-brand-sidebar'),img=$('workspace-brand-logo'),name=$('workspace-brand-name');if(!target||!img||!name)return;const brand=currentBrand(),file=brand.logoFileId?find('files',brand.logoFileId):null,valid=file&&!file.deletedAt&&['image/png','image/jpeg','image/webp'].includes(file.mime),key=JSON.stringify([S.space,brand.name,valid?file.id:'',valid?file.updatedAt:'']);if(target.dataset.brandKey===key)return;
    target.dataset.brandKey=key;name.textContent=brand.name.trim()||'Orbis';img.onerror=null;img.src='monogram.svg';img.alt='';target.classList.toggle('custom-brand',!!brand.name.trim()||!!valid);if(!valid)return;
    const sp=S.space,token=S.token;getObjectURL(file,true).then(url=>{if(S.space!==sp||S.token!==token||target.dataset.brandKey!==key)return;img.onerror=()=>{if(target.dataset.brandKey===key){img.onerror=null;img.src='monogram.svg';img.alt=''}};img.alt='Logo de '+name.textContent;img.src=url}).catch(()=>{if(target.dataset.brandKey===key)img.alt=''})
  }
  function brandBanner(){let n=box('workspace-brand brand-banner');brandContent(n);return n}
  function workspaceBrandDialog(){
    if(!owner()||!canWrite())return;
    let branding=currentBrand(),name=input('text',branding.name,'Ex.: Nome da empresa');name.maxLength=160;name.setAttribute('aria-label','Nome da empresa no espaço');
    const pick=input('file');pick.accept='image/png,image/jpeg,image/webp';pick.setAttribute('aria-label','Selecionar logo da empresa');
    const existing=select([['','Sem logo'],...active('files').filter(f=>(f.channelId||'general')==='general'&&['image/png','image/jpeg','image/webp'].includes(f.mime)&&f.bytes<=2*1024*1024).map(f=>[f.id,f.filename])],branding.logoFileId);existing.setAttribute('aria-label','Logo existente');
    dialog('Identidade da empresa',[el('p','notice','Personalize somente este espaço. O nome e o logo aparecem para todos os seus membros.'),field('Nome da empresa',name),brandBanner(),field('Logo existente',existing),field('Ou envie um novo logo',pick),el('p','muted tiny','PNG, JPEG ou WebP até 2 MiB e 2048 px. Recomendado: PNG transparente horizontal 640 × 160. Escolher “Sem logo” remove a associação, sem apagar o arquivo original.')],async()=>{
      let id=existing.value||'',f=pick.files?.[0],sp=S.space;
      if(f){if(!['image/png','image/jpeg','image/webp'].includes(f.type)||f.size>2*1024*1024)throw Error('Escolha PNG, JPEG ou WebP de até 2 MiB.');$('dialog-status').textContent='Enviando o logo…';let files=await uploadFiles([f],'');if(files.length!==1||sp!==S.space)throw Error('O logo não foi enviado.');id=files[0].id}
      await request('workspace_branding',{method:'POST',space:sp,body:{name:name.value.trim(),logoFileId:id}});await reload();render();notify('Identidade atualizada.');
    },{submit:'Salvar identidade',kicker:'ORBIS / IDENTIDADE DO ESPAÇO'});
  }
  let managerDays=30,managerReport=null,managerRequest=null;
  function renderManager(p){
    if(!owner()){p.append(empty('Acesso exclusivo','Esta área é reservada ao administrador.'));return}
    p.append(heading('Gestão.','Acompanhe o andamento das tarefas, sem monitoramento de pessoas.','ADMINISTRAÇÃO / ESTATÍSTICAS'));
    const period=select([['7','Últimos 7 dias'],['30','Últimos 30 dias'],['90','Últimos 90 dias'],['0','Todo o período']],String(managerDays));period.setAttribute('aria-label','Período do relatório');
    const body=box('manager-report');period.onchange=()=>{managerDays=Number(period.value);render()};
    p.append(box('toolbar',field('Período',period),btn('Atualizar',()=>{managerReport=null;render()},'outlined')),body);
    const key=S.space+':'+S.lastRevision+':'+managerDays;
    function draw(report){
      if(!owner()||!body.isConnected&&body.parentNode!==p)return;
      const t=report.totals||{},pct=n=>n==null?'—':Math.round(Number(n))+'%',hours=n=>n==null?'—':Number(n).toLocaleString('pt-BR',{maximumFractionDigits:1})+' h',num=n=>Number(n||0).toLocaleString('pt-BR');
      const stats=[['Tarefas',num(t.tasks)],['Concluídas',num(t.done)],['Em aberto',num(t.open)],['Em atraso',num(t.overdue)],['Taxa de conclusão',pct(t.completionRate)],['Concluídas no período',num(t.completedInPeriod)],['Tempo médio total',hours(t.avgElapsedHours)],['Tempo médio em andamento',hours(t.avgFlowHours)]];
      body.replaceChildren(box('grid manager-stats',...stats.map(([label,value])=>box('card manager-number',el('div','eyebrow',label),el('strong','',value)))),el('p','notice tiny','Contagens gerais refletem o quadro atual; o período filtra conclusões e tempos medidos. Tempo total mede criação até conclusão; tempo em andamento mede a primeira entrada em andamento até concluir. Não representa horas trabalhadas. Sem registro de tempo, aparece —.'));
      let members=(report.members||[]).slice().sort((a,b)=>Number(b.completedInPeriod||0)-Number(a.completedInPeriod||0)||profileName(a).localeCompare(profileName(b)));
      body.append(box('section-heading',el('h2','','Resultados por pessoa'),btn('Exportar CSV',()=>{let rows=[['Pessoa','Atribuídas','Concluídas','Em aberto','Em atraso','Concluídas no período (atribuídas)','Concluídas pela pessoa','Tempo total (h)','Tempo em andamento (h)'],...members.map(m=>[m.name,m.assigned,m.done,m.open,m.overdue,m.completedInPeriod,m.completedBy,m.avgElapsedHours,m.avgFlowHours])];const safe=v=>{v=String(v??'');if(/^[=+@-]/.test(v))v="'"+v;return '"'+v.replace(/"/g,'""')+'"'};let blob=new Blob(['\ufeff'+rows.map(r=>r.map(safe).join(';')).join('\n')],{type:'text/csv;charset=utf-8'}),url=URL.createObjectURL(blob),a=el('a');a.href=url;a.download='orbis-relatorio.csv';a.click();setTimeout(()=>URL.revokeObjectURL(url),5000)},'outlined')));
      for(const [rank,m] of members.entries()){let bar=el('progress');bar.max=100;bar.value=Math.max(0,Math.min(100,Number(m.completionRate)||0));body.append(box('card manager-member',box('row',el('strong','dim','#'+(rank+1)),personBadge(m),el('span','chip',m.id==='unassigned'?'Sem responsável':roleLabel(m.role))),el('p','muted tiny',num(m.assigned)+' atribuídas · '+num(m.done)+' concluídas · '+num(m.open)+' abertas · '+num(m.overdue)+' em atraso'),bar,el('p','muted tiny',pct(m.completionRate)+' concluídas · '+num(m.completedInPeriod)+' atribuídas concluídas no período · '+num(m.completedBy)+' concluídas pela pessoa'),el('p','muted tiny','Tempo total '+hours(m.avgElapsedHours)+' · em andamento '+hours(m.avgFlowHours))))}
      let daily=report.daily||[],max=Math.max(1,...daily.map(d=>Number(d.completed)||0));body.append(box('section-heading',el('h2','','Conclusões ao longo do tempo')));
      let chart=box('card manager-chart');for(const d of daily){let b=box('manager-day'),fill=box('manager-bar');fill.style.height=(100*(Number(d.completed)||0)/max)+'%';b.title=d.date+': '+d.completed;b.append(fill,el('span','',String(d.completed)),el('small','',d.date.slice(-5)));chart.append(b)}body.append(daily.length?chart:empty('Ainda sem conclusões','Os dados aparecerão conforme as tarefas forem concluídas.'));
    }
    if(managerReport?.key===key){draw(managerReport.data);return}
    body.append(empty('Carregando relatório…','Consultando as tarefas deste espaço.'));
    if(!S.offline){const pending=managerRequest?.key===key?managerRequest.promise:request('manager_report',{query:{days:managerDays}});managerRequest={key,promise:pending};pending.then(data=>{if(!owner()||key!==S.space+':'+S.lastRevision+':'+managerDays)return;managerReport={key,data};draw(data)}).catch(e=>{if(body.isConnected)body.replaceChildren(empty('Relatório indisponível.',e.message))}).finally(()=>{if(managerRequest?.promise===pending)managerRequest=null})}
  }
  function renderTeam(p){
    const me=S.session.profile||{},space=S.data?.space?.name||'Seu espaço';const actions=[btn('Meu perfil',()=>profileDialog(),'outlined')];if(owner()&&canWrite())actions.push(btn('Identidade da empresa',workspaceBrandDialog,'outlined'));
    if(isHost()){actions.push(btn('＋ Criar equipe',()=>newSpace(true),'outlined'),btn('＋ Convidar',()=>inviteDialog(),'primary'),btn('Participar de uma equipe',joinTeamDialog,'outlined'));if(localInstance.teamSaved)actions.push(btn('Reabrir equipe salva',guarded(rejoinSavedTeam),'outlined'),btn('Desconectar equipe salva',guarded(disconnectTeam),'danger'))}else if(localInstance.team)actions.push(btn('Voltar ao meu workspace',returnLocal,'outlined'));
    p.append(heading('Equipes.','Colabore em um espaço partilhado pela rede privada. Cada pessoa tem seu perfil e permissões.','ORGANIZAÇÃO / '+space,actions));
    const roster=S.members,live=roster.filter(x=>x.active!==false);
    p.append(box('card team-summary',personBadge(me),box('grow',el('strong','',space),el('p','muted tiny',live.length+' membro(s) ativo(s) · '+roleLabel(S.session.role))),el('span','chip',localInstance.team?'Equipe conectada':'Rede local')));
    p.append(box('section-heading',el('h2','','Membros'),btn('Atualizar',guarded(async()=>{await refreshMembers(S.space,true);render()}),'outlined')));
    if(!roster.length)p.append(empty('Nenhum membro carregado.','A lista será atualizada quando houver conexão ao anfitrião.'));
    for(const m of roster){const assignments=active('tasks').filter(t=>t.assigneeId===m.id&&t.status!=='done').length;const name=profileName(m)+(m.id===me.id?' (você)':'');p.append(box('card team-member',avatarNode(m),box('grow',el('strong','',name),el('p','muted tiny',[m.position,m.company,roleLabel(m.role)].filter(Boolean).join(' · ')+' · '+(m.active===false?'Acesso revogado':m.configured===false?'Convite aguardando perfil':'Ativo')+' · '+assignments+' tarefa(s) aberta(s)')),m.active!==false&&isHost()&&m.role!=='owner'?btn('Revogar acesso',guarded(()=>revokeMember(m)),'danger'):null))}
    p.append(box('card',el('h3','','Conexão da equipe'),el('p','muted tiny','O computador anfitrião armazena e sincroniza os dados. A equipe não precisa de conta externa, mas todos precisam ter acesso à rede privada do anfitrião. Códigos individuais podem ser revogados.')));
  }
  const tourKey='orbis_intro_tour_v1';
  function maybeTour(){if(!S.token||document.querySelector('dialog[open]'))return;try{if(localStorage.getItem(tourKey)==='done')return}catch{};showTour()}
  function showTour(){
    const steps=[
      ['Bem-vindo ao Orbis','Seu workspace, sem uma conta obrigatória. No menu lateral, alterne entre ferramentas e escolha um espaço de trabalho. No celular, toque em ☰ para abrir o menu.','navigation'],
      ['Monte sua própria tela','Arraste uma ferramenta pelo menu lateral ou pelo puxador ⠿ até as bordas de um painel. Divida a tela em até quatro partes; arraste as divisórias para ajustar. O botão ＋ de cada painel também abre as opções de encaixe.','dock'],
      ['Organize o seu dia','Crie tarefas com prioridade, horários e prazos. Veja os mesmos compromissos no calendário, mude o status no Kanban ou acompanhe o cronograma. Na equipe, atribua responsáveis.','tasks'],
      ['Guarde ideias e arquivos','Crie notas, conecte referências ou arraste imagens em quadros visuais. O Chat recebe textos, imagens e arquivos originais; Arquivos mostra o espaço de armazenamento disponível.','chat'],
      isHost()?['Conecte seus dispositivos','Em Configurações, gere o código de pareamento para o Android ou convide membros de uma equipe. O computador anfitrião armazena os dados; mantenha-o ligado na mesma rede privada. A pasta central e os backups também ficam nas Configurações.','team']:['Conectado ao anfitrião','A conexão com o computador anfitrião mantém seus dados sincronizados na rede privada. No espaço de equipe, personalize seu nome e avatar; suas tarefas e mensagens identificam você.','team']
    ];
    let index=0;
    function finish(){try{localStorage.setItem(tourKey,'done')}catch{};$('dialog').close()}
    function visual(kind){
      const preview=box('tour-visual');
      if(kind==='dock'){preview.classList.add('tour-docking');preview.append(box('tour-mini-nav',el('span','','⠿  Notas'),el('span','','⠿  Tarefas'),el('span','','⠿  Agenda')),box('tour-mini-panels',box('tour-mini-panel',el('strong','','Notas'),el('span','tour-line'),el('span','tour-line short')),box('tour-mini-panel target',el('strong','','＋ Encaixar'),el('span','','Arraste aqui')),box('tour-mini-panel',el('strong','','Calendário'),el('span','tour-line')),box('tour-mini-panel',el('strong','','Cronograma'),el('span','tour-line short'))));return preview}
      const labels={navigation:['⌂  Visão geral','▤  Notas','☑  Tarefas','▦  Calendário'],tasks:['☑  Tarefas','▥  Kanban','▦  Calendário','≋  Cronograma'],chat:['▤  Notas','▧  Referências','◫  Chat','▱  Arquivos'],team:['◎  Equipes','Aa  Perfil',isHost()?'▱  Armazenamento':'✓  Sincronização', '⚙  Configurações']}[kind];
      preview.append(...labels.map((l,n)=>box('tour-tool'+(n===0?' selected':''),el('strong','',l))));return preview
    }
    function draw(){const [title,desc,kind]=steps[index],dots=box('tour-dots');for(let i=0;i<steps.length;i++)dots.append(el('span',i===index?'active':''));
      dialog(title,[box('tour-step',el('span','eyebrow','GUIA RÁPIDO · '+(index+1)+' / '+steps.length),dots),visual(kind),el('p','tour-description',desc),box('tour-controls',btn('Pular tour',finish,'subtle'),index?btn('Voltar',()=>{index--;draw()},'outlined'):null,btn(index===steps.length-1?'Concluir':'Próximo',()=>{if(index===steps.length-1)finish();else{index++;draw()}},'primary'))],null,{kicker:'ORBIS / PRIMEIRO ACESSO'});
      $('dialog-cancel').hidden=true;
      const d=$('dialog'),reset=()=>{if(d.open)return;d.removeEventListener('close',reset);$('dialog-cancel').hidden=false};d.addEventListener('close',reset);
    }
    draw();
  }
  const setupStorageKey=()=> 'orbis_storage_setup_v1:'+ (localInstance.fingerprint||'local');
  function rememberStorageSetup(){try{localStorage.setItem(setupStorageKey(),'chosen')}catch{}}
  async function firstOpenStorage(){
    if(!isHost()||document.querySelector('dialog[open]'))return;
    try{if(localStorage.getItem(setupStorageKey())==='chosen')return}catch{}
    const response=await fetch('/orbis/storage',{headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin',signal:AbortSignal.timeout(5000)});
    if(!response.ok)return;
    const info=await response.json();
    if(!info||typeof info.path!=='string'||!info.path||typeof info.external!=='boolean')return;
    if(info.external){rememberStorageSetup();return}
    if(!isHost()||document.querySelector('dialog[open]'))return;
    const free=S.storage?.physicalFreeBytes;
    const useDefault=()=>{rememberStorageSetup();$('dialog').close();maybeTour();notify('Pasta padrão mantida. Você pode alterá-la nas Configurações.')};
    dialog('Onde deseja salvar seus dados?',[el('p','notice','Bem-vindo ao Orbis! Escolha onde este computador armazenará suas notas, tarefas, conversas e arquivos originais.'),box('card setup-option',el('div','eyebrow','01 / PASTA LOCAL RECOMENDADA'),el('h3','','Neste computador'),el('div','token-result',info.path),Number.isFinite(free)?el('p','muted tiny',fmtSize(free)+' livres no disco'):el('p','muted tiny','Espaço livre não informado'),btn('Usar pasta padrão',useDefault,'primary')),box('card setup-option',el('div','eyebrow','02 / LOCAL PERSONALIZADO'),el('h3','','Outra pasta ou NAS'),el('p','muted tiny','Escolha uma pasta existente e vazia em outro disco ou na rede. A mudança copia e verifica os dados, preserva a pasta original e exige reabrir o Orbis.'),btn('Escolher outra pasta…',guarded(()=>centralStorageDialog(info)),'outlined')),box('card setup-option',el('div','eyebrow','03 / COLABORAR'),el('h3','','Entrar em uma equipe existente'),el('p','muted tiny','Se recebeu um convite, use o espaço que já está hospedado em outro computador. Seus dados locais ficam separados.'),btn('Entrar em equipe existente',joinTeamDialog,'outlined')),el('p','muted tiny','Você pode fechar esta janela e decidir depois em Configurações. Sem escolha, o Orbis usa a pasta padrão e perguntará novamente na próxima abertura.')],null,{kicker:'ORBIS / PRIMEIRA CONFIGURAÇÃO'});
    $('dialog-cancel').textContent='Decidir depois';
    const d=$('dialog');d.addEventListener('close',()=>{if(!d.open)maybeTour()},{once:true});
    return true;
  }
  async function centralStorageDialog(initialInfo=null){
    if(!isHost())throw Error('A configuração central é exclusiva do computador proprietário.');
    const endpoint='/orbis/storage',headers={'X-Orbis-Local':'1'};
    let info=initialInfo;
    if(!info){const r=await fetch(endpoint,{headers,cache:'no-store',credentials:'same-origin'});info=await r.json().catch(()=>({}));if(!r.ok)throw Error(info.error||'Não foi possível consultar o armazenamento ativo.');}
    const folder=input('text','','Ex.: Z:\\Equipe');folder.required=true;folder.setAttribute('aria-label','Pasta central existente');
    const choose=btn('Escolher pasta…',guarded(async()=>{const pick=await fetch(endpoint+'/select',{method:'POST',headers,cache:'no-store',credentials:'same-origin'});const choice=await pick.json().catch(()=>({}));if(!pick.ok)throw Error(choice.error||'Não foi possível abrir o seletor de pastas. Informe o caminho manualmente.');if(typeof choice.folder==='string')folder.value=choice.folder}),'outlined');
    const consent=input('checkbox'),label=el('label','backup-consent');label.append(consent,el('span','','Entendo que os dados serão copiados para uma pasta OrbisData dentro do destino escolhido; o original será mantido e o serviço parará para reiniciar com a nova localização.'));
    dialog('Armazenamento central / NAS',[el('p','notice','O computador anfitrião pode usar uma pasta do disco ou um compartilhamento NAS como armazenamento ativo das equipes. Isto não é um backup.'),box('card',el('div','eyebrow','LOCAL ATIVO'),el('div','token-result',info.path||'Não informado'),el('p','muted tiny',info.external?'Pasta central configurada':'Pasta padrão neste computador')),field('Pasta central existente',folder),choose,el('p','notice tiny','Use um único computador anfitrião para gravar no armazenamento. Não abra a mesma pasta OrbisData como servidor simultaneamente em outros PCs. Os clientes continuam conectando-se ao anfitrião pela rede privada.'),el('p','muted tiny','Conclua todos os envios antes de migrar. O destino precisa ser uma pasta existente, acessível e vazia. Se o NAS ficar indisponível, o Orbis não inicia com uma cópia local alternativa.'),label],async()=>{
      if(!folder.value.trim()||!consent.checked)throw Error('Escolha a pasta e confirme que entende a migração.');
      if(S.noteDirty||S.upload)throw Error('Salve sua nota e conclua os envios antes de migrar.');
      $('dialog-status').textContent='Copiando e verificando dados. Não feche o aplicativo…';
      const response=await fetch(endpoint,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({folder:folder.value.trim(),confirm:true}),cache:'no-store',credentials:'same-origin'});
      const data=await response.json().catch(()=>({}));if(!response.ok)throw Error(data.error||'Não foi possível migrar o armazenamento.');
      rememberStorageSetup();clearInterval(S.poll);dialog('Armazenamento migrado',[el('p','notice','A cópia foi verificada. Os dados originais foram preservados. Feche e reabra o Orbis para utilizar o novo armazenamento.'),el('div','token-result',data.path||'Novo local configurado'),el('p','muted tiny',fmtSize(data.bytes)+' · '+(data.files||0)+' arquivos copiados')],null,{kicker:'ORBIS / ARMAZENAMENTO CENTRAL'});return false
    },{submit:'Copiar e migrar',kicker:'ORBIS / ADMINISTRAÇÃO LOCAL'});
  }
  const hasQuickBrowser=()=>typeof window.MirandeskAndroid?.openInternalBrowser==='function';
  function quickBrowserURL(value){let text=String(value||'').trim();if(!text||text.length>2048)throw Error('Informe um endereço válido.');if(!/^[a-z][a-z0-9+.-]*:/i.test(text))text='https://'+text;
    let u;try{u=new URL(text)}catch{throw Error('Endereço inválido.')}if(!['https:','http:'].includes(u.protocol)||!u.hostname||u.username||u.password)throw Error('Use um endereço HTTP ou HTTPS sem credenciais.');return u.href
  }
  function openQuickURL(raw){
    const url=quickBrowserURL(raw);if(hasQuickBrowser()){if(window.MirandeskAndroid.openInternalBrowser(url)===false)throw Error('Não foi possível abrir o navegador rápido.');return}
    const a=el('a');a.href=url;a.target='_blank';a.rel='noopener noreferrer';a.referrerPolicy='no-referrer';document.body.append(a);a.click();a.remove()
  }
  function quickBrowserDialog(){
    const url=input('text','','https://exemplo.com');url.required=true;url.autofocus=true;url.maxLength=2048;const internal=hasQuickBrowser();
    dialog(internal?'Navegador rápido':'Navegador externo',[el('p','notice',internal?'Abre em uma janela de navegador isolada do workspace.':'Abre uma nova aba no navegador externo.'),field('Endereço',url)],()=>openQuickURL(url.value),{submit:internal?'Abrir navegador':'Abrir aba externa'})
  }
  function appendTextLinks(target,text){const re=/https?:\/\/[^\s<>"'\x60]+/gi;let at=0;
    for(const m of String(text).matchAll(re)){let raw=m[0].replace(/[.,;!?)}\]]+$/,'');target.append(document.createTextNode(text.slice(at,m.index)));try{quickBrowserURL(raw);target.append(btn(raw,guarded(()=>openQuickURL(raw)),'md-link',hasQuickBrowser()?'Abrir no navegador rápido: '+raw:'Abrir no navegador externo: '+raw))}catch{target.append(document.createTextNode(raw))}at=m.index+raw.length}
    target.append(document.createTextNode(text.slice(at)))
  }
  let settingsTopic='general';
  function openSettingsTopics(fields,kicker,brand){
    const groups=[
      ['general','Geral',/^(Mirandesk|Orbis) ·|^Sessão$/],
      ['profile','Equipe e perfil',/^(Equipe e perfil|Identidade da empresa)$/],
      ['appearance','Aparência',/^Aparência$/],
      ['layout','Layout e perfis',/^Perfis de tela$/],
      ['access','Acessos e permissões',/^Permissões de espaço$/],
      ['workspace','Espaços e armazenamento',/^(Espaços de trabalho|Armazenamento|Armazenamento central \/ NAS|Backup local \/ Google Drive)$/],
      ['sync','Sincronização e equipes',/^(Sincronização local|Equipe vinculada|Equipe remota)$/],
      ['updates','Atualizações',/^(Atualizações|Windows|Android)$/],
      ['browser','Navegador',/^(Navegador rápido|Navegador externo)$/],
      ['ai','Inteligência artificial',/^(IA local \/ ponte|IA opcional)$/],
      ['about','Sobre',/^Sobre$/]
    ];
    fields.push(box('card',el('h3','','Perfis de tela'),el('p','muted tiny','Salve disposições de painéis com nomes diferentes e restaure-as quando quiser.'),btn('Gerenciar perfis de tela',guarded(layoutPresetDialog),'outlined')));
    fields.push(box('card',el('h3','',hasQuickBrowser()?'Navegador rápido':'Navegador externo'),el('p','muted tiny',hasQuickBrowser()?'Abra uma página na janela isolada, sem compartilhar o ambiente do workspace.':'Abra uma página externa em uma nova aba.'),btn(hasQuickBrowser()?'Abrir navegador rápido':'Abrir navegador externo',quickBrowserDialog,'outlined')));
    fields.push(box('card',el('h3','','Sobre'),el('p','',brand),el('p','muted','Criado por Erike Miranda')));
    const activeGroups=groups.map(([id,label,match])=>({id,label,cards:fields.filter(card=>match.test(card.querySelector('h3')?.textContent||''))})).filter(g=>g.cards.length);
    const assigned=new Set(activeGroups.flatMap(g=>g.cards));const other=fields.filter(card=>!assigned.has(card));
    if(other.length)activeGroups.splice(activeGroups.length-1,0,{id:'other',label:'Outros',cards:other});
    const nav=box('settings-topics');nav.setAttribute('role','tablist');nav.setAttribute('aria-label','Tópicos das configurações');nav.setAttribute('aria-orientation','vertical');
    const compact=select(activeGroups.map(g=>[g.id,g.label]));compact.className='settings-compact';compact.setAttribute('aria-label','Tópico das configurações');
    const content=box('settings-content'),tabs=new Map(),panes=new Map();
    function choose(id,focus=false){if(!tabs.has(id))id=activeGroups[0].id;settingsTopic=id;compact.value=id;
      for(const [key,button] of tabs){const on=key===id;button.classList.toggle('active',on);button.setAttribute('aria-selected',String(on));button.tabIndex=on?0:-1;panes.get(key).hidden=!on}
      content.scrollTop=0;if(focus)tabs.get(id).focus({preventScroll:true})
    }
    for(const [index,g] of activeGroups.entries()){
      const tab=btn(g.label,()=>choose(g.id),'settings-topic');tab.id='settings-tab-'+g.id;tab.setAttribute('role','tab');tab.setAttribute('aria-controls','settings-pane-'+g.id);
      tab.addEventListener('keydown',e=>{const keys=['ArrowUp','ArrowDown','ArrowLeft','ArrowRight','Home','End'];if(!keys.includes(e.key))return;e.preventDefault();let i=e.key==='Home'?0:e.key==='End'?activeGroups.length-1:(index+(['ArrowUp','ArrowLeft'].includes(e.key)?-1:1)+activeGroups.length)%activeGroups.length;choose(activeGroups[i].id,true)});
      const pane=box('settings-pane',...g.cards);pane.id='settings-pane-'+g.id;pane.setAttribute('role','tabpanel');pane.setAttribute('aria-labelledby',tab.id);pane.tabIndex=0;nav.append(tab);content.append(pane);tabs.set(g.id,tab);panes.set(g.id,pane)
    }
    compact.onchange=()=>choose(compact.value);choose(settingsTopic);
    dialog('Configurações',[box('settings-layout',nav,compact,content)],null,{kicker,settings:true})
  }
  function settings(){let fields=[box('card',el('h3','','Orbis · Interface web'),el('p','muted tiny','Layout modular com até quatro ferramentas.')),box('card',el('h3','','Equipe e perfil'),el('p','muted tiny','Perfil pessoal, membros, convites e tarefas atribuídas.'),btn('Meu perfil',()=>profileDialog(),'outlined'),btn('Equipes',()=>{$('dialog').close();navigate('team')},'primary')),appearanceCard(),box('card',el('h3','','Sessão'),el('p','muted tiny','Acesso: '+(owner()?'Proprietário':S.session?.role==='read'?'Somente leitura':'Leitura e edição')))];
    if(isLoopback())fields.splice(1,0,box('card',el('h3','','Atualizações'),el('p','muted tiny',updateLabels[desktopRelease?.status||'offline']),btn('Verificar atualizações',desktopUpdateDialog,'primary')));
    if(owner()){
      fields.push(box('card',el('h3','','Identidade da empresa'),el('p','muted tiny','Nome e logo compartilhados com os membros deste espaço.'),btn('Personalizar empresa',workspaceBrandDialog,'outlined')));
      fields.push(box('card',el('h3','','Permissões de espaço'),el('p','muted tiny','Crie códigos separados para colaboradores ou assistentes. Cada código acessa somente o espaço escolhido.'),btn('Gerenciar acessos',guarded(accessTokens),'outlined')));
      fields.push(box('card',el('h3','','Espaços de trabalho'),el('p','muted tiny','Só é possível remover um espaço não padrão e vazio. Nenhum arquivo será apagado automaticamente.'),btn('Remover espaço vazio',()=>deleteSpaceDialog(),'outlined')));fields.push(box('card',el('h3','','Armazenamento'),el('p','muted tiny','Limite do aplicativo; não é a capacidade integral do seu disco.'),btn('Configurar cota',quotaDialog,'outlined')));
      fields.push(box('card',el('h3','','IA local / ponte'),el('p','muted tiny','Crie um código exclusivo para a ponte Ollama que roda no seu PC. Não dá acesso aos espaços.'),btn('Criar código da ponte',bridgeDialog,'outlined')));
    }
    if(isHost())fields.push(box('card',el('h3','','Sincronização local'),el('p','muted tiny','Conecte o aplicativo Android pela mesma rede Wi-Fi. O computador guarda os dados e deve permanecer ligado com o Orbis aberto.'),btn('Gerar código de pareamento',guarded(pairingDialog),'primary'),el('p','muted tiny','O servidor pode continuar em execução mesmo após fechar a janela. Para desligá-lo e desconectar o celular:'),btn('Encerrar servidor local',guarded(stopLocalServer),'outlined'),el('p','muted tiny','Windows · Orbis 1.1.2')));
    if(isHost())fields.push(box('card',el('h3','','Armazenamento central / NAS'),el('p','muted tiny','Escolha a pasta ativa onde o anfitrião mantém os dados. Migração verificada, sem apagar o original.'),btn('Configurar armazenamento central',guarded(()=>centralStorageDialog()),'outlined')));
    if(isHost())fields.push(box('card',el('h3','','Backup local / Google Drive'),el('p','muted tiny','Crie uma cópia manual em uma pasta do computador, inclusive uma pasta sincronizada pelo Google Drive.'),btn('Criar backup',guarded(backupDialog),'outlined')));
    else if(window.MirandeskAndroid)fields.push(box('card',el('h3','','Sincronização local'),el('p','muted tiny','Conectado ao workspace do seu computador. Para sincronizar, o computador precisa estar ligado, com o Orbis aberto, e na mesma rede Wi-Fi. As últimas notas, tarefas e agenda sincronizadas podem ser consultadas offline; novas alterações precisam de conexão. Backups em pasta Google Drive são criados somente no computador.'),...(window.MirandeskAndroid.changePairing?[btn('Trocar de computador',()=>window.MirandeskAndroid.changePairing(),'outlined')]:[])));
    if(isHost()&&localInstance.teamSaved)fields.push(box('card',el('h3','','Equipe vinculada'),btn('Reabrir equipe salva',guarded(rejoinSavedTeam),'outlined'),btn('Desconectar equipe salva',guarded(disconnectTeam),'danger')));
    if(localInstance.team)fields.push(box('card',el('h3','','Equipe remota'),el('p','muted tiny','Este espaço pertence ao anfitrião. Seus dados pessoais permanecem no Orbis local.'),btn('Voltar ao meu workspace',returnLocal,'outlined')));
    if(window.MirandeskAndroid)fields.push(box('card',el('h3','','Android'),el('p','muted tiny','Orbis 1.1.2 · edição local. O aplicativo verifica os lançamentos públicos ao abrir; nenhuma instalação automática.'),...(window.MirandeskAndroid.checkPublicUpdate||window.MirandeskAndroid.checkForUpdate?[btn('Verificar atualizações',()=>{if(window.MirandeskAndroid.checkPublicUpdate)window.MirandeskAndroid.checkPublicUpdate();else window.MirandeskAndroid.checkForUpdate(S.token)},'primary')]:[])));
    fields.push(box('card',el('h3','','IA opcional'),el('p','muted tiny','Todo o restante do Orbis funciona sem usar IA.'),btn('Abrir chat de IA',()=>{$('dialog').close();navigate('ai')},'outlined')));
    openSettingsTopics(fields,'ORBIS / CONTROLE LOCAL','Orbis')
  }
  function deleteSpaceDialog(){let sp=select(S.session.spaces.map(x=>[x.id,x.name]),S.space);dialog('Remover espaço vazio',[field('Espaço',sp),el('p','notice','O servidor recusará a remoção se houver dados ativos, arquivos na lixeira ou envios em andamento. A ação não apaga conteúdo existente.')],async()=>{if(!confirm('Remover definitivamente o espaço vazio '+sp.options[sp.selectedIndex].text+'?'))return false;let was=S.space===sp.value;await request('space_delete',{method:'POST',space:'',body:{spaceId:sp.value,confirm:true}});await refreshSession();if(was){S.space='';S.data=null;S.lastRevision=-1;if(S.session.spaces.length)await changeSpace(S.session.spaces[0].id)}render();notify('Espaço removido.')},{submit:'Remover'})}
  function quotaDialog(){let st=S.storage||{},quota=input('number',Math.round((st.quotaBytes||60*2**30)/2**30)),warn=input('number',Math.round((st.warningBytes||15*2**30)/2**30));quota.min=1;warn.min=0;dialog('Cota alocada',[field('Limite do aplicativo (GiB)',quota),field('Limite de alerta / espaço livre (GiB)',warn),el('p','notice tiny','A cota é específica do Orbis. O alerta não apaga arquivos. O disco do computador também tem seus próprios limites.')],async()=>{await request('storage_config',{method:'POST',space:'',body:{quotaBytes:Number(quota.value)*2**30,warningBytes:Number(warn.value)*2**30}});await refreshSession();render();notify('Cota atualizada.')})}
  async function accessTokens(){let r=await request('space_tokens',{space:''}),tokens=Array.isArray(r)?r:r.tokens||[];let f=[btn('＋ Criar código',tokenDialog,'primary')];for(let t of tokens.filter(t=>!t.revokedAt)){f.push(row(box('grow',el('strong','',t.label||'Código'),el('small','',(t.role||'')+' / '+(S.session.spaces.find(s=>s.id===t.spaceId)?.name||'Ponte local'))),btn('Revogar',async()=>{if(!confirm('Revogar este código agora?'))return;await guarded(async()=>{await request('space_token_revoke',{method:'POST',space:'',body:{id:t.id}});await accessTokens()})()},'danger')))}if(tokens.length===0)f.push(el('p','muted','Nenhum código adicional.'));dialog('Códigos de acesso',f,null)}
  function tokenDialog(){let sp=select(S.session.spaces.map(s=>[s.id,s.name]),S.space),role=select([['read','Somente leitura'],['write','Leitura e edição']],'read'),label=input('text','','Ex.: Colaborador');dialog('Novo código privado',[field('Espaço',sp),field('Permissões',role),field('Identificação',label)],async()=>{let r=await request('space_token',{method:'POST',space:'',body:{spaceId:sp.value,role:role.value,label:label.value.trim()}});showToken('Código do espaço',r.token);return false},{submit:'Gerar'})}
  function bridgeDialog(){let label=input('text','Meu PC');dialog('Código da ponte local',[field('Identificação',label),el('p','notice tiny','Este código serve apenas para enviar respostas do Ollama a solicitações de IA autorizadas. Insira no aplicativo/ponte no seu computador.')],async()=>{let r=await request('bridge_token',{method:'POST',space:'',body:{label:label.value.trim()}});showToken('Código da ponte',r.token);return false},{submit:'Gerar'})}
  function showToken(title,token){dialog(title,[el('p','notice','Guarde este código em local seguro. Ele só aparece uma vez.'),el('div','token-result',token),btn('Copiar código',guarded(async()=>{await navigator.clipboard.writeText(token);notify('Copiado.')}),'outlined')],null)}
  // Notes / bidirectional links / text editor; no interpreted HTML from stored data.
  async function newNote(){if(!canWrite())return;if(S.noteDirty)scheduleNoteDrafts(0);S.noteDirty=false;dockBodies.delete('notes');let r=await guarded(async()=>mutate('note',{id:normalId(),title:'Nova nota',body:'',links:[]}))();if(r){S.noteId=r.item?.id||active('notes').at(-1)?.id||'';S.noteDirty=false;dockBodies.delete('notes');navigate('notes');render();setTimeout(()=>document.querySelector('.note-title')?.select(),20)}}
  function openNote(id){if(S.noteDirty)scheduleNoteDrafts(0);S.noteId=id;S.noteDirty=noteDrafts.has(draftKey(S.space,id));dockBodies.delete('notes');navigate('notes');render()}
  function renderNotes(p){let all=active('notes');if(!all.some(n=>n.id===S.noteId))S.noteId=all[0]?.id||'';let current=find('notes',S.noteId);
    p.append(heading('Notas.','Ideias, conhecimento e referências conectadas.','ESCREVER / MARKDOWN',[btn('Rede de notas',()=>navigate('graph'),'outlined'),writeBtn('＋ Nova nota',newNote)]));
    let search=input('search',S.notesQuery,'Buscar notas…');search.oninput=()=>{S.notesQuery=search.value;fillList()};let sidebar=box('split-list'),list=box('');sidebar.append(search,list);
    function fillList(){list.replaceChildren(...all.filter(n=>((n.title||'')+' '+(n.body||'')).toLowerCase().includes(S.notesQuery.toLowerCase())).sort((a,b)=>(b.updatedAt||'').localeCompare(a.updatedAt||'')).map(n=>{let b=btn('',()=>openNote(n.id),'listing'+(n.id===current?.id?' active':''));b.append(el('strong','',n.title||'Sem título'),el('small','',fmtDate(n.updatedAt)));return motionCard(b,'note:'+n.id)}));if(!list.children.length)list.append(el('p','dim tiny','Nenhuma nota.'))}fillList();
    if(!current){p.append(box('split',sidebar,empty('Seu caderno começa aqui.','Crie uma nota e conecte-a com outras.',writeBtn('＋ Nova nota',newNote))));return}
    const space=S.space,key=draftKey(space,current.id),draft=noteDrafts.get(key);noteBases.set(key,draft?.base||noteSnapshot(current));S.noteDirty=!!draft;
    const value=draft?.value||current;let title=input('text',value.title||'','Título');title.className='note-title';title.maxLength=240;let body=textarea(value.body||'','Escreva em Markdown. Use [[Nome da nota]] para vincular.');body.className='note-body';body.maxLength=262144;let links=new Set(value.links||[]),preview=el('div','markdown'),editor=box('editor');
    const markDirty=()=>{const found=extractLinks(body.value,all);found.forEach(id=>{if(links.size<300)links.add(id)});editNoteDraft(space,current.id,current,{title:title.value.trim()||'Sem título',body:body.value,links:[...links]});status.textContent=draftStatus(noteDrafts.get(key))};
    title.oninput=body.oninput=markDirty;title.disabled=body.disabled=!['owner','write'].includes(S.session?.role);
    let status=el('span','muted tiny note-save-status',draftStatus(draft)),save=writeBtn('Salvar',guarded(async()=>{markDirty();const r=noteDrafts.get(key);if(r)r.error=false;await flushNoteDrafts()})),recoverCopy=writeBtn('Salvar cópia',guarded(()=>saveRecoveredCopy(space,current.id)),'outlined');recoverCopy.classList.add('note-recovery-copy');recoverCopy.hidden=!draft?.conflict;
    let linkContainer=box('note-links');function showLinks(){linkContainer.replaceChildren(...[...links].map(id=>find('notes',id)).filter(n=>n&&!n.deletedAt).map(n=>box('pill',btn(n.title,()=>openNote(n.id),'subtle'),canWrite()?btn('×',()=>{links.delete(n.id);markDirty();showLinks()},'subtle','Remover vínculo'):null)));if(!linkContainer.children.length)linkContainer.append(el('span','dim tiny','Nenhuma nota vinculada.'))}showLinks();
    let backlink=all.filter(n=>n.id!==current.id&&((n.links||[]).includes(current.id)||extractLinks(n.body||'',all).includes(current.id)));let previewing=false;let switchMode=btn('Visualizar',()=>{previewing=!previewing;body.hidden=previewing;preview.hidden=!previewing;switchMode.textContent=previewing?'Editar':'Visualizar';if(previewing)markdownInto(preview,body.value,all)},'outlined');preview.hidden=true;
    editor.append(title,box('actions',switchMode,save,status,recoverCopy,writeBtn('Vincular nota',()=>{if(links.size>=300){notify('Limite de 300 vínculos por nota.');return}let others=all.filter(n=>n.id!==current.id&&!links.has(n.id));if(!others.length){notify('Crie outra nota para vincular.');return}let s=select(others.map(n=>[n.id,n.title]));dialog('Vincular nota',[field('Nota relacionada',s)],()=>{links.add(s.value);markDirty();showLinks()})},'outlined'),writeBtn('Lixeira',guarded(async()=>{if(noteDrafts.has(key)){notify('Aguarde a sincronização do rascunho ou salve uma cópia antes de mover a nota.');return}if(confirm('Mover esta nota para a lixeira?')){S.noteDirty=false;await mutate('note',{id:current.id},'delete');S.noteId='';dockBodies.delete('notes');render()}}),'subtle')),body,preview,el('div','small-label','VÍNCULOS'),linkContainer,el('div','small-label','REFERÊNCIAS RECEBIDAS'),backlink.length?box('note-links',...backlink.map(n=>btn(n.title,()=>openNote(n.id),'pill'))):el('p','dim tiny','Nenhuma nota aponta para esta nota.'));
    const trashed=(S.data.notes||[]).filter(n=>n.deletedAt);if(trashed.length)editor.append(btn('Lixeira de notas ('+trashed.length+')',()=>dialog('Restaurar notas',trashed.map(n=>row(box('grow',el('strong','',n.title)),writeBtn('Restaurar',guarded(async()=>{await mutate('note',{id:n.id},'restore');$('dialog').close()}),'outlined'))),null),'subtle'));
    p.append(box('split',sidebar,editor));p.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='s'&&!save.disabled){e.preventDefault();save.click()}}
  }
  function extractLinks(body,notes){return [...body.matchAll(/\[\[([^\]]+)\]\]/g)].map(m=>notes.find(n=>n.title.toLowerCase()===m[1].trim().toLowerCase()||n.id===m[1])?.id).filter(Boolean)}
  function markdownInto(target,body,notes){target.replaceChildren();let code=false,block;for(let line of String(body).split('\n')){if(line.startsWith('```')){if(!code){block=el('pre','');target.append(block)}code=!code;continue}if(code){block.append(document.createTextNode(line+'\n'));continue}
      const heading=line.match(/^(#{1,6})\s+(.+)/), bullet=line.match(/^\s*[-*+]\s+(.+)/);let n=el(heading?(heading[1].length===1?'h2':'h3'):'div');let text=heading?heading[2]:bullet?'• '+bullet[1]:line;const re=/(\[\[[^\]]+\]\]|\*\*[^*]+\*\*|`[^`]+`)/g;let last=0;for(let m of text.matchAll(re)){appendTextLinks(n,text.slice(last,m.index));let t=m[0];if(t.startsWith('[[')){let match=notes.find(a=>a.id===t.slice(2,-2)||a.title.toLowerCase()===t.slice(2,-2).toLowerCase());n.append(match?btn(match.title,()=>openNote(match.id),'md-link'):el('span','dim',t))}else n.append(el(t.startsWith('**')?'strong':'code','',t.startsWith('**')?t.slice(2,-2):t.slice(1,-1)));last=m.index+t.length}appendTextLinks(n,text.slice(last)||'\u00a0');target.append(n)}}
  function renderGraph(p){const notes=active('notes');p.append(heading('Rede de notas.','Veja as conexões entre as suas ideias. Clique em um nó para abrir.','CONHECIMENTO / GRAFO',[btn('Voltar às notas',()=>navigate('notes'),'outlined')]));let search=input('search',S.graphQuery,'Filtrar notas…'),viewport=box('graph'),world=box('graph-world'),label=el('div','graph-label',notes.length+' nós');viewport.append(world,label);let pan=S.graphPan;const apply=()=>{world.style.transform='translate('+pan.x+'px,'+pan.y+'px) scale('+pan.k+')';label.textContent=notes.length+' nós · '+Math.round(pan.k*100)+'%'};function draw(){world.replaceChildren();let selected=notes.filter(n=>(n.title||'').toLowerCase().includes(S.graphQuery.toLowerCase()));let map={};const radius=Math.max(65,Math.min(1300,selected.length*28));let center={x:radius+100,y:radius+70};selected.forEach((n,i)=>{let a=i/Math.max(1,selected.length)*Math.PI*2-Math.PI/2;map[n.id]={x:selected.length===1?200:center.x+Math.cos(a)*radius,y:selected.length===1?140:center.y+Math.sin(a)*radius}});
      let svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('width','3000');svg.setAttribute('height','3000');world.append(svg);let edges=new Set();for(let n of selected)for(let id of new Set([...(n.links||[]),...extractLinks(n.body||'',notes)])){if(!map[id]||id===n.id)continue;let edge=[n.id,id].sort().join('/');if(edges.has(edge))continue;edges.add(edge);let l=document.createElementNS(svg.namespaceURI,'line');l.setAttribute('x1',map[n.id].x);l.setAttribute('y1',map[n.id].y);l.setAttribute('x2',map[id].x);l.setAttribute('y2',map[id].y);l.setAttribute('stroke','#686868');l.setAttribute('stroke-width','1.5');svg.append(l)}
      for(let n of selected){let b=btn(n.title||'Sem título',()=>openNote(n.id),'graph-node');b.style.left=map[n.id].x+'px';b.style.top=map[n.id].y+'px';world.append(b)}if(!selected.length)world.append(el('p','dim','Nenhuma nota.'));apply()}
    search.oninput=()=>{S.graphQuery=search.value;draw()};p.append(box('toolbar',search,btn('−',()=>{pan.k=Math.max(.15,pan.k*.8);apply()},'outlined','Diminuir zoom'),btn('＋',()=>{pan.k=Math.min(4,pan.k*1.25);apply()},'outlined','Aumentar zoom'),btn('Centralizar',()=>{Object.assign(pan,{x:30,y:30,k:1});apply()},'outlined')),viewport);attachPan(viewport,pan,apply,'.graph-node');draw()}
  function attachPan(viewport,pan,apply,excluded){let drag=null;viewport.addEventListener('pointerdown',e=>{if(e.target.closest(excluded||'.canvas-item')||e.button!==0)return;drag={x:e.clientX-pan.x,y:e.clientY-pan.y};viewport.setPointerCapture(e.pointerId)});viewport.addEventListener('pointermove',e=>{if(drag){pan.x=e.clientX-drag.x;pan.y=e.clientY-drag.y;apply()}});const end=()=>{drag=null};viewport.addEventListener('pointerup',end);viewport.addEventListener('pointercancel',end);viewport.addEventListener('wheel',e=>{e.preventDefault();let r=viewport.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top,old=pan.k;pan.k=Math.min(4,Math.max(.15,pan.k*Math.exp(-e.deltaY*.0015)));pan.x=x-(x-pan.x)*pan.k/old;pan.y=y-(y-pan.y)*pan.k/old;apply()},{passive:false})}
  // Tasks, Kanban, calendar and timeline are views of the same underlying task records.
  const kanbanColumns=()=>Array.isArray(S.data?.kanbanColumns)&&S.data.kanbanColumns.length?S.data.kanbanColumns:Object.entries(statusNames).map(([id,title])=>({id,title,kind:id}));
  const taskColumn=(t,columns=kanbanColumns())=>columns.find(c=>c.id===t.kanbanColumnId)||columns.find(c=>c.id===t.status)||columns.find(c=>c.kind===t.status)||columns[0];
  const defaultColumn=kind=>kanbanColumns().find(c=>c.id===kind&&c.kind===kind)||kanbanColumns().find(c=>c.kind===kind);
  const canConfigureKanban=()=>canWrite()&&(owner()||S.data?.space?.kind!=='team');
  function kanbanManager(){
    if(!canConfigureKanban())return;
    const original=kanbanColumns().map(c=>({...c}));let draft=original.map(c=>({...c})),moves={};
    const list=box('kanban-config-list');
    const newTitle=input('text','','Ex.: Backlog, Sprint ou Revisão');newTitle.setAttribute('aria-label','Nome da nova coluna');newTitle.maxLength=160;
    const newKind=select(Object.entries(statusNames),'todo');newKind.setAttribute('aria-label','Categoria da nova coluna');
    function draw(){
      list.replaceChildren(...draft.map((c,index)=>{
        const count=(S.data.tasks||[]).filter(t=>taskColumn(t,original)?.id===c.id||moves[taskColumn(t,original)?.id]===c.id).length;
        const title=input('text',c.title);title.maxLength=160;title.setAttribute('aria-label','Nome da coluna '+(index+1));title.oninput=()=>c.title=title.value;
        const up=btn('↑',()=>{[draft[index-1],draft[index]]=[draft[index],draft[index-1]];draw()},'outlined','Mover coluna '+c.title+' para cima');up.disabled=index===0;
        const down=btn('↓',()=>{[draft[index],draft[index+1]]=[draft[index+1],draft[index]];draw()},'outlined','Mover coluna '+c.title+' para baixo');down.disabled=index===draft.length-1;
        const same=draft.filter(x=>x.id!==c.id&&x.kind===c.kind);
        const dest=select(same.map(x=>[x.id,x.title]),same[0]?.id);dest.setAttribute('aria-label','Destino dos cartões de '+c.title);
        const remove=btn('Remover',()=>{if(!same.length)return;let replacement=dest.value;if(!draft.some(x=>x.id===replacement&&x.kind===c.kind))return;if(count&&!confirm('Mover '+count+' cartão(ões) de '+c.title+' para '+draft.find(x=>x.id===replacement).title+' e remover a coluna?'))return;for(let k of Object.keys(moves))if(moves[k]===c.id)moves[k]=replacement;if(original.some(x=>x.id===c.id))moves[c.id]=replacement;draft=draft.filter(x=>x.id!==c.id);draw()},'danger','Remover coluna '+c.title);remove.disabled=!same.length;
        return box('card kanban-config-row',field('Nome da coluna',title),box('kanban-config-meta',el('span','chip',statusNames[c.kind]),el('span','muted tiny',count+' cartão(ões)'),up,down),same.length?field('Mover cartões para, ao remover',dest):el('p','muted tiny','Mantenha ao menos uma coluna nesta categoria.'),remove)
      }));
    }
    function add(){let title=newTitle.value.trim();if(!title){notify('Informe o nome da nova coluna.');return}if(draft.length>=60){notify('Limite de 60 colunas.');return}draft.push({id:normalId(),title,kind:newKind.value});newTitle.value='';draw()}
    draw();dialog('Configurar colunas',[el('p','notice','Personalize os nomes e a ordem do quadro. A categoria define o ciclo da tarefa (a fazer, em andamento, concluído). Remover uma coluna move seus cartões, sem concluir tarefas por acidente.'),list,box('card',el('h3','','Nova coluna'),field('Nome da nova coluna',newTitle),field('Categoria',newKind),btn('Adicionar coluna',add,'outlined'))],async()=>{
      let columns=draft.map(c=>({...c,title:c.title.trim()}));if(columns.some(c=>!c.title))throw Error('Preencha o nome de todas as colunas.');if(!Object.keys(statusNames).every(kind=>columns.some(c=>c.kind===kind)))throw Error('Mantenha ao menos uma coluna de cada categoria.');const sp=S.space;
      await request('kanban_columns',{method:'POST',space:sp,body:{columns,moves,expectedColumns:original}});if(sp===S.space){await reload();render()}notify('Colunas salvas.');
    },{submit:'Salvar colunas',kicker:'ORBIS / KANBAN'});
  }
  function taskDialog(task={},defaults={}){if(!canWrite()){dialog(task.title||'Tarefa',[el('p','mono',task.description||'Sem descrição'),el('p','muted',statusNames[task.status]+' · '+(task.dueDate?taskWhen(task.dueDate,task.dueTime):'Sem prazo')),taskPeople(task)],null);return;}let t={status:'todo',priority:'normal',recurrence:'none',...defaults,...task},title=input('text',t.title||'','O que precisa ser feito?');title.required=true;title.autofocus=true;let desc=textarea(t.description||'','Detalhes'),st=select(kanbanColumns().map(c=>[c.id,c.title+' · '+statusNames[c.kind]]),taskColumn(t)?.id),prio=select(Object.entries(prioNames),t.priority),start=input('date',t.startDate||''),due=input('date',t.dueDate||''),startTime=input('time',t.startTime||''),dueTime=input('time',t.dueTime||''),proj=input('text',t.project||'','Ex.: Meu projeto'),rec=select([['none','Não repetir'],['daily','Diariamente'],['weekly','Semanalmente'],['monthly','Mensalmente']],t.recurrence||'none'),note=select([['','Sem nota'],...active('notes').map(n=>[n.id,n.title])],t.noteId||''),parent=select([['','Sem tarefa-pai'],...active('tasks').filter(x=>x.id!==t.id&&x.parentId!==t.id).map(x=>[x.id,x.title])],t.parentId||'');
    const candidates=S.members.filter(m=>m.active!==false&&['owner','write'].includes(m.role));if(t.assigneeId&&!candidates.some(m=>m.id===t.assigneeId))candidates.push({id:t.assigneeId,name:(t.assigneeName||member(t.assigneeId)?.name||'Membro')+' (inativo)'});
    const assignee=select([['','Sem responsável'],...candidates.map(m=>[m.id,profileName(m)])],t.assigneeId||'');assignee.setAttribute('aria-label','Responsável');
    dialog(t.id?'Editar tarefa':'Nova tarefa',[field('Título',title),field('Descrição',desc),field('Responsável',assignee),t.id?taskPeople(t):null,box('dialog-grid',field('Coluna do Kanban',st),field('Prioridade',prio),field('Data de início',start),field('Hora de início (opcional)',startTime),field('Data do prazo',due),field('Hora do prazo (opcional)',dueTime),field('Projeto',proj),field('Recorrência',rec),field('Nota relacionada',note),field('Tarefa-pai',parent)),t.id?box('actions',writeBtn('＋ Subtarefa',()=>taskDialog({},{parentId:t.id,project:t.project}),'outlined'),writeBtn('Mover à lixeira',guarded(async()=>{if(confirm('Mover esta tarefa para a lixeira?')){await mutate('task',{id:t.id},'delete');$('dialog').close();render()}}),'danger')):null].filter(Boolean),async()=>{if(start.value&&due.value&&start.value>due.value)throw new Error('O prazo deve ser igual ou posterior ao início.');if((startTime.value&&!start.value)||(dueTime.value&&!due.value))throw new Error('Escolha a data correspondente ao horário.');if(start.value&&start.value===due.value&&startTime.value&&dueTime.value&&dueTime.value<startTime.value)throw new Error('O horário do prazo não pode ser anterior ao início.');await saveTask({...t,id:t.id||normalId(),title:title.value.trim(),description:desc.value,status:kanbanColumns().find(c=>c.id===st.value)?.kind||'todo',kanbanColumnId:st.value,priority:prio.value,startDate:start.value,dueDate:due.value,startTime:startTime.value,dueTime:dueTime.value,project:proj.value.trim(),recurrence:rec.value,noteId:note.value,parentId:parent.value,assigneeId:assignee.value,order:t.order??nextOrder()},task.status,true);render();notify('Tarefa salva.')})}
  const nextOrder=()=>Math.min(1e9,Math.max(0,...active('tasks').map(t=>Number(t.order)||0))+1);
  const nextZ=id=>Math.min(1e6,Math.max(0,...active('boardItems').filter(i=>i.boardId===id).map(i=>Number(i.z)||0))+1);
  async function saveTask(item,oldStatus,edited=false){
    if(item.status==='done'&&oldStatus!=='done'){const sp=S.space;await request('task_complete',{method:'POST',space:sp,body:{id:item.id,...(edited?{item}: {})}});if(sp===S.space)await reload();try{window.MirandeskAndroid?.refreshTasksWidget?.()}catch{}return}
    await mutate('task',item)
  }
  function taskRow(t){const ch=input('checkbox');ch.checked=t.status==='done';ch.disabled=!canWrite();ch.setAttribute('aria-label','Concluir '+t.title);ch.onchange=guarded(async()=>{let status=ch.checked?'done':'todo';await saveTask({...t,status,kanbanColumnId:defaultColumn(status)?.id||status},t.status,true)});let note=find('notes',t.noteId),parent=find('tasks',t.parentId);let detail=[t.project,parent?'Subtarefa de '+parent.title:'',t.startDate&&t.startTime?'Início '+taskWhen(t.startDate,t.startTime):'',t.dueDate?'Prazo '+taskWhen(t.dueDate,t.dueTime):'',t.recurrence!=='none'&&t.recurrence?'Recorrente':'',note?'Nota: '+note.title:''].filter(Boolean).join(' · ');return motionCard(row(ch,box('grow',el('strong',t.status==='done'?'dim':'',t.title),el('small','',detail||'Sem prazo'),taskPeople(t)),el('span','chip '+(t.priority==='high'?'high':''),prioNames[t.priority]||'Normal'),el('span','chip '+(t.status==='done'?'done':''),statusNames[t.status]||'A fazer'),box('actions',note?btn('Nota',()=>openNote(note.id),'subtle'):null,btn('Editar',()=>taskDialog(t),'outlined'))),'task:'+t.id)}
  function filteredTasks(){let q=S.taskQuery.trim().toLowerCase();return active('tasks').filter(t=>((t.title||'')+' '+(t.description||'')+' '+(t.project||'')+' '+(t.assigneeName||'')+' '+(t.createdByName||'')).toLowerCase().includes(q)&&(S.taskFilter==='all'||t.status===S.taskFilter||S.taskFilter==='open'&&t.status!=='done')).sort((a,b)=>Number(a.order||0)-Number(b.order||0))}
  function renderTasks(p){p.append(heading('Tarefas.','Prazos, prioridades, projetos e próximos passos.','ORGANIZAÇÃO / LISTAS',[writeBtn('＋ Nova tarefa',()=>taskDialog())]));let q=input('search',S.taskQuery,'Buscar tarefas ou projetos…'),filter=select([['all','Todas'],['open','Abertas'],...Object.entries(statusNames)],S.taskFilter),list=box('filetable');let repaint=()=>{let tasks=filteredTasks();list.replaceChildren(...(tasks.length?tasks.map(taskRow):[empty('Nenhuma tarefa aqui.','Ajuste os filtros ou crie uma tarefa.',writeBtn('Criar tarefa',()=>taskDialog(),'outlined'))]))};q.oninput=()=>{S.taskQuery=q.value;repaint()};filter.onchange=()=>{S.taskFilter=filter.value;repaint()};p.append(box('toolbar',q,filter),list);repaint();let trash=(S.data.tasks||[]).filter(t=>t.deletedAt);if(trash.length)p.append(btn('Lixeira de tarefas ('+trash.length+')',()=>dialog('Restaurar tarefas',trash.map(t=>row(box('grow',el('strong','',t.title)),writeBtn('Restaurar',guarded(async()=>{await mutate('task',{id:t.id},'restore');$('dialog').close()}),'outlined'))),null),'subtle'))}
  function renderKanban(p){
    const columns=kanbanColumns();
    p.append(heading('Kanban.','Arraste cartões entre as etapas ou altere a coluna.','ORGANIZAÇÃO / QUADRO',[writeBtn('＋ Cartão',()=>taskDialog()),(()=>{let b=btn('Configurar colunas',kanbanManager,'outlined');b.disabled=!canConfigureKanban();return b})()]));
    const wrap=box('kanban');
    const move=(t,target)=>saveTask({...t,status:target.kind,kanbanColumnId:target.id},t.status,true);
    for(const [index,c] of columns.entries()){
      const ts=active('tasks').filter(t=>taskColumn(t,columns)?.id===c.id).sort((a,b)=>Number(a.order||0)-Number(b.order||0));
      const col=box('kanban-col',box('kanban-head',box('',el('h3','',c.title),el('small','dim',ts.length+' cartões · '+statusNames[c.kind])),writeBtn('＋',()=>taskDialog({},{status:c.kind,kanbanColumnId:c.id}),'icon','Adicionar cartão em '+c.title)));col.dataset.column=c.id;
      col.ondragover=e=>{if(canWrite()){e.preventDefault();col.classList.add('drag-over')}};col.ondragleave=()=>col.classList.remove('drag-over');
      col.ondrop=guarded(async e=>{e.preventDefault();col.classList.remove('drag-over');let t=find('tasks',e.dataTransfer.getData('text/plain'));if(t&&taskColumn(t,columns)?.id!==c.id&&canWrite())await move(t,c)});
      for(const t of ts){let card=box('kanban-card',el('h3','',t.title),el('small','',[(t.project||''),t.dueDate?taskWhen(t.dueDate,t.dueTime):'Sem prazo'].filter(Boolean).join(' · ')),el('span','chip',prioNames[t.priority]||'Normal'),taskPeople(t));motionCard(card,'task:'+t.id);card.draggable=canWrite();card.ondragstart=e=>{e.dataTransfer.setData('text/plain',t.id);e.dataTransfer.effectAllowed='move'};card.onclick=e=>{if(e.target===card||e.target===card.firstElementChild)taskDialog(t)};let next=columns[(index+1)%columns.length];card.append(box('actions',btn('Editar',()=>taskDialog(t),'subtle'),writeBtn('Mover →',guarded(()=>move(t,next)),'outlined','Mover para '+next.title)));col.append(card)}wrap.append(col)
    }p.append(wrap)
  }
  function datetimeLocal(s){if(!s)return '';let d=new Date(s);if(isNaN(d))return s.slice(0,16);return localDate(d)+'T'+String(d.getHours()).padStart(2,'0')+':'+String(d.getMinutes()).padStart(2,'0')}
  function eventDialog(ev={},date=today()){let title=input('text',ev.title||'','Título');title.required=true;let start=input('datetime-local',datetimeLocal(ev.start)||date+'T09:00'),end=input('datetime-local',datetimeLocal(ev.end)||date+'T10:00'),desc=textarea(ev.notes||'','Anotações'),t=select([['','Sem tarefa'],...active('tasks').map(a=>[a.id,a.title])],ev.taskId||''),n=select([['','Sem nota'],...active('notes').map(a=>[a.id,a.title])],ev.noteId||'');dialog(ev.id?'Editar evento':'Novo evento',[field('Título',title),field('Início',start),field('Fim',end),field('Notas',desc),field('Tarefa',t),field('Nota',n),ev.id?writeBtn('Mover à lixeira',guarded(async()=>{if(confirm('Mover evento para a lixeira?')){await mutate('event',{id:ev.id},'delete');$('dialog').close();render()}}),'danger'):null].filter(Boolean),async()=>{if(!start.value||!end.value||end.value<start.value)throw new Error('Selecione um intervalo válido.');await mutate('event',{...ev,id:ev.id||normalId(),title:title.value.trim(),start:new Date(start.value).toISOString(),end:new Date(end.value).toISOString(),notes:desc.value,taskId:t.value,noteId:n.value});render()})}
  function renderCalendar(p){let mode=S.calendarMode,d=S.calendarDate;let start=new Date(d);if(mode==='month'){start.setDate(1);start.setDate(1-start.getDay())}else if(mode==='week'){start.setDate(start.getDate()-start.getDay())}let total=mode==='month'?42:mode==='week'?7:1;let month=d.toLocaleDateString('pt-BR',{month:'long',year:'numeric'});p.append(heading('Calendário.','Organize eventos e os prazos das suas tarefas.','TEMPO / AGENDA',[writeBtn('＋ Evento',()=>eventDialog({},localDate(d)))]));let shift=n=>{if(mode==='month'){d.setDate(1);d.setMonth(d.getMonth()+n)}else d.setDate(d.getDate()+n*(mode==='week'?7:1));render()};let datePick=input('date',localDate(d));datePick.onchange=()=>{S.calendarDate=new Date(datePick.value+'T12:00:00');render()};p.append(box('toolbar',btn('‹',()=>shift(-1),'outlined','Período anterior'),btn('Hoje',()=>{S.calendarDate=new Date();render()},'outlined'),btn('›',()=>shift(1),'outlined','Próximo período'),el('strong','',mode==='month'?month:fmtDate(localDate(d))),datePick,box('top-spacer'),...['day','week','month'].map((v,i)=>btn(['Dia','Semana','Mês'][i],()=>{S.calendarMode=v;render()},'pill'+(mode===v?' active':'')))));let grid=box('calendar-grid '+mode);if(mode!=='day')['DOM','SEG','TER','QUA','QUI','SEX','SÁB'].forEach(v=>grid.append(el('div','weekday',v)));for(let i=0;i<total;i++){let cd=new Date(start);cd.setDate(start.getDate()+i);let key=localDate(cd),tasks=active('tasks').filter(t=>t.dueDate===key||t.startDate===key),events=active('events').filter(e=>{let s=localDate(new Date(e.start)),end=localDate(new Date(e.end));return s<=key&&key<=end});let cell=box('calendar-cell '+mode+(cd.getMonth()!==d.getMonth()&&mode==='month'?' outside':'')+(key===today()?' today':''),box('cal-day',el('span','date',mode==='day'?fmtDate(key):cd.getDate()),writeBtn('＋',()=>eventDialog({},key),'icon','Criar evento em '+fmtDate(key))));events.sort((a,b)=>a.start.localeCompare(b.start)).forEach(ev=>cell.append(btn((mode==='month'?'':new Date(ev.start).toLocaleTimeString('pt-BR',{hour:'2-digit',minute:'2-digit'})+' ')+ev.title,()=>eventDialog(ev),'cal-entry')));tasks.forEach(t=>{let times=t.startDate===key&&t.dueDate===key&&t.startTime&&t.dueTime?t.startTime+'–'+t.dueTime:t.dueDate===key?t.dueTime:t.startTime;let b=btn((t.status==='done'?'✓ ':'☑ ')+(times?times+' ':'')+t.title,()=>taskDialog(t),'cal-entry task');b.title=(times?times+' · ':'')+t.title;cell.append(b)});grid.append(cell)}p.append(grid)}
  function renderTimeline(p){const task=active('tasks'),scheduled=task.filter(t=>t.startDate||t.dueDate),undated=task.filter(t=>!t.startDate&&!t.dueDate);p.append(heading('Cronograma.','Acompanhe etapas e duração de cada tarefa.','TEMPO / LINHA DO TEMPO',[writeBtn('＋ Tarefa',()=>taskDialog())]));let zoom=select([['21','Compacto'],['31','Normal'],['54','Detalhado']],String(S.timelineZoom));zoom.onchange=()=>{S.timelineZoom=Number(zoom.value);render()};p.append(box('toolbar',field('Escala',zoom)));if(!scheduled.length){p.append(empty('Sem datas programadas.','Defina início e prazo nas tarefas para visualizar o cronograma.',writeBtn('Criar tarefa',()=>taskDialog())))}else{let min=scheduled.reduce((a,t)=>[a,t.startDate||t.dueDate].sort()[0],today()),max=scheduled.reduce((a,t)=>[a,t.dueDate||t.startDate].sort().at(-1),today());let days=Math.min(366,Math.max(14,difference(max,min)+1));let wrap=box('timeline-scroll'),inner=box('timeline-inner');let w=S.timelineZoom;inner.style.width=(200+days*w)+'px';let head=box('tl-head');head.style.gridTemplateColumns='200px repeat('+days+','+w+'px)';head.append(el('div','tl-label','Tarefa / dia'));for(let i=0;i<days;i++){let date=new Date(min+'T12:00:00');date.setDate(date.getDate()+i);head.append(el('div','tl-cell',date.getDate()+'/'+(date.getMonth()+1)))}inner.append(head);for(let t of scheduled){let r=box('tl-row');r.style.gridTemplateColumns='200px repeat('+days+','+w+'px)';let label=btn(t.title,()=>taskDialog(t),'tl-label');label.style.gridRow='1';label.style.gridColumn='1';r.append(label);for(let i=0;i<days;i++){let c=el('div','tl-cell');c.style.gridRow='1';c.style.gridColumn=String(i+2);r.append(c)}let a=Math.max(0,difference(t.startDate||t.dueDate,min)),b=Math.min(days-1,difference(t.dueDate||t.startDate,min));if(a<days&&b>=a){let bar=btn(t.title,()=>taskDialog(t),'tl-bar '+(t.status==='done'?'done':''));bar.title=t.title+' · '+taskWhen(t.startDate,t.startTime)+' → '+taskWhen(t.dueDate,t.dueTime);bar.style.gridRow='1';bar.style.gridColumn=(a+2)+' / '+(b+3);r.append(bar)}inner.append(r)}wrap.append(inner);p.append(wrap,el('p','notice tiny',days===366?'Janela de até 366 dias; altere as datas para visualizar períodos posteriores.':'Arraste horizontalmente para navegar pelo período.'))}if(undated.length){p.append(box('section-heading',el('h2','','Sem data')),box('card',...undated.map(taskRow)))}}
  // Resumable originals: bounded 4 MiB chunks, SHA-256 before/after network, no recompression.
  const CHUNK=4*1024*1024;
  async function hashFile(file,onProgress,signal){let h=new StreamSHA256();for(let offset=0;offset<file.size;offset+=CHUNK){if(signal?.aborted)throw new DOMException('Pausado','AbortError');let part=new Uint8Array(await file.slice(offset,Math.min(offset+CHUNK,file.size)).arrayBuffer());h.update(part);onProgress?.(Math.min(1,(offset+part.length)/file.size))}return h.hex()}
  async function hashBlob(blob){let h=new StreamSHA256();h.update(new Uint8Array(await blob.arrayBuffer()));return h.hex()}
  function promptFiles(cb,board=false){if(!canWrite())return notify('Este acesso é somente leitura.');let i=$(board?'board-input':'file-input');i.value='';i.onchange=()=>{const files=[...i.files];if(files.length)guarded(cb)(files)};i.click()}
  async function uploadFiles(files,folder='',onFile,channelId=''){if(!canWrite())throw Error('Apenas leitura.');if(S.upload)throw Error('Aguarde ou pause o envio atual.');let sp=S.space,ctrl=new AbortController();S.upload={controller:ctrl,sp};let out=[];$('upload-progress').hidden=false;try{for(let f of files){if(ctrl.signal.aborted)throw new DOMException('Pausado','AbortError');$('upload-name').textContent=f.name;$('upload-detail').textContent='Verificando arquivo original · '+fmtSize(f.size);$('upload-bar').value=0;let sha=await hashFile(f,v=>$('upload-bar').value=v*.13,ctrl.signal);let totalChunks=Math.max(1,Math.ceil(f.size/CHUNK));let meta={filename:f.name,mime:f.type||'application/octet-stream',bytes:f.size,chunkSize:CHUNK,totalChunks,sha256:sha,folderId:folder||'',...(channelId?{channelId}:{})};
        let st=await request('upload_start',{method:'POST',space:sp,body:meta,signal:ctrl.signal});let up=st.uploadId,chunkSize=st.chunkSize||CHUNK;if(!up&&st.file){out.push(st.file);if(onFile)await onFile(st.file);continue}if(!up)throw Error('O servidor não retornou a identificação do envio.');S.upload.id=up;let received=new Set((st.received||[]).map(Number));totalChunks=Math.max(1,Math.ceil(f.size/chunkSize));for(let n=0;n<totalChunks;n++){if(ctrl.signal.aborted)throw new DOMException('Pausado','AbortError');if(!received.has(n)){let piece=f.slice(n*chunkSize,Math.min((n+1)*chunkSize,f.size));let ph=await hashBlob(piece);await request('upload_chunk',{method:'POST',space:sp,raw:true,body:piece,headers:{'Content-Type':'application/octet-stream','X-Content-SHA256':ph},query:{uploadId:up,index:n},signal:ctrl.signal})}$('upload-bar').value=.13+.85*(n+1)/totalChunks;$('upload-detail').textContent='Enviando parte '+(n+1)+' de '+totalChunks+' · '+fmtSize(f.size)}
        $('upload-detail').textContent='Validando SHA-256 completo…';let done=await request('upload_finish',{method:'POST',space:sp,body:{uploadId:up},signal:ctrl.signal});if(!done.file)throw Error('O servidor não confirmou o arquivo.');if(done.file.sha256&&done.file.sha256.toLowerCase()!==sha.toLowerCase())throw Error('Hash original divergente.');out.push(done.file);$('upload-bar').value=1;if(onFile)await onFile(done.file);
      }notify(out.length+' arquivo(s) enviado(s) sem alteração.');return out;
    }catch(e){if(e.name==='AbortError')notify('Envio pausado. Selecione o mesmo arquivo para retomar as partes já enviadas.');else notify(e.message+' Selecione o mesmo arquivo para retomar.');return out}finally{S.upload=null;$('upload-progress').hidden=true;if(sp===S.space){await refreshSession().catch(()=>{});await reload()}}}
  $('upload-cancel').onclick=()=>S.upload?.controller.abort();
  async function getFileBlob(f,inline=false,sp=S.space){let res=await request('download',{raw:true,space:sp,query:{id:f.id,...(inline?{inline:'1'}:{})}});return await res.blob()}
  async function getObjectURL(f,inline=true){let sp=S.space,key=sp+':'+f.id+':'+f.updatedAt+':'+inline;if(S.urls.has(key))return S.urls.get(key);let b=await getFileBlob(f,inline,sp);let u=URL.createObjectURL(b);if(sp!==S.space||!find('files',f.id)){URL.revokeObjectURL(u);throw Error('Espaço alterado.')}S.urls.set(key,u);return u}
  async function downloadFile(f){if(!f||f.deletedAt)throw Error('Arquivo indisponível.');if(window.MirandeskAndroid?.downloadFile){window.MirandeskAndroid.downloadFile(S.space,f.id,f.filename,S.token);notify('Preparando o download do original…');return}
    // Stream directly to a chosen path when the browser allows it. Fallback blobs are bounded to save memory.
    if(window.showSaveFilePicker){try{let handle=await window.showSaveFilePicker({suggestedName:f.filename});let stream=await handle.createWritable();try{let r=await request('download',{raw:true,query:{id:f.id}});let rd=r.body.getReader(),h=new StreamSHA256(),bytes=0;while(true){let part=await rd.read();if(part.done)break;h.update(part.value);bytes+=part.value.length;await stream.write(part.value)}if(bytes!==Number(f.bytes)||f.sha256&&h.hex()!==f.sha256.toLowerCase())throw Error('Download incompleto ou SHA-256 divergente.');await stream.close();notify('Arquivo original salvo.')}catch(e){await stream.abort().catch(()=>{});throw e}return}catch(e){if(e.name==='AbortError')return;if(e.name!=='SecurityError'&&e.name!=='NotAllowedError'&&e.name!=='TypeError')throw e}}
    if(f.bytes>512*1024*1024)throw Error('Este navegador não permite salvar arquivos grandes em fluxo. Use Chrome/Edge no PC ou o aplicativo Android.');
    let b=await getFileBlob(f,false);if(b.size!==Number(f.bytes))throw Error('Download incompleto.');if(f.sha256&&await hashFile(b)!==f.sha256.toLowerCase())throw Error('SHA-256 divergente.');let url=URL.createObjectURL(b),a=el('a');a.href=url;a.download=f.filename;a.rel='noopener';document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),30000);notify('Download original preparado.')
  }
  function childrenOf(id){return active('folders').filter(f=>(f.parentId||'')===id)}
  function folderSize(id,seen=new Set()){if(seen.has(id))return 0;seen.add(id);return active('files').filter(f=>(f.folderId||'')===id).reduce((a,b)=>a+(Number(b.bytes)||0),0)+childrenOf(id).reduce((a,b)=>a+folderSize(b.id,seen),0)}
  function folderPath(id){let path=[],seen=new Set();while(id&&!seen.has(id)){seen.add(id);let f=find('folders',id);if(!f)break;path.unshift(f);id=f.parentId||''}return path}
  function fileAction(action,f,extra={}){return request(action,{method:'POST',body:{id:f.id,...extra}}).then(async r=>{await refreshSession().catch(()=>{});await reload();render();return r})}
  function folderDlg(f){let name=input('text',f?.name||'','Nome da pasta');name.required=true;dialog(f?'Renomear pasta':'Nova pasta',[field('Nome',name)],async()=>{await mutate('folder',{id:f?.id||normalId(),name:name.value.trim(),parentId:f?.parentId??S.fileFolder});render()})}
  function moveFile(f){let folders=active('folders').map(a=>[a.id,folderPath(a.id).map(x=>x.name).join(' / ')]);let to=select([['','/ Raiz'],...folders],f.folderId||'');dialog('Mover arquivo',[el('p','muted tiny',f.filename),field('Destino',to)],async()=>{await fileAction('file_move',f,{folderId:to.value});notify('Arquivo movido.')})}
  // Scoped file viewer. The PDF library and worker are served by this same
  // packaged app; only the selected, authenticated original is downloaded.
  let pdfReaderCleanup=null,pdfReaderGuard=null;
  function closePdfReader(closeDialog=false){const clean=pdfReaderCleanup;if(clean)clean();if(closeDialog&&$('dialog').open&&$('dialog').classList.contains('pdf-dialog'))$('dialog').close()}
  const isPdf=f=>f?.mime==='application/pdf'||/\.pdf$/i.test(f?.filename||'');
  async function openPrivatePdf(f){
    if(!f||f.deletedAt||!isPdf(f))throw Error('PDF indisponível.');
    if(!Number.isSafeInteger(Number(f.bytes))||f.bytes<1||f.bytes>40*1024*1024)throw Error('Este leitor abre PDFs de até 40 MiB. Use Baixar original para documentos maiores.');
    if(!/^[a-f0-9]{64}$/i.test(f.sha256||''))throw Error('O arquivo não possui uma identificação de integridade válida.');
    closePdfReader();const sp=S.space,token=S.token,id=f.id,controller=new AbortController();
    const permitted=()=>{const current=find('files',id);return S.space===sp&&S.token===token&&!!current&&!current.deletedAt&&current.sha256===f.sha256};
    let closed=false,job=null,doc=null,activeRender=null,activePage=null,pageNumber=1,zoom=1,busy=true,queuedPage=null,railMode='',railEpoch=0,thumbObserver=null,thumbJobs=new Set(),thumbChain=Promise.resolve();
    const canvas=el('canvas','pdf-page'),viewport=box('pdf-viewport',canvas),rail=box('pdf-rail'),layout=box('pdf-layout',rail,viewport),status=el('p','notice pdf-status','Verificando o original…');
    rail.hidden=true;canvas.setAttribute('aria-label','Página do documento PDF');
    const prev=btn('‹',()=>go(pageNumber-1),'outlined','Página anterior'),next=btn('›',()=>go(pageNumber+1),'outlined','Página seguinte');
    const less=btn('−',()=>{if(!busy){zoom=Math.max(.65,zoom-.2);void paint()}},'outlined','Diminuir zoom'),more=btn('＋',()=>{if(!busy){zoom=Math.min(2.2,zoom+.2);void paint()}},'outlined','Aumentar zoom');
    const fit=btn('Ajustar à largura',()=>{if(!busy){zoom=1;void paint()}},'outlined','Ajustar à largura');const pageLabel=el('span','chip pdf-page-number','Página —'),jump=input('number','1');jump.min=1;jump.step=1;jump.className='pdf-jump';jump.setAttribute('aria-label','Número da página');
    const jumpBtn=btn('Ir',()=>go(Number(jump.value)),'outlined','Ir à página');jump.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();jumpBtn.click()}};
    const thumbnailBtn=btn('Miniaturas',()=>showRail('thumbs'),'outlined'),outlineBtn=btn('Sumário',()=>showRail('outline'),'outlined'),searchBtn=btn('Pesquisar',()=>showRail('search'),'outlined');
    const controls=box('pdf-controls',prev,pageLabel,next,jump,jumpBtn,less,more,fit,thumbnailBtn,outlineBtn,searchBtn,btn('↓ Baixar original',guarded(()=>downloadFile(f)),'outlined'));
    function buttons(){prev.disabled=busy||!doc||pageNumber<=1;next.disabled=busy||!doc||pageNumber>=doc.numPages;less.disabled=busy||!doc||zoom<=.65;more.disabled=busy||!doc||zoom>=2.2;fit.disabled=busy||!doc;jump.disabled=jumpBtn.disabled=busy||!doc;thumbnailBtn.disabled=outlineBtn.disabled=searchBtn.disabled=!doc;pageLabel.textContent=doc?'Página '+pageNumber+' de '+doc.numPages+' · '+Math.round(zoom*100)+'%':'Página —';if(doc){jump.max=doc.numPages;jump.value=pageNumber}}
    function go(n){if(!doc||!Number.isInteger(n)||n<1||n>doc.numPages)return;if(busy){queuedPage=n;return}pageNumber=n;void paint()}
    function clearRail(){railEpoch++;thumbObserver?.disconnect();thumbObserver=null;for(const t of thumbJobs)try{t.cancel()}catch{}thumbJobs.clear();rail.replaceChildren()}
    function cleanup(){if(closed)return;closed=true;controller.abort();clearRail();try{activeRender?.cancel()}catch{};try{activePage?.cleanup()}catch{};try{Promise.resolve(job?.destroy()).catch(()=>{})}catch{};canvas.width=0;canvas.height=0;doc=null;activePage=null;activeRender=null;$('dialog').removeEventListener('close',cleanup);if(pdfReaderCleanup===cleanup){pdfReaderCleanup=null;pdfReaderGuard=null}}
    async function paint(){
      if(closed||!doc||!permitted())return;busy=true;buttons();status.textContent='Carregando página…';
      try{
        try{activePage?.cleanup()}catch{};activePage=await doc.getPage(pageNumber);if(closed||!permitted())return;
        const raw=activePage.getViewport({scale:1});let scale=Math.max(.1,(Math.max(150,viewport.clientWidth-20)/Math.max(1,raw.width))*zoom);
        const maxPixels=3_600_000,maxDim=3300;scale=Math.min(scale,maxDim/Math.max(raw.width,raw.height),Math.sqrt(maxPixels/Math.max(1,raw.width*raw.height)));
        const view=activePage.getViewport({scale});canvas.width=Math.max(1,Math.floor(view.width));canvas.height=Math.max(1,Math.floor(view.height));canvas.style.width=canvas.width+'px';canvas.style.height=canvas.height+'px';
        activeRender=activePage.render({canvasContext:canvas.getContext('2d',{alpha:false}),viewport:view});await activeRender.promise;if(closed||!permitted())return;
        viewport.scrollTop=0;activePage.cleanup();activePage=null;activeRender=null;status.textContent='Documento local verificado.';
        rail.querySelectorAll('.pdf-thumb-button').forEach(b=>b.classList.toggle('active',Number(b.dataset.page)===pageNumber))
      }catch(e){if(!closed)status.textContent='Não foi possível desenhar esta página. Tente baixar o PDF original.'}
      finally{busy=false;if(!closed){buttons();const n=queuedPage;queuedPage=null;if(n!==null&&n!==pageNumber)go(n)}}
    }
    function showRail(mode){
      if(!doc||closed)return;const was=railMode;clearRail();railMode=was===mode?'':mode;rail.hidden=!railMode;layout.classList.toggle('has-rail',!!railMode);
      for(const [k,b] of [['thumbs',thumbnailBtn],['outline',outlineBtn],['search',searchBtn]]){b.classList.toggle('active',k===railMode);b.setAttribute('aria-expanded',String(k===railMode))}
      if(railMode==='thumbs')drawThumbs(Math.floor((pageNumber-1)/24)*24);else if(railMode==='outline')void drawOutline();else if(railMode==='search')drawSearch();
      if(!busy)void paint()
    }
    function drawThumbs(offset){
      clearRail();const epoch=railEpoch,ok=()=>!closed&&permitted()&&railMode==='thumbs'&&railEpoch===epoch;
      const end=Math.min(doc.numPages,offset+24),thumbs=box('pdf-thumbs');
      rail.append(box('pdf-rail-controls',btn('‹',()=>drawThumbs(Math.max(0,offset-24)),'outlined','Miniaturas anteriores'),el('small','',String(offset+1)+'–'+end),btn('›',()=>drawThumbs(Math.min(Math.floor((doc.numPages-1)/24)*24,offset+24)),'outlined','Próximas miniaturas')),thumbs);
      thumbObserver=new IntersectionObserver(entries=>{for(const entry of entries)if(entry.isIntersecting){const c=entry.target;thumbObserver?.unobserve(c);thumbChain=thumbChain.then(async()=>{
        if(!ok()||!c.isConnected)return;let page=null,task=null;
        try{page=await doc.getPage(Number(c.dataset.page));if(!ok())return;const raw=page.getViewport({scale:1}),view=page.getViewport({scale:Math.min(120/raw.width,160/raw.height,1)});c.width=Math.max(1,Math.floor(view.width));c.height=Math.max(1,Math.floor(view.height));task=page.render({canvasContext:c.getContext('2d',{alpha:false}),viewport:view});thumbJobs.add(task);await task.promise;if(ok())c.classList.add('pdf-thumb-ready')}
        catch{}finally{if(task)thumbJobs.delete(task);if(page&&page!==activePage)try{page.cleanup()}catch{}}
      }).catch(()=>{})}},{root:rail,rootMargin:'100px'});
      for(let i=offset+1;i<=end;i++){const c=el('canvas','pdf-thumb-canvas');c.width=1;c.height=1;c.dataset.page=i;const button=btn('',()=>go(i),'pdf-thumb-button'+(i===pageNumber?' active':''),'Miniatura da página '+i);button.dataset.page=i;button.append(c,el('small','',String(i)));thumbs.append(button);thumbObserver.observe(c)}
    }
    async function drawOutline(){
      const epoch=railEpoch;rail.append(el('p','muted tiny','Carregando sumário…'));try{const items=await doc.getOutline();if(closed||railEpoch!==epoch||!permitted())return;rail.replaceChildren();
        if(!items?.length){rail.append(el('p','muted tiny','Este PDF não tem sumário incorporado.'));return}
        let count=0;const rows=box('pdf-outline');
        const walk=(source,depth)=>{for(const item of source||[]){if(count++>=350)return;const b=btn((depth?'↳ ':'')+String(item.title||'Seção'),guarded(async()=>{if(!item.dest||closed)return;let dest=typeof item.dest==='string'?await doc.getDestination(item.dest):item.dest;if(Array.isArray(dest)&&dest.length){let i=Number.isInteger(dest[0])?dest[0]:await doc.getPageIndex(dest[0]);go(i+1)}}),'outlined');b.disabled=!item.dest;b.title=item.dest?'Ir à seção interna':'Destino externo não aberto pelo leitor offline';rows.append(b);if(depth<12)walk(item.items,depth+1)}};
        walk(items,0);rail.append(rows);if(count>=350)rail.append(el('small','muted','Sumário exibido até 350 entradas.'))
      }catch{if(!closed&&railEpoch===epoch)rail.replaceChildren(el('p','muted tiny','Não foi possível ler o sumário.'))}
    }
    function drawSearch(){
      const query=input('search','','Pesquisar texto no PDF');query.setAttribute('aria-label','Texto para pesquisar no PDF');query.maxLength=160;
      const results=box('pdf-search-results'),label=el('p','muted tiny','Somente texto incorporado; páginas digitalizadas sem OCR não são pesquisáveis.');let generation=0;
      const run=async()=>{const term=query.value.trim().toLocaleLowerCase();if(!term)return;const sequence=++generation,epoch=railEpoch;results.replaceChildren();let found=0;
        const ok=()=>!closed&&railMode==='search'&&railEpoch===epoch&&sequence===generation&&permitted();
        try{for(let i=1;i<=doc.numPages&&found<200;i++){if(!ok())return;label.textContent='Pesquisando '+i+' de '+doc.numPages+'…';let p=await doc.getPage(i);let t='';try{const content=await p.getTextContent();t=content.items.map(x=>String(x.str||'')).join(' ')}finally{if(p!==activePage)try{p.cleanup()}catch{}}
          if(!ok())return;let at=t.toLocaleLowerCase().indexOf(term);if(at>=0){found++;const excerpt=t.slice(Math.max(0,at-38),at+term.length+55);results.append(btn('Página '+i+' · '+excerpt,()=>go(i),'outlined','Resultado na página '+i));if(found>=200)break}}
          if(ok())label.textContent=found?(found+' página(s) encontradas.'+(found>=200?' Exibição limitada aos primeiros 200 resultados.':'')):'Nenhum resultado na camada de texto.'
        }catch{if(ok())label.textContent='Pesquisa interrompida. Tente novamente.'}}
      const action=btn('Buscar',()=>void run(),'outlined','Buscar texto no PDF'),stop=btn('Parar',()=>{generation++;label.textContent='Pesquisa interrompida.'},'subtle');query.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();void run()}};
      rail.append(query,box('pdf-rail-controls',action,stop),label,results)
    }
    buttons();dialog(f.filename,[controls,layout,status],null,{kicker:'ACERVO / LEITOR PDF LOCAL',pdfReader:true});pdfReaderCleanup=cleanup;pdfReaderGuard=permitted;$('dialog').addEventListener('close',cleanup,{once:true});
    try{
      const response=await request('download',{space:sp,raw:true,signal:controller.signal,query:{id}});const blob=await response.blob();
      if(closed||!permitted())return;if(blob.size!==Number(f.bytes)||await hashFile(blob,undefined,controller.signal)!==f.sha256.toLowerCase())throw Error('O tamanho ou SHA-256 do arquivo não confere.');
      if(closed||!permitted())return;status.textContent='Abrindo o PDF…';const pdfjs=await import('./pdf.min.mjs');if(closed||!permitted())return;
      pdfjs.GlobalWorkerOptions.workerSrc=new URL('pdf.worker.min.mjs',location.href).href;
      job=pdfjs.getDocument({data:new Uint8Array(await blob.arrayBuffer()),disableFontFace:true,isEvalSupported:false,useSystemFonts:false,disableAutoFetch:true,disableRange:true,disableStream:true,enableXfa:false});if(closed||!permitted()){await job.destroy();return}
      doc=await job.promise;if(closed||!permitted())return;await paint()
    }catch(e){if(!closed){status.textContent=e?.name==='PasswordException'?'Este PDF está protegido por senha. Use Baixar original.':(e.message||'Não foi possível abrir o PDF.');busy=false;buttons()}}
  }
  function openFileFromManager(f){return isPdf(f)?openPrivatePdf(f):downloadFile(f)}
  function fileTypeMark(f){const m=String(f?.mime||'');if(isPdf(f))return 'PDF';if(m.startsWith('image/'))return 'IMG';if(m.startsWith('audio/'))return 'ÁUDIO';if(m.startsWith('video/'))return 'VÍDEO';const ext=String(f?.filename||'').split('.').at(-1);return /^[a-z0-9]{1,7}$/i.test(ext||'')?ext.toUpperCase():'ARQ'}
  function fileProvenance(f){const name=String(f.uploadedByName||'').trim();return box('file-provenance',name?personBadge({id:f.uploadedBy,name,avatar:f.uploadedByAvatar||'initials'},'Enviado por ',true):el('span','muted tiny','Remetente não identificado'),el('small','muted',fmtDate(f.createdAt)))}
  function fileGridEntry(f,actions,folder=false){
    const name=folder?f.name:f.filename,preview=box('file-preview',el('span','file-type-mark',folder?'▱ PASTA':fileTypeMark(f)));
    if(!folder&&!S.fileTrash&&chatImage(f)){let im=el('img','file-thumb');im.alt='Miniatura '+name;im.loading='lazy';preview.append(im);observeThumb(im,f)}
    const item=box('file-tile',btn('',folder?()=>{if(!S.fileTrash){S.fileFolder=f.id;S.fileQuery='';render()}}:guarded(()=>openFileFromManager(f)),'file-tile-open',(folder?'Abrir pasta ':isPdf(f)?'Ler PDF ':'Abrir arquivo ')+name),actions);
    const open=item.firstElementChild;open.disabled=S.fileTrash;open.append(preview,el('strong','file-tile-name',name),el('small','muted',fmtSize(folder?folderSize(f.id):f.bytes)+(folder?' · '+fmtDate(f.createdAt):'')));if(!folder)open.append(fileProvenance(f));return item
  }
  function renderFiles(p){if(S.fileFolder&&!find('folders',S.fileFolder)||find('folders',S.fileFolder)?.deletedAt)S.fileFolder='';let st=S.storage||{},files=active('files'),folders=active('folders');p.append(heading('Arquivos.','Originais privados, espaço alocado e controle sobre o que fica.','ACERVO / GERENCIADOR',[writeBtn('＋ Pasta',()=>folderDlg(),'outlined'),writeBtn('↑ Enviar arquivos',()=>promptFiles(fs=>uploadFiles(fs,S.fileFolder)))]));let sc=box('card storage-card',box('storage-nums',box('',el('div','eyebrow','EM USO NO APLICATIVO'),el('strong','amount',fmtSize(st.usedBytes))),st.quotaBytes==null?null:box('',el('div','eyebrow','ESPAÇO LIVRE ALOCADO'),el('strong','amount',fmtSize(st.freeBytes)))));if(st.quotaBytes!=null){let fill=box('meter-fill');fill.style.width=Math.min(100,(st.usedBytes/st.quotaBytes*100)||0)+'%';sc.append(box('meter',fill),box('storage-nums',el('span','dim tiny','Cota alocada: '+fmtSize(st.quotaBytes)+' · alerta '+fmtSize(st.warningBytes)),owner()?btn('Alterar cota',quotaDialog,'subtle'):null));if(st.warning)sc.append(el('p','notice','Atenção: espaço livre abaixo do alerta. Faça a revisão manual.'))}else sc.append(el('p','dim tiny','Seu código acessa somente o espaço selecionado.'));if(Number.isFinite(st.physicalFreeBytes))sc.append(box('disk-status',el('div','eyebrow','ESPAÇO LIVRE NO DISCO DO COMPUTADOR'),el('strong','amount',fmtSize(st.physicalFreeBytes)),st.physicalWarning?el('p','notice','Atenção: disco abaixo de 15 GiB livres.'):null));p.append(sc);let biggest=folders.map(f=>({f,size:folderSize(f.id)})).sort((a,b)=>b.size-a.size).slice(0,3);if(biggest.length&&!S.fileTrash){p.append(box('toolbar',el('span','small-label','MAIORES PASTAS'),...biggest.map(x=>btn(x.f.name+' · '+fmtSize(x.size),()=>{S.fileFolder=x.f.id;S.fileQuery='';render()},'pill'))))}
    p.append(subTabs([['browse','Arquivos'],['trash','Lixeira']],S.fileTrash?'trash':'browse',v=>{S.fileTrash=v==='trash';render()}));let q=input('search',S.fileQuery,'Buscar por nome…'),sort=select([['date','Mais recentes'],['size','Maior tamanho'],['name','Nome A–Z']],S.fileSort),list=box('filetable');let viewMode=S.fileViewMode||'list';try{viewMode=localStorage.getItem('orbis_file_view_v1')==='grid'?'grid':'list'}catch{}const listMode=btn('Lista',()=>setMode('list'),'outlined','Visualizar em lista'),gridMode=btn('Grade',()=>setMode('grid'),'outlined','Visualizar em grade');function setMode(v){viewMode=v;S.fileViewMode=v;try{localStorage.setItem('orbis_file_view_v1',v)}catch{}paint()}q.oninput=()=>{S.fileQuery=q.value;paint()};sort.onchange=()=>{S.fileSort=sort.value;paint()};let crumb=box('folder-crumb',btn('Raiz',()=>{S.fileFolder='';render()}),...folderPath(S.fileFolder).map(f=>btn(f.name,()=>{S.fileFolder=f.id;render()})));if(!S.fileTrash)p.append(crumb);p.append(box('toolbar',q,sort,box('file-view-toggle',listMode,gridMode)),list);if(!S.fileTrash){p.ondragover=e=>{if(e.dataTransfer.types.includes('Files')&&canWrite())e.preventDefault()};p.ondrop=guarded(async e=>{if(e.dataTransfer.files.length){e.preventDefault();await uploadFiles([...e.dataTransfer.files],S.fileFolder)}})}
    function paint(){let search=S.fileQuery.toLowerCase();let fs=S.fileTrash?(S.data.files||[]).filter(f=>f.deletedAt):files.filter(f=>search|| (f.folderId||'')===S.fileFolder),ds=S.fileTrash?(S.data.folders||[]).filter(f=>f.deletedAt):folders.filter(f=>search||(f.parentId||'')===S.fileFolder);fs=fs.filter(f=>(f.filename||'').toLowerCase().includes(search));ds=ds.filter(f=>f.name.toLowerCase().includes(search));let cmp=(a,b)=>S.fileSort==='size'?Number(b.bytes||0)-Number(a.bytes||0):S.fileSort==='name'?(a.filename||a.name).localeCompare(b.filename||b.name):(b.createdAt||'').localeCompare(a.createdAt||'');fs.sort(cmp);ds.sort((a,b)=>S.fileSort==='size'?folderSize(b.id)-folderSize(a.id):cmp(a,b));const grid=viewMode==='grid';list.className=grid?'file-grid':'filetable';listMode.classList.toggle('active',!grid);gridMode.classList.toggle('active',grid);listMode.setAttribute('aria-pressed',String(!grid));gridMode.setAttribute('aria-pressed',String(grid));list.replaceChildren(...(grid?[]:[box('file-row header',el('span','','NOME'),el('span','','TAMANHO'),el('span','date-column','DATA'),el('span','','AÇÃO'))]));
      for(let f of ds){let act=S.fileTrash?box('file-actions',writeBtn('Restaurar',guarded(async()=>{await mutate('folder',{id:f.id},'restore');render()}),'outlined')):box('file-actions',writeBtn('✎',()=>folderDlg(f),'icon','Renomear'),writeBtn('×',guarded(async()=>{if(childrenOf(f.id).length||files.some(a=>a.folderId===f.id)){notify('Esvazie ou mova o conteúdo desta pasta antes de excluí-la.');return}if(confirm('Mover pasta vazia à lixeira?')){await mutate('folder',{id:f.id},'delete');render()}}),'icon','Mover à lixeira'));list.append(grid?fileGridEntry(f,act,true):box('file-row',btn('▱ '+f.name,()=>{if(!S.fileTrash){S.fileFolder=f.id;S.fileQuery='';render()}},'file-name'),el('span','file-meta',fmtSize(folderSize(f.id))),el('span','date-column file-meta',fmtDate(f.createdAt)),act))}
      for(let f of fs){let acts=S.fileTrash?box('file-actions',writeBtn('↶',guarded(()=>fileAction('file_restore',f)),'icon','Restaurar '+f.filename),writeBtn('×',guarded(async()=>{if(confirm('Excluir permanentemente '+f.filename+' ('+fmtSize(f.bytes)+')? Esta ação não pode ser desfeita.'))await fileAction('file_purge',f,{confirm:true})}),'icon danger','Excluir permanentemente')):box('file-actions',btn('↓',guarded(()=>downloadFile(f)),'icon','Baixar '+f.filename),writeBtn('↪',()=>moveFile(f),'icon','Mover arquivo'),writeBtn('×',guarded(async()=>{if(confirm('Mover '+f.filename+' para a lixeira?'))await fileAction('file_trash',f)}),'icon','Mover à lixeira'));if(!S.fileTrash&&isPdf(f))acts.prepend(btn('Ler',guarded(()=>openPrivatePdf(f)),'outlined','Ler PDF '+f.filename));let name=btn('▤ '+f.filename,guarded(()=>openFileFromManager(f)),'file-name');name.disabled=S.fileTrash;list.append(grid?fileGridEntry(f,acts):box('file-row',box('file-name-cell',name,fileProvenance(f)),el('span','file-meta',fmtSize(f.bytes)),el('span','date-column file-meta',fmtDate(f.createdAt)),acts))}
      if(!fs.length&&!ds.length)list.append(empty(S.fileTrash?'Lixeira vazia.':'Nenhum arquivo nesta pasta.',S.fileTrash?'Os arquivos excluídos permanecem aqui até a exclusão definitiva.':'Envie arquivos ou arraste-os para esta área.',S.fileTrash?null:writeBtn('Enviar arquivos',()=>promptFiles(fs=>uploadFiles(fs,S.fileFolder)),'outlined')))}
    paint();
  }
  const chatChannels=()=>Array.isArray(S.data?.chatChannels)&&S.data.chatChannels.length?S.data.chatChannels:[{id:'general',title:'Geral',memberIds:[],restricted:false}];
  function switchChatRoom(id){
    if(id===S.chatChannel||!chatChannels().some(c=>c.id===id))return;
    if(S.upload||recording){notify('Conclua ou cancele o envio/gravação antes de trocar de sala.');return}
    if((S.chatDraft.trim()||S.chatFiles.length)&&!confirm('Descartar o rascunho e a seleção de anexos desta conversa? Os arquivos enviados continuam no Gerenciador.'))return;
    S.chatDraft='';S.chatFiles=[];S.chatChannel=id;render();
  }
  function chatChannelManager(){
    if(!owner()||!canWrite())return;
    let original=chatChannels().map(c=>({...c,memberIds:[...(c.memberIds||[])]})),draft=original.map(c=>({...c,memberIds:c.memberIds.filter(id=>S.members.some(m=>m.id===id&&m.active!==false))}));
    const list=box('stack'),newTitle=input('text','','Ex.: Diretoria, Design');newTitle.maxLength=160;newTitle.setAttribute('aria-label','Nome da nova sala');
    function draw(){
      list.replaceChildren(...draft.map(c=>{
        let title=input('text',c.title);title.maxLength=160;title.setAttribute('aria-label','Nome da sala '+c.title);title.oninput=()=>c.title=title.value;
        const general=c.id==='general',roster=box('chat-members-list');
        for(const m of S.members.filter(m=>m.role!=='owner'&&m.active!==false)){
          let check=input('checkbox');check.checked=c.memberIds.includes(m.id);check.setAttribute('aria-label','Acesso de '+m.name);check.onchange=()=>{c.memberIds=check.checked?[...new Set([...c.memberIds,m.id])]:c.memberIds.filter(v=>v!==m.id)};
          roster.append(el('label','chat-member-choice'));roster.lastChild.append(check,personBadge(m),el('small','muted tiny',[m.position,m.company].filter(Boolean).join(' · ')))
        }
        let remove=btn('Remover sala vazia',()=>{if((S.data.messages||[]).some(m=>(m.channelId||'general')===c.id)||(S.data.files||[]).some(f=>f.channelId===c.id)){notify('A sala possui mensagens ou arquivos e não pode ser removida.');return}if(confirm('Remover esta sala vazia?')){draft=draft.filter(x=>x.id!==c.id);draw()}},'danger');remove.hidden=general;
        return box('card chat-room-config',field('Nome da sala',title),el('p','muted tiny',general?'Todos os membros podem acessar.':'Somente os membros marcados e o administrador.'),general?null:roster,remove)
      }));
    }
    draw();dialog('Gerenciar salas de chat',[el('p','notice','A sala Geral é acessível a todos. Salas adicionais são privadas; somente o administrador escolhe os participantes.'),list,box('card',field('Nova sala restrita',newTitle),btn('Adicionar sala',()=>{let title=newTitle.value.trim();if(!title)return notify('Informe o nome da sala.');if(draft.length>=60)return notify('Limite de 60 salas.');draft.push({id:normalId(),title,memberIds:[],restricted:true});newTitle.value='';draw()},'outlined'))],async()=>{
      let channels=draft.map(c=>({...c,title:c.title.trim()}));if(channels.some(c=>!c.title))throw Error('Preencha o nome de cada sala.');await request('chat_channels',{method:'POST',body:{channels,expectedChannels:original}});await reload();render();notify('Salas atualizadas.')
    },{submit:'Salvar salas',kicker:'ORBIS / CHAT DE EQUIPE'});
  }
  // A bounded, same-workspace monitoring mode, not a second layout engine. The
  // server's authorized room projection is the source of truth for every panel.
  let monitorActive=false,monitorRooms=[],monitorDrafts=new Map(),monitorPending=new Map(),monitorSending=new Set(),monitorScroll=new Map(),monitorEpoch=0;
  function resetChatMonitor(){monitorEpoch++;monitorActive=false;monitorRooms=[];monitorDrafts.clear();monitorPending.clear();monitorSending.clear();monitorScroll.clear()}
  function monitorAuthorized(){return new Set(chatChannels().map(c=>c.id))}
  function pruneChatMonitor(){
    const allowed=monitorAuthorized();monitorRooms=monitorRooms.filter(id=>allowed.has(id));
    for(const map of [monitorDrafts,monitorPending,monitorScroll])for(const key of map.keys())if(!allowed.has(key))map.delete(key);
    for(const key of monitorSending)if(!allowed.has(key))monitorSending.delete(key);
    if(allowed.size<2&&monitorActive){monitorActive=false;S.chatChannel=[...allowed][0]||'general';S.chatDraft=monitorDrafts.get(S.chatChannel)||'';S.chatFiles=[]}
  }
  function showChatMonitor(){
    if(S.upload||recording||S.chatFiles.length){notify('Conclua ou remova os anexos e gravações no chat completo antes de monitorar salas.');return}
    pruneChatMonitor();if(chatChannels().length<2)return;
    monitorDrafts.set(S.chatChannel,S.chatDraft);S.chatDraft='';
    monitorActive=true;if(!monitorRooms.length)monitorRooms=[S.chatChannel,...chatChannels().map(c=>c.id).filter(id=>id!==S.chatChannel)].slice(0,3);
    render()
  }
  function openMonitorRoom(id){
    if(!monitorAuthorized().has(id))return;
    monitorActive=false;S.chatChannel=id;S.chatDraft=monitorDrafts.get(id)||'';S.chatFiles=[];render()
  }
  function renderMonitorPreservingFocus(){const old=document.activeElement,chatId=old?.id,room=old?.dataset.room,start=old?.selectionStart,end=old?.selectionEnd;render();if(chatId?.startsWith('monitor-chat-')){const ta=$(chatId);if(ta?.dataset.room===room){ta.focus();ta.setSelectionRange(start,end)}}}
  async function sendMonitorText(id,text){
    const value=text.trim(),sp=S.space,token=S.token,epoch=monitorEpoch;if(!value||!canWrite()||!monitorAuthorized().has(id)||monitorSending.has(id))return;
    let pending=monitorPending.get(id);if(!pending||pending.text!==value){pending={id:normalId(),text:value};monitorPending.set(id,pending)}
    monitorSending.add(id);renderMonitorPreservingFocus();
    try{
      await request('mutate',{method:'POST',space:sp,body:{entity:'message',op:'upsert',item:{id:pending.id,text:value,fileIds:[],channelId:id}}});
      if(monitorEpoch!==epoch||S.space!==sp||S.token!==token||!monitorAuthorized().has(id))return;
      if((monitorDrafts.get(id)||'').trim()===value)monitorDrafts.set(id,'');monitorPending.delete(id);await reload()
    }finally{if(monitorEpoch===epoch){monitorSending.delete(id);if(S.space===sp&&S.token===token)renderMonitorPreservingFocus()}}
  }
  function renderChatMonitor(p){
    pruneChatMonitor();const channels=chatChannels();
    if(!monitorActive){renderChat(p);return}
    const count=Math.min(3,channels.length);
    for(const c of channels)if(monitorRooms.length<count&&!monitorRooms.includes(c.id))monitorRooms.push(c.id);
    p.append(heading('Monitor de salas.','Acompanhe até três salas deste espaço; cada uma mantém seu próprio rascunho. Abra o chat completo para anexar arquivos, gravar áudio ou gerenciar salas.','COMUNICAÇÃO / MONITORAMENTO',[btn('Voltar ao chat',()=>openMonitorRoom(monitorRooms[0]||'general'),'outlined')]));
    const grid=box('chat-monitor-grid'+(count===2?' two':'')),sp=S.space;
    for(const [index,id] of monitorRooms.entries()){
      const room=channels.find(c=>c.id===id);if(!room)continue;
      const picker=select(channels.filter(c=>c.id===id||!monitorRooms.includes(c.id)).map(c=>[c.id,(c.restricted?'🔒 ':'# ')+c.title]),id);
      picker.setAttribute('aria-label','Sala do monitor '+(index+1));picker.onchange=()=>{if(!monitorAuthorized().has(picker.value)||monitorRooms.includes(picker.value))return;monitorRooms[index]=picker.value;render()};
      const history=box('messages monitor-history');history.dataset.room=id;history.setAttribute('aria-label','Histórico '+room.title);
      const items=active('messages').filter(m=>(m.channelId||'general')===id).sort((a,b)=>(a.createdAt||'').localeCompare(b.createdAt||''));
      if(items.length>200)history.append(el('p','muted tiny','Últimas 200 mensagens. Consulte as anteriores no chat completo.'));
      for(const m of items.slice(-200)){
        const a={id:m.authorId,name:m.authorName||member(m.authorId)?.name||'Membro',avatar:m.authorAvatar||member(m.authorId)?.avatar};
        const bubble=box('bubble',box('bubble-head',personBadge(a,m.authorId===S.session?.profile?.id?'Você · ':''),el('span','',new Date(m.createdAt).toLocaleString('pt-BR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}))),el('div','',m.text||''));
        for(const fileId of m.fileIds||[]){let f=find('files',fileId);if(f&&!f.deletedAt&&(f.channelId||'general')===id)bubble.append(btn('↓ '+f.filename,guarded(()=>downloadFile(f)),'attachment'))}
        history.append(bubble)
      }
      if(!items.length)history.append(empty('Nenhuma mensagem.','As mensagens autorizadas serão exibidas aqui.'));
      const ta=textarea(monitorDrafts.get(id)||'','Mensagem em '+room.title+'…');ta.id='monitor-chat-'+index;ta.dataset.room=id;ta.setAttribute('aria-label','Mensagem em '+room.title);ta.maxLength=65536;ta.disabled=!canWrite();
      ta.oninput=()=>{if(sp===S.space&&monitorAuthorized().has(id)){monitorDrafts.set(id,ta.value);if(monitorPending.get(id)?.text!==ta.value.trim())monitorPending.delete(id)}};
      const send=writeBtn(monitorSending.has(id)?'Enviando…':'Enviar ↗',guarded(()=>sendMonitorText(id,ta.value)),'primary','Enviar para '+room.title);send.disabled=!canWrite()||monitorSending.has(id);
      ta.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key==='Enter'){e.preventDefault();send.click()}};
      const pane=box('chat-monitor-pane',box('monitor-heading',picker,btn('Abrir chat completo',()=>openMonitorRoom(id),'subtle')),history,box('monitor-compose',ta,send));pane.dataset.room=id;grid.append(pane);
      const old=monitorScroll.get(id);history.addEventListener('scroll',()=>monitorScroll.set(id,{top:history.scrollTop,bottom:history.scrollHeight-history.clientHeight-history.scrollTop<32}),{passive:true});
      requestAnimationFrame(()=>{if(history.isConnected)history.scrollTop=!old||old.bottom?history.scrollHeight:old.top})
    }
    p.append(grid)
  }
  function renderChat(p,epoch){
    pruneChatMonitor();if(monitorActive){renderChatMonitor(p);return}
    const channels=chatChannels();if(!channels.some(c=>c.id===S.chatChannel)){S.chatChannel='general';S.chatFiles=[];S.chatDraft=''}
    const room=channels.find(c=>c.id===S.chatChannel)||channels[0],cid=room.id,sp=S.space;
    const attachNew=()=>promptFiles(async fs=>{const result=await uploadFiles(fs,'',undefined,cid);if(sp===S.space&&cid===S.chatChannel){S.chatFiles.push(...result.map(f=>f.id));render()}});
    p.append(heading('Chat.','Converse com os membros deste espaço: texto, áudios e arquivos originais.','COMUNICAÇÃO / CAIXA DE ENTRADA',[writeBtn('＋ Anexos',attachNew,'outlined'),channels.length>1?btn('Monitorar salas',showChatMonitor,'outlined'):null,owner()&&canWrite()?btn('Gerenciar salas',chatChannelManager,'outlined'):null].filter(Boolean)));p.append(box('chat-room-list',...channels.map(c=>btn((c.restricted?'🔒 ':'# ')+c.title,()=>switchChatRoom(c.id),'pill'+(cid===c.id?' active':'')))),el('p','chat-room-summary muted tiny',room.restricted?'Sala restrita · '+room.title:'Conversa geral · '+room.title));let messages=box('messages'),items=active('messages').filter(m=>(m.channelId||'general')===cid).slice().sort((a,b)=>(a.createdAt||'').localeCompare(b.createdAt||''));let prev=$('messages-chat');messages.id='messages-chat';for(let m of items){const author={id:m.authorId,name:m.authorName||member(m.authorId)?.name||(m.authorId?'Membro':'Autor não registrado'),avatar:m.authorAvatar||member(m.authorId)?.avatar};const ownMsg=m.authorId===S.session.profile?.id;const msg=box('bubble'+(ownMsg?'':' teammate'),box('bubble-head',box('chat-author',personBadge(author,ownMsg?'Você · ':''),el('small','muted tiny',[member(author.id)?.position,member(author.id)?.company].filter(Boolean).join(' · '))),el('span','',new Date(m.createdAt).toLocaleString('pt-BR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}))),el('div','',m.text||''));for(let fileId of m.fileIds||[]){let f=find('files',fileId);if(!f||f.deletedAt){msg.append(el('small','dim','Anexo movido à lixeira.'));continue}let a=btn('',guarded(()=>downloadFile(f)),'attachment');a.append(el('span','','↓ '+f.filename),el('em','',fmtSize(f.bytes)));if(chatImage(f)){let im=el('img','chat-thumb');im.alt=f.filename;im.loading='lazy';let preview=btn('',guarded(async()=>{let u=await getObjectURL(f,true);let big=el('img','chat-full');big.alt=f.filename;big.src=u;dialog(f.filename,[big,btn('↓ Baixar original',guarded(()=>downloadFile(f)),'outlined')],null)}),'chat-photo','Abrir '+f.filename);preview.append(im);msg.append(preview);observeThumb(im,f)}msg.append(a);if((f.mime||'').startsWith('audio/')&&f.bytes<30*1024*1024){let audioBtn=btn('▶ Ouvir áudio',guarded(async()=>{let u=await getObjectURL(f,false);if(!audioBtn.isConnected)return;let au=el('audio');au.controls=true;au.src=u;audioBtn.replaceWith(au);au.play().catch(()=>{})}),'subtle');msg.append(audioBtn)}}if(canWrite()&&(owner()||ownMsg))msg.append(btn('×',guarded(async()=>{if(confirm('Mover mensagem à lixeira? Os arquivos permanecem no Gerenciador.'))await mutate('message',{id:m.id},'delete')}),'subtle','Remover mensagem'));messages.append(msg)}
    if(!items.length)messages.append(empty('Conversa deste espaço.','Envie uma mensagem ou arquivo para os membros autorizados.'));let ta=textarea(S.chatDraft,'Escreva uma mensagem…');ta.id='chat-compose';ta.oninput=()=>S.chatDraft=ta.value;ta.disabled=!canWrite();let attach=box('attachments',...S.chatFiles.map(id=>find('files',id)).filter(f=>f&&(!f.channelId||f.channelId===cid)).map(f=>box('pill',document.createTextNode(f.filename+' '),btn('×',()=>{S.chatFiles=S.chatFiles.filter(x=>x!==f.id);render()},'subtle','Remover anexo'))));let send=writeBtn('Enviar ↗',guarded(async()=>{let text=ta.value.trim(),ids=S.chatFiles.slice();if(!text&&!ids.length)return;await mutate('message',{id:normalId(),text,fileIds:ids,channelId:cid});if(sp===S.space&&cid===S.chatChannel){S.chatDraft='';S.chatFiles=[];render()}}));ta.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key==='Enter'){e.preventDefault();send.click()}};recordEl=writeBtn('● Segure para gravar',null,'outlined record-hold');bindRecording(recordEl);p.append(box('chat-layout',messages,attach,box('compose',ta,writeBtn('＋ Arquivo',attachNew,'outlined'),recordEl,send)));requestAnimationFrame(()=>{if(messages.isConnected)messages.scrollTop=messages.scrollHeight})}
  // Private, lazy thumbnail cache. Only raster images are decoded; original remains unchanged.
  const thumbCache=new Map(), thumbJobs=new Map(), thumbQueue=[];let thumbActive=0;
  function chatImage(f){return /^image\/(jpeg|png|webp|gif|bmp|avif)$/i.test(f.mime||'')&&Number(f.bytes)<=40*1024*1024}
  function thumbnail(f,sp,token){if(sp!==S.space||token!==S.token||!find('files',f.id)||find('files',f.id)?.deletedAt)return Promise.reject(Error('Sessão alterada.'));let key=draftHash(token)+':'+sp+':'+f.id+':'+f.updatedAt;if(thumbCache.has(key))return Promise.resolve(thumbCache.get(key));if(thumbJobs.has(key))return thumbJobs.get(key);let job=new Promise((resolve,reject)=>{thumbQueue.push(async()=>{let bitmap,url;try{if(sp!==S.space||token!==S.token)throw Error('Sessão alterada.');let blob=await getFileBlob(f,true,sp);if(window.createImageBitmap){bitmap=await createImageBitmap(blob)}else{url=URL.createObjectURL(blob);bitmap=new Image();bitmap.src=url;await bitmap.decode()}let c=document.createElement('canvas'),scale=Math.min(1,320/Math.max(bitmap.width,bitmap.height));c.width=Math.max(1,Math.round(bitmap.width*scale));c.height=Math.max(1,Math.round(bitmap.height*scale));c.getContext('2d').drawImage(bitmap,0,0,c.width,c.height);let mini=await new Promise(r=>c.toBlob(r,'image/jpeg',.82));if(!mini||sp!==S.space||token!==S.token||!find('files',f.id))throw Error('Miniatura indisponível.');let u=URL.createObjectURL(mini);thumbCache.set(key,u);resolve(u)}catch(e){reject(e)}finally{bitmap?.close?.();if(url)URL.revokeObjectURL(url);thumbJobs.delete(key)}})});thumbJobs.set(key,job);pumpThumbs();return job}
  function pumpThumbs(){while(thumbActive<2&&thumbQueue.length){thumbActive++;thumbQueue.shift()().finally(()=>{thumbActive--;pumpThumbs()})}}
  const thumbObserver=new IntersectionObserver(entries=>{for(let e of entries)if(e.isIntersecting){thumbObserver.unobserve(e.target);let im=e.target,info=im._thumb;if(!info||!im.isConnected)continue;thumbnail(info.f,info.sp,info.token).then(u=>{if(im.isConnected&&info.sp===S.space&&info.token===S.token&&find('files',info.f.id)&&!find('files',info.f.id).deletedAt){im.src=u;im.classList.add('thumb-ready')}}).catch(()=>{if(im.isConnected){const photo=im.closest('.chat-photo');if(photo)photo.hidden=true;else im.hidden=true}})}},{rootMargin:'220px'});
  function observeThumb(im,f){im._thumb={f,sp:S.space,token:S.token};thumbObserver.observe(im)}
  function recordLabel(r){if(recordEl?.isConnected){recordEl.classList.toggle('recording',!!r);let seconds=r?.started?Math.floor((performance.now()-r.started)/1000):0;recordEl.textContent=r?(r.released?'Enviando áudio…':r.started?'● '+Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0')+' · solte para enviar':'Abrindo microfone…'):'● Segure para gravar'}}
  function bindRecording(b){
    b.onpointerdown=e=>{if(e.button!==0||b.disabled)return;e.preventDefault();b.setPointerCapture(e.pointerId);startRecording(e.clientX,e.pointerId)};
    b.onpointermove=e=>{if(recording?.pointer===e.pointerId&&e.clientX<recording.x-90)stopRecorder('Gravação cancelada.')};
    b.onpointerup=e=>{if(recording?.pointer===e.pointerId)releaseRecorder()};
    b.onpointercancel=b.onlostpointercapture=e=>{if(recording?.pointer===e.pointerId&&!recording.released)stopRecorder()};
    b.onkeydown=e=>{if((e.key===' '||e.key==='Enter')&&!e.repeat){e.preventDefault();startRecording(0,-1)}else if(e.key==='Escape')stopRecorder('Gravação cancelada.')};
    b.onkeyup=e=>{if((e.key===' '||e.key==='Enter')&&recording?.pointer===-1){e.preventDefault();releaseRecorder()}};
    b.oncontextmenu=e=>e.preventDefault();
  }
  function cleanRecording(r){clearInterval(r.timer);clearTimeout(r.limit);r.stream?.getTracks().forEach(t=>t.stop());if(recording===r){recording=null;recordLabel(null)}}
  function stopRecorder(message=''){let r=recording;if(!r)return;r.cancelled=true;if(r.native)window.MirandeskAndroid?.cancelVoice?.(r.id);else if(r.rec?.state==='recording')r.rec.stop();cleanRecording(r);if(message)notify(message)}
  async function sendVoice(r,file){if(r.cancelled||!file.size||r.sp!==S.space||r.token!==S.token||r.channelId!==S.chatChannel)return cleanRecording(r);try{let saved=await uploadFiles([file],'',undefined,r.channelId);if(saved.length&&r.sp===S.space&&r.token===S.token&&r.channelId===S.chatChannel){await mutate('message',{id:r.id,text:'',fileIds:[saved[0].id],channelId:r.channelId});notify('Áudio enviado.')}}catch(e){notify(e.message||'Não foi possível enviar o áudio.')}finally{cleanRecording(r);render()}}
  function releaseRecorder(){let r=recording;if(!r||r.released)return;r.released=true;if(!r.started||performance.now()-r.started<200){stopRecorder('Segure um pouco mais para gravar.');return}recordLabel(r);if(r.native){if(!window.MirandeskAndroid.finishVoice(r.id))stopRecorder('Não foi possível finalizar a gravação.')}else if(r.rec?.state==='recording')r.rec.stop();else stopRecorder()}
  async function startRecording(x,pointer){if(recording||!canWrite()||S.upload)return;let r={id:normalId(),sp:S.space,token:S.token,channelId:S.chatChannel,x,pointer,native:!!window.MirandeskAndroid?.startVoice,released:false};recording=r;recordLabel(r);try{if(r.native){if(!window.MirandeskAndroid.startVoice(r.id))throw Error('Não foi possível acessar o microfone.');return}if(!navigator.mediaDevices?.getUserMedia||!window.MediaRecorder)throw Error('Gravação não suportada neste navegador.');let stream=await navigator.mediaDevices.getUserMedia({audio:true});if(recording!==r||r.cancelled){stream.getTracks().forEach(t=>t.stop());return}r.stream=stream;let chunks=[],rec=r.rec=new MediaRecorder(stream);rec.ondataavailable=e=>{if(e.data.size)chunks.push(e.data)};rec.onerror=()=>stopRecorder('Não foi possível gravar. Verifique o microfone.');rec.onstop=()=>{r.stream.getTracks().forEach(t=>t.stop());if(r.cancelled)return;let mime=(rec.mimeType||'audio/webm').split(';')[0],ext=mime.includes('mp4')?'m4a':mime.includes('ogg')?'ogg':'webm';sendVoice(r,new File(chunks,voiceName(ext),{type:mime}))};rec.start();recordStarted(r)}catch(e){if(recording===r){cleanRecording(r);notify(e.name==='NotAllowedError'?'Permita o microfone e segure novamente.':e.name==='NotReadableError'?'Microfone indisponível. Feche outros apps que estejam gravando.':e.message)}}}
  function voiceName(ext){return 'Áudio '+new Date().toISOString().replace(/[:.]/g,'-')+'.'+ext}
  function recordStarted(r){r.started=performance.now();r.timer=setInterval(()=>recordLabel(r),250);r.limit=setTimeout(()=>stopRecorder('Limite de 5 minutos atingido.'),300000);recordLabel(r)}
  window.mirandeskVoice=async(id,status,value)=>{let r=recording;if(!r||r.id!==id||!r.native)return;if(status==='started'){recordStarted(r);return}if(status==='error'){cleanRecording(r);notify(value);return}if(status==='ready'&&r.released){try{let parts=[];for(let i=0;i<Number(value);i+=65536){let str=window.MirandeskAndroid.readVoice(id,i);if(!str)throw Error('Áudio incompleto.');parts.push(Uint8Array.from(atob(str),c=>c.charCodeAt(0)));await new Promise(res=>setTimeout(res,0));if(recording!==r||r.cancelled)throw Error('Gravação cancelada.')}window.MirandeskAndroid.cancelVoice(id);let file=new File(parts,voiceName('m4a'),{type:'audio/mp4'});if(file.size!==Number(value))throw Error('Áudio incompleto.');await sendVoice(r,file)}catch(e){window.MirandeskAndroid.cancelVoice(id);cleanRecording(r);notify(e.message)}}};
  // PureRef-inspired free canvas: persisted positions/sizes; pointer drag and image paste.
  function boardDialog(board={}){let title=input('text',board.title||'','Nome do quadro');title.required=true;dialog(board.id?'Editar quadro':'Novo quadro',[field('Título',title),board.id?writeBtn('Mover quadro à lixeira',guarded(async()=>{if(confirm('Mover o quadro à lixeira? Os arquivos originais permanecem no gerenciador.')){await mutate('board',{id:board.id},'delete');S.boardId='';$('dialog').close();render()}}),'danger'):null].filter(Boolean),async()=>{let id=board.id||normalId();await mutate('board',{id,title:title.value.trim()||'Quadro sem título'});S.boardId=id;S.selectedItem='';S.boardPan={x:40,y:40,k:1};render()})}
  async function addBoardFiles(files,boardId,px,py){files=files.filter(f=>f.type.startsWith('image/'));if(!files.length){notify('Escolha imagens para esta referência.');return}let i=0;await uploadFiles(files,'',async f=>{if(S.boardId!==boardId)return;let dimensions=await imageDimensions(f).catch(()=>({w:250,h:250}));let w=Math.max(90,Math.min(340,dimensions.w)),h=Math.max(60,Math.min(600,Math.round(w*dimensions.h/dimensions.w)));await mutate('boardItem',{id:normalId(),boardId,fileId:f.id,kind:'image',text:'',x:Math.round(px+i*24),y:Math.round(py+i*24),w,h,z:nextZ(boardId)+i++})});render()}
  async function imageDimensions(f){let url=await getObjectURL(f,true);return new Promise((resolve,reject)=>{let im=new Image();im.onload=()=>resolve({w:im.naturalWidth,h:im.naturalHeight});im.onerror=reject;im.src=url})}
  function renderBoards(p,epoch){let boards=active('boards');if(!boards.some(b=>b.id===S.boardId))S.boardId=boards[0]?.id||'';let board=find('boards',S.boardId);p.append(heading('Referências.','Crie quadros livres. Arraste ou cole imagens, adicione notas e organize sua composição.','CRIAÇÃO / CANVAS',[writeBtn('＋ Novo quadro',()=>boardDialog())]));let side=box('split-list',...boards.map(b=>{let t=btn(b.title,()=>{S.boardId=b.id;S.selectedItem='';S.boardPan={x:40,y:40,k:1};render()},'listing'+(b.id===S.boardId?' active':''));return t}));if(!board){p.append(box('reference-layout',side,empty('Crie um quadro.','Monte o design de cidades, mapas e moodboards num canvas livre.',writeBtn('＋ Novo quadro',()=>boardDialog()))));return}
    let viewport=box('canvas-viewport'),world=box('canvas-world'),pan=S.boardPan;let pointer={x:40,y:40};viewport.append(world,el('div','board-hint','Arraste o fundo para navegar · roda = zoom · Ctrl+V = colar imagem'));let items=active('boardItems').filter(i=>i.boardId===board.id).sort((a,b)=>(a.z||0)-(b.z||0));if(!items.some(i=>i.id===S.selectedItem))S.selectedItem='';const apply=()=>world.style.transform='translate('+pan.x+'px,'+pan.y+'px) scale('+pan.k+')';const selected=()=>find('boardItems',S.selectedItem);let del=writeBtn('Remover item',guarded(async()=>{let i=selected();if(i&&confirm('Remover o item do quadro? O original permanece em Arquivos.')){await mutate('boardItem',{id:i.id},'delete');S.selectedItem='';render()}}),'outlined');let front=writeBtn('Trazer à frente',guarded(async()=>{let i=selected();if(i){await mutate('boardItem',{...i,z:nextZ(S.boardId)});render()}}),'outlined');let edit=writeBtn('Editar texto',()=>{let i=selected();if(i?.kind==='text')textBoardDialog(board,i)},'outlined');function updateSelection(){world.querySelectorAll('.canvas-item').forEach(n=>n.classList.toggle('selected',n.dataset.id===S.selectedItem));del.disabled=!canWrite()||!selected();front.disabled=del.disabled;edit.disabled=del.disabled||selected()?.kind!=='text'}
    for(let item of items){let node=box('canvas-item');node.dataset.id=item.id;let pos={x:Number(item.x)||0,y:Number(item.y)||0,w:Number(item.w)||200,h:Number(item.h)||160};const place=()=>{node.style.left=pos.x+'px';node.style.top=pos.y+'px';node.style.width=pos.w+'px';node.style.height=pos.h+'px'};place();if(item.kind==='text')node.append(el('div','canvas-note',item.text||''));else{let f=find('files',item.fileId);if(f&&!f.deletedAt&&f.mime.startsWith('image/')&&f.bytes<40*1024*1024){let image=el('img');image.alt=f.filename;node.append(image);getObjectURL(f,true).then(url=>{if(image.isConnected)image.src=url}).catch(()=>{if(node.isConnected)node.append(el('span','notice tiny','Imagem indisponível'))})}else node.append(el('span','notice tiny','Arquivo indisponível'))}let handle=box('canvas-handle');handle.hidden=!canWrite();node.append(handle);let drag=null;node.onpointerdown=e=>{if(e.button!==0)return;e.stopPropagation();S.selectedItem=item.id;updateSelection();if(!canWrite())return;drag={x:e.clientX,y:e.clientY,old:{...pos},resize:e.target===handle,pointerId:e.pointerId};window.__dragCanvas=true;node.setPointerCapture(e.pointerId)};node.onpointermove=e=>{if(!drag)return;let dx=(e.clientX-drag.x)/pan.k,dy=(e.clientY-drag.y)/pan.k;if(drag.resize){pos.w=Math.max(70,drag.old.w+dx);pos.h=Math.max(50,drag.old.h+dy)}else{pos.x=drag.old.x+dx;pos.y=drag.old.y+dy}place()};node.onpointerup=guarded(async()=>{if(!drag)return;let moved=Object.keys(pos).some(k=>Math.abs(pos[k]-drag.old[k])>1);drag=null;window.__dragCanvas=false;if(moved){await mutate('boardItem',{...item,x:Math.round(pos.x),y:Math.round(pos.y),w:Math.round(pos.w),h:Math.round(pos.h)});render()}});node.onpointercancel=()=>{drag=null;window.__dragCanvas=false};node.ondblclick=()=>{if(item.kind==='text'&&canWrite())textBoardDialog(board,item)};world.append(node)}
    attachPan(viewport,pan,apply,'.canvas-item');viewport.addEventListener('pointermove',e=>{let r=viewport.getBoundingClientRect();pointer={x:(e.clientX-r.left-pan.x)/pan.k,y:(e.clientY-r.top-pan.y)/pan.k}});viewport.onpointerdown=e=>{if(!e.target.closest('.canvas-item')){S.selectedItem='';updateSelection()}};viewport.ondragover=e=>{if(canWrite())e.preventDefault()};viewport.ondrop=guarded(async e=>{if(!canWrite())return;e.preventDefault();e.stopPropagation();let r=viewport.getBoundingClientRect();await addBoardFiles([...e.dataTransfer.files],board.id,(e.clientX-r.left-pan.x)/pan.k,(e.clientY-r.top-pan.y)/pan.k)});viewport.tabIndex=0;viewport.onkeydown=guarded(async e=>{if((e.key==='Delete'||e.key==='Backspace')&&selected()){e.preventDefault();del.click()}});let zoomText=el('span','chip',Math.round(pan.k*100)+'%');const zoom=mult=>{pan.k=Math.min(4,Math.max(.15,pan.k*mult));apply();zoomText.textContent=Math.round(pan.k*100)+'%'};let toolbar=box('toolbar',writeBtn('✎ '+board.title,()=>boardDialog(board),'outlined'),writeBtn('＋ Imagens',()=>promptFiles(fs=>addBoardFiles(fs,board.id,pointer.x,pointer.y),true)),writeBtn('＋ Texto',()=>textBoardDialog(board,{},pointer),'outlined'),writeBtn('Do acervo',()=>chooseReference(board,pointer),'outlined'),btn('−',()=>zoom(.8),'outlined','Diminuir zoom'),zoomText,btn('＋',()=>zoom(1.25),'outlined','Aumentar zoom'),btn('Reset',()=>{Object.assign(pan,{x:40,y:40,k:1});apply();zoomText.textContent='100%'},'outlined'),front,edit,del);updateSelection();apply();p.append(toolbar,box('reference-layout',side,viewport));if(!items.length)world.append(el('div','board-hint','Adicione imagens ou texto.'));
    window.__boardPaste=files=>addBoardFiles(files,board.id,pointer.x,pointer.y);
  }
  document.addEventListener('paste',guarded(async e=>{if(S.view!=='boards'||$('dialog').open||!canWrite()||e.target.closest('input,textarea'))return;let fs=[...e.clipboardData.items].filter(x=>x.kind==='file'&&x.type.startsWith('image/')).map(x=>x.getAsFile()).filter(Boolean);if(fs.length){e.preventDefault();await window.__boardPaste?.(fs)}}));
  function textBoardDialog(board,item={},pos={x:30,y:30}){let content=textarea(item.text||'','Anotação visual');content.required=true;dialog(item.id?'Editar anotação':'Adicionar texto',[field('Texto',content)],async()=>{await mutate('boardItem',{id:item.id||normalId(),boardId:board.id,fileId:'',kind:'text',text:content.value,x:item.x??Math.round(pos.x),y:item.y??Math.round(pos.y),w:item.w||220,h:item.h||130,z:item.z??nextZ(board.id)});render()})}
  function chooseReference(board,pos){let files=active('files').filter(f=>f.mime.startsWith('image/'));if(!files.length){notify('Nenhuma imagem no acervo.');return}let f=select(files.map(a=>[a.id,a.filename]));dialog('Escolher imagem',[field('Arquivo',f)],async()=>{let item=find('files',f.value),d=await imageDimensions(item).catch(()=>({w:200,h:200}));let w=Math.min(340,Math.max(80,d.w)),h=Math.max(60,Math.min(600,Math.round(w*d.h/d.w)));await mutate('boardItem',{id:normalId(),boardId:board.id,fileId:item.id,kind:'image',text:'',x:Math.round(pos.x),y:Math.round(pos.y),w,h,z:nextZ(S.boardId)});render()})}
  // Optional assistant: only expressly selected material is sent. No task mutation by model.
  const utf8Length=s=>new TextEncoder().encode(s).length;
  function boundedText(s,max,multiline=true){s=String(s).replace(multiline?/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g:/[\x00-\x1f\x7f]/g,'');if(utf8Length(s)<=max)return s;let out='',n=0;for(const ch of s){let k=utf8Length(ch);if(n+k>max)break;out+=ch;n+=k}return out}
  async function fileExcerpt(f){let ext=(f.filename||'').split('.').at(-1).toLowerCase();if(f.bytes>80*1024*1024)throw Error('Arquivo demasiado grande para extração em memória. Selecione um trecho menor.');if(ext==='pdf'||f.mime==='application/pdf'){let res=await request('download',{raw:true,query:{id:f.id}});let bytes=new Uint8Array(await res.arrayBuffer());let pdfjs=await import('./pdf.min.mjs');pdfjs.GlobalWorkerOptions.workerSrc=new URL('pdf.worker.min.mjs',location.href).href;let job=pdfjs.getDocument({data:bytes,disableFontFace:true,isEvalSupported:false,useSystemFonts:false});let doc=await job.promise;let txt='',pages=Math.min(doc.numPages,24);try{for(let i=1;i<=pages&&txt.length<18000;i++){let page=await doc.getPage(i),data=await page.getTextContent();txt+='[Página '+i+']\n'+data.items.map(v=>v.str||'').join(' ')+'\n';page.cleanup()}if(!txt.replace(/\[Página \d+\]/g,'').trim())throw Error('PDF sem camada de texto. Imagens digitalizadas exigem OCR.');return txt.slice(0,18000)+(pages<doc.numPages?'\n[Trecho limitado a '+pages+' páginas.]':'')}finally{await job.destroy()}}
    if(f.mime.startsWith('text/')||['txt','md','csv','json','xml','yaml','yml','js','css','log'].includes(ext)){let res=await request('download',{raw:true,query:{id:f.id}});let rd=res.body.getReader(),decoder=new TextDecoder(),txt='';try{while(txt.length<18000){let x=await rd.read();if(x.done){txt+=decoder.decode();break}txt+=decoder.decode(x.value,{stream:true})}}finally{await rd.cancel().catch(()=>{})}return txt.slice(0,18000)}throw Error('Tipo sem extração textual automática. Cole um trecho manualmente.')}
  function renderAI(p){p.append(heading('Assistente.','Um chat opcional para trabalhar com o contexto que você escolher.','IA / CONTROLE PRIVADO'));const onlineEnabled=owner()&&!!S.session.ai?.onlineAvailable;if((S.aiMode==='online'&&!onlineEnabled)||!owner()){S.aiMode='off';S.aiKey='';S.aiModel=''}let mode=select([['off','Desligada'],['local','Local · Ollama'],['online',onlineEnabled?'Online · OpenAI API':'Online · não configurada']],S.aiMode);if(!onlineEnabled)mode.querySelector('option[value=online]').disabled=true;if(!owner())mode.querySelector('option[value=local]').disabled=true;mode.onchange=()=>{S.aiMode=mode.value;S.aiKey='';S.aiModel='';updateChrome();render()};let cfg=box('ai-config',field('Modo de IA',mode),el('p','privacy','As funções de notas, tarefas, calendário, chat e arquivos não dependem da IA. Nenhuma ação será executada automaticamente.'));let history=active('aiMessages').sort((a,b)=>(a.createdAt||'').localeCompare(b.createdAt||''));if(S.aiMode==='off'){cfg.append(el('p','notice',owner()?'IA desligada. Selecione um modo quando quiser usá-la.':'A IA só pode ser usada pelo administrador deste espaço. Você pode consultar o histórico compartilhado.'));p.append(cfg);if(history.length)p.append(el('h2','','Histórico deste espaço'),box('messages',...history.map(aiBubble)));return}
    let model=input('text',S.aiModel||'',S.aiMode==='local'?'Nome do modelo no Ollama (ex.: llama3.2)':'Modelo disponível na sua conta da API');model.required=true;model.oninput=()=>S.aiModel=model.value;cfg.append(field('Modelo',model));if(S.aiMode==='local'){cfg.append(el('p','privacy','A ponte no computador recebe somente solicitações autorizadas e as envia ao Ollama local. '+(S.session.ai?.localAvailable?'Ponte configurada.':'Configure e abra a ponte antes do envio.')));if(owner())cfg.append(btn('Criar chave da ponte',bridgeDialog,'outlined'))}else{let api=input('password',S.aiKey,'Chave da sua API OpenAI');api.autocomplete='off';api.oninput=()=>S.aiKey=api.value;cfg.append(field('Chave API (somente nesta sessão)',api),el('p','privacy','A IA online envia apenas a mensagem e o contexto selecionado à API OpenAI. Pode haver cobrança pela API. Seu código de acesso e a chave não são armazenados nas mensagens.'))}
    let ctx=box('context-selects');for(let [type,label,records] of [['notes','Notas',active('notes')],['tasks','Tarefas',active('tasks')],['files','Arquivos',active('files')]]){let choices=box('context-list');for(let item of records){let ck=input('checkbox');ck.checked=S.aiContext[type].has(item.id);ck.onchange=()=>ck.checked?S.aiContext[type].add(item.id):S.aiContext[type].delete(item.id);choices.append(append(el('label'),ck,el('span','',item.title||item.filename)))}if(!records.length)choices.append(el('span','dim tiny','Nenhum registro.'));ctx.append(box('',el('div','small-label',label),choices))}cfg.append(el('div','small-label','CONTEXTO AUTORIZADO / OPCIONAL'),ctx);
    let manual=textarea(S.aiManual||'','Trecho manual de um documento, imagem ou anotação (opcional)');manual.oninput=()=>S.aiManual=manual.value;cfg.append(field('Trecho adicional autorizado',manual),el('p','privacy','Arquivos TXT/Markdown e PDFs com texto podem fornecer trechos limitados. PDF digitalizado requer OCR; imagens e áudio não são interpretados automaticamente.'));
    let chat=box('messages',...history.map(aiBubble)),prompt=textarea(S.aiDraft,'Pergunte à IA…');prompt.oninput=()=>S.aiDraft=prompt.value;prompt.disabled=!canWrite();let progress=el('p','ai-status',S.aiJob?'Solicitação em andamento…':'');let send=writeBtn('Enviar para IA ↗',guarded(async()=>{if(S.aiJob)return;let msg=prompt.value.trim(),mod=model.value.trim();if(!msg||!mod){notify('Informe o modelo e a mensagem.');return}if(S.aiMode==='online'&&!S.aiKey.trim()){notify('Informe sua chave da API.');return}
      let notes=[...S.aiContext.notes].filter(id=>active('notes').some(n=>n.id===id)),tasks=[...S.aiContext.tasks].filter(id=>active('tasks').some(n=>n.id===id)),files=[...S.aiContext.files].filter(id=>active('files').some(n=>n.id===id)),excerpts=[];if([notes,tasks,files].some(v=>v.length>30))throw Error('Selecione no máximo 30 itens de cada tipo.');const modeNow=S.aiMode,sp=S.space;
      if(modeNow==='online'&&!confirm('Enviar esta mensagem, '+notes.length+' nota(s), '+tasks.length+' tarefa(s) e trechos de '+files.length+' arquivo(s) selecionado(s) para a API OpenAI? Pode haver cobrança na sua conta da API.'))return;
      send.disabled=true;progress.textContent='Preparando contexto selecionado…';try{for(let id of files){const f=find('files',id);try{let txt=await fileExcerpt(f);excerpts.push({fileId:id,label:boundedText(f.filename,240,false),text:boundedText(txt,30000)})}catch(e){notify(f.filename+': '+e.message);throw Error('Não foi possível extrair um dos arquivos. Desmarque-o ou forneça um trecho manual.')}}const delim='\n\n---\nTRECHO MANUAL AUTORIZADO PELO USUÁRIO:\n';if(utf8Length(msg)>32000)throw Error('A mensagem deve ter até 32.000 bytes de texto.');let manualText=manual.value.trim();if(manualText){let remaining=Math.min(18000,32000-utf8Length(msg)-utf8Length(delim));if(remaining<=0||utf8Length(manualText)>remaining)throw Error('Reduza o trecho manual para '+Math.max(0,remaining)+' bytes de texto.');msg+=delim+boundedText(manualText,remaining)};if(S.space!==sp||S.aiMode!==modeNow)throw Error('Modo ou espaço alterado; envio cancelado.');let body={mode:modeNow,model:mod,prompt:msg,noteIds:notes,taskIds:tasks,fileIds:files,excerpts,...(modeNow==='online'?{consent:true,apiKey:S.aiKey.trim()}:{} )};S.aiDraft='';prompt.value='';progress.textContent=modeNow==='local'?'Enviando à ponte local…':'Aguardando a API…';let r=await request('ai_submit',{method:'POST',space:sp,body});if(r.status==='done'){await reload();render();notify('Resposta recebida.')}else if(r.jobId){S.aiJob={id:r.jobId,space:sp};pollAI();render()}else throw Error('A IA não retornou uma resposta.')}finally{send.disabled=false}
    }));if(S.aiJob)send.disabled=true;
    p.append(cfg,box('chat-layout',chat,progress,box('compose',prompt,send)));requestAnimationFrame(()=>chat.scrollTop=chat.scrollHeight)}
  function aiBubble(m){let b=box('bubble '+(m.role==='assistant'?'assistant':''),box('bubble-head',el('span','',m.role==='assistant'?'ASSISTENTE':'VOCÊ'),el('span','',fmtDate(m.createdAt))),el('div','',m.text||''));if(m.role==='assistant')b.append(btn('Copiar resposta',guarded(async()=>{await navigator.clipboard.writeText(m.text||'');notify('Resposta copiada.')}),'subtle'));return b}
  async function pollAI(){let job=S.aiJob;if(!job)return;try{let r=await request('ai_status',{space:job.space,query:{jobId:job.id}});if(S.aiJob!==job)return;if(['done','error'].includes(r.status)){S.aiJob=null;await reload();render();notify(r.status==='done'?'Resposta recebida.':(r.error||'Falha na solicitação de IA.'));return}}catch(e){if(S.aiJob!==job)return;if(e.status===401||e.status===404){S.aiJob=null;notify(e.message);return}}if(S.aiJob===job)setTimeout(pollAI,2500)}
  // Init; Android persists only using the native encrypted bridge, not browser storage.
  async function boot(){
    let saved='';
    try{
      if(window.MirandeskAndroid?.restoreSession)saved=window.MirandeskAndroid.restoreSession()||'';
      else if(isLoopback()){try{saved=(await localConfig()).token}catch{saved=sessionStorage.getItem('orbis_session')||''}}
      else saved=sessionStorage.getItem('orbis_session')||'';
    }catch{}
    if(saved)await login(saved);
  }
  boot();
})();
