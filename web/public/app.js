'use strict';
(() => {
  const T=window.OrbisI18n.t;
  const displayRoomTitle=c=>c?.id==='general'&&['Geral','Meus lembretes'].includes(c.title)?T(c.title):c.title;
  const $ = id => document.getElementById(id);
  const el = (tag, cls='', text='') => {const n=document.createElement(tag);if(cls)n.className=cls;if(text!==''&&text!=null)n.textContent=String(text);return n};
  const append=(parent,...nodes)=>{for(const n of nodes)if(n!=null)parent.append(typeof n==='string'?document.createTextNode(n):n);return parent};
  const box=(cls,...nodes)=>append(el('div',cls),...nodes);
  const btn=(title,fn,cls='subtle',label='')=>{let b=el('button',cls,title);b.type='button';if(label){b.title=label;b.setAttribute('aria-label',label)}b.onclick=fn;return b};
  const input=(type,val='',placeholder='')=>{let n=el('input');n.type=type;n.value=val;n.placeholder=placeholder;return n};
  const textarea=(val='',placeholder='')=>{let n=el('textarea');n.value=val;n.placeholder=placeholder;return n};
  const select=(values,val)=>{let n=el('select');values.forEach(v=>{const o=el('option','',v[1]);o.value=v[0];n.append(o)});n.value=val??values[0]?.[0]??'';return n};
  // Android portrait: preserve the native select and its value/events, but
  // present a themed, modal option sheet instead of the OS spinner.
  const selectPortrait=window.matchMedia('(orientation: portrait)');
  let androidSelectPicker=null,androidSelectPress=null,androidSelectOpenTimer=0;
  function useAndroidPicker(s){return !!window.MirandeskAndroid&&selectPortrait.matches&&s instanceof HTMLSelectElement&&!s.matches(':disabled')&&!s.multiple&&s.size<=1&&s.isConnected}
  const pickerDisabled=o=>o.disabled||o.parentElement?.tagName==='OPTGROUP'&&o.parentElement.disabled;
  const pickerHidden=o=>o.hidden||o.parentElement?.tagName==='OPTGROUP'&&o.parentElement.hidden;
  function pickerLabel(s){const direct=s.getAttribute('aria-label');if(direct)return direct;const labelled=s.getAttribute('aria-labelledby');if(labelled){const text=labelled.split(/\s+/).map(id=>document.getElementById(id)?.textContent?.trim()||'').join(' ').trim();if(text)return text}const l=s.labels?.[0];if(l){const copy=l.cloneNode(true);copy.querySelectorAll('select,input,button,textarea').forEach(n=>n.remove());const text=copy.textContent.trim();if(text)return text}return s.title||T("Escolher opção")}
  function closeAndroidPicker(restore=true){clearTimeout(androidSelectOpenTimer);androidSelectOpenTimer=0;const p=androidSelectPicker;if(!p)return false;androidSelectPicker=null;p.observer?.disconnect();p.treeObserver?.disconnect();clearTimeout(p.typeTimer);for(const [name,value] of Object.entries(p.previousARIA)){if(value===null)p.source.removeAttribute(name);else p.source.setAttribute(name,value)}if(p.dialog.open)p.dialog.close();p.dialog.remove();if(restore&&p.source.isConnected&&!p.source.matches(':disabled')&&(!p.parentDialog||p.parentDialog.open))try{p.source.focus({preventScroll:true})}catch{}return true}
  function openAndroidPicker(source,opening=null){
    clearTimeout(androidSelectOpenTimer);androidSelectOpenTimer=0;
    if(!useAndroidPicker(source))return false;
    if(androidSelectPicker?.source===source)return true;
    closeAndroidPicker(false);const parentDialog=source.closest('dialog'),d=el('dialog','android-select-dialog'),title=el('h2','android-select-title',pickerLabel(source)),list=box('android-select-list');
    title.id='android-select-title';list.id='android-select-options';list.setAttribute('role','listbox');list.setAttribute('aria-labelledby',title.id);d.setAttribute('aria-labelledby',title.id);
    const dismiss=btn(T("Fechar"),()=>closeAndroidPicker(),'outlined android-select-close',T("Fechar seleção"));
    d.append(box('android-select-head',title,dismiss),list);document.body.append(d);
    const previousARIA={};for(const name of ['aria-expanded','aria-controls'])previousARIA[name]=source.getAttribute(name);
    const p={source,parentDialog,dialog:d,list,previousARIA,options:[],observer:null,treeObserver:null,type:'',typeTimer:0,opening};androidSelectPicker=p;
    const values=Array.from(source.options);let group=null;
    const choose=(option,index)=>{if(androidSelectPicker!==p||!useAndroidPicker(source)||source.options[index]!==option||pickerDisabled(option)||pickerHidden(option)){closeAndroidPicker();return}const changed=source.selectedIndex!==index;source.selectedIndex=index;closeAndroidPicker();if(changed){source.dispatchEvent(new Event('input',{bubbles:true}));source.dispatchEvent(new Event('change',{bubbles:true}))}};
    values.forEach((option,index)=>{
      if(pickerHidden(option))return;
      const owner=option.parentElement?.tagName==='OPTGROUP'?option.parentElement:null;
      if(owner!==group){group=owner;if(group)list.append(el('div','android-select-group',group.label))}
      const selected=index===source.selectedIndex,row=btn('',()=>choose(option,index),'android-select-option'+(selected?' active':''));
      row.setAttribute('role','option');row.setAttribute('aria-selected',String(selected));row.disabled=pickerDisabled(option);row.tabIndex=-1;
      row.append(el('span','android-select-option-label',option.label||option.textContent),el('span','android-select-check',selected?'✓':''));row.lastElementChild.setAttribute('aria-hidden','true');list.append(row);p.options.push(row);
    });
    if(!p.options.length)list.append(el('p','muted',T("Nenhuma opção disponível.")));
    const enabled=()=>p.options.filter(row=>!row.disabled);
    const focusRow=row=>{if(!row)return;for(const r of p.options)r.tabIndex=r===row?0:-1;try{row.focus({preventScroll:true});row.scrollIntoView({block:'nearest',inline:'nearest'})}catch{}};
    const selected=enabled().find(row=>row.getAttribute('aria-selected')==='true')||enabled()[0];
    d.addEventListener('cancel',e=>{e.preventDefault();closeAndroidPicker()});
    d.addEventListener('close',()=>{if(androidSelectPicker===p)closeAndroidPicker()});
    // A touch-up that opened the sheet may generate its subsequent click on
    // the new top layer. Swallow that one gesture, not the next option tap.
    d.addEventListener('click',e=>{const o=p.opening;if(o&&performance.now()-o.at<350&&e.pointerId===o.id&&Math.hypot(e.clientX-o.x,e.clientY-o.y)<=12){p.opening=null;e.preventDefault();e.stopImmediatePropagation()}},true);
    d.addEventListener('click',e=>{if(e.target===d){const r=d.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)closeAndroidPicker()}});
    d.addEventListener('keydown',e=>{
      if(e.key==='Escape'){e.preventDefault();e.stopPropagation();closeAndroidPicker();return}
      const rows=enabled(),current=rows.indexOf(document.activeElement);let target=null;
      if(e.key==='ArrowDown')target=rows[Math.min(rows.length-1,current+1)];
      else if(e.key==='ArrowUp')target=rows[Math.max(0,current<0?rows.length-1:current-1)];
      else if(e.key==='Home')target=rows[0];else if(e.key==='End')target=rows.at(-1);
      else if(e.key==='PageDown')target=rows[Math.min(rows.length-1,Math.max(0,current)+7)];else if(e.key==='PageUp')target=rows[Math.max(0,current-7)];
      else if((e.key==='Enter'||e.key===' ')&&current>=0){e.preventDefault();e.stopPropagation();rows[current].click();return}
      else if(e.key.length===1&&!e.ctrlKey&&!e.metaKey&&!e.altKey){clearTimeout(p.typeTimer);p.type+=e.key.toLocaleLowerCase();p.typeTimer=setTimeout(()=>p.type='',650);target=[...rows.slice(current+1),...rows.slice(0,current+1)].find(r=>r.firstElementChild.textContent.trim().toLocaleLowerCase().startsWith(p.type))}
      if(target){e.preventDefault();e.stopPropagation();focusRow(target)}
    });
    try{d.showModal()}catch{closeAndroidPicker(false);return false}
    source.setAttribute('aria-expanded','true');source.setAttribute('aria-controls',list.id);
    if(selected)focusRow(selected);else dismiss.focus({preventScroll:true});
    // If the app changes this select while its sheet is open, dismiss instead
    // of applying an old option to a field that no longer exists.
    p.observer=new MutationObserver(()=>{if(androidSelectPicker===p)closeAndroidPicker()});
    p.observer.observe(source,{subtree:true,childList:true,characterData:true,attributes:true,attributeFilter:['disabled','hidden','selected','value','label','multiple','size']});
    p.treeObserver=new MutationObserver(()=>{if(androidSelectPicker===p&&(!useAndroidPicker(source)||parentDialog&&!parentDialog.open))closeAndroidPicker(false)});
    p.treeObserver.observe(document.body,{subtree:true,childList:true,attributes:true,attributeFilter:['disabled','open']});
    return true
  }
  // Cancel the native dropdown on a tap without opening while the user is
  // dragging/scrolling the surrounding form. Mouse and accessibility clicks
  // are caught too; outside Android portrait nothing is intercepted.
  document.addEventListener('pointerdown',e=>{const source=e.target.closest?.('select');if(!useAndroidPicker(source)||e.button!==0)return;e.preventDefault();e.stopImmediatePropagation();androidSelectPress={source,id:e.pointerId,x:e.clientX,y:e.clientY}},true);
  document.addEventListener('pointermove',e=>{const p=androidSelectPress;if(p&&e.pointerId===p.id&&Math.hypot(e.clientX-p.x,e.clientY-p.y)>12)androidSelectPress=null},true);
  document.addEventListener('pointercancel',e=>{if(androidSelectPress?.id===e.pointerId)androidSelectPress=null},true);
  document.addEventListener('pointerup',e=>{const p=androidSelectPress;if(!p||e.pointerId!==p.id)return;androidSelectPress=null;if(useAndroidPicker(p.source)&&Math.hypot(e.clientX-p.x,e.clientY-p.y)<=12){e.preventDefault();e.stopImmediatePropagation();const opening={id:p.id,x:e.clientX,y:e.clientY,at:performance.now()};clearTimeout(androidSelectOpenTimer);androidSelectOpenTimer=setTimeout(()=>{if(!androidSelectPicker)openAndroidPicker(p.source,opening)},0)}},true);
  document.addEventListener('mousedown',e=>{const source=e.target.closest?.('select');if(useAndroidPicker(source)&&e.button===0){e.preventDefault();e.stopImmediatePropagation()}},true);
  document.addEventListener('click',e=>{const source=e.target.closest?.('select');if(useAndroidPicker(source)){e.preventDefault();e.stopImmediatePropagation();openAndroidPicker(source)}},true);
  document.addEventListener('keydown',e=>{const source=e.target;if(useAndroidPicker(source)&&!e.ctrlKey&&!e.metaKey&&['Enter',' ','ArrowDown','ArrowUp','F4'].includes(e.key)){e.preventDefault();e.stopImmediatePropagation();openAndroidPicker(source)}},true);
  selectPortrait.addEventListener?.('change',()=>{androidSelectPress=null;if(!selectPortrait.matches)closeAndroidPicker()});
  // Existing Android Activity calls this hook for the hardware Back action.
  const priorAndroidBack=window.mirandeskBack;
  window.mirandeskCloseSelectPicker=()=>closeAndroidPicker();
  window.mirandeskBack=()=>closeAndroidPicker()||(typeof priorAndroidBack==='function'&&!!priorAndroidBack());
  const field=(label,n)=>{let p=el('label','field');p.append(el('span','muted tiny',label),n);return p};
  const row=(...nodes)=>box('row',...nodes);
  const empty=(title,desc,action)=>append(box('empty',el('strong','',title),el('div','',desc)),action);
  const normalId=()=>crypto.randomUUID?crypto.randomUUID():[...crypto.getRandomValues(new Uint8Array(16))].map(b=>b.toString(16).padStart(2,'0')).join('');
  const iso=()=>new Date().toISOString();
  const fmtSize=b=>{if(b==null)return '—';let units=['B','KiB','MiB','GiB','TiB'],v=Number(b)||0,i=0;while(v>=1024&&i<units.length-1){v/=1024;i++}return (i===0?v.toFixed(0):v.toFixed(v>=100?0:1)).replace('.',window.OrbisI18n.code==='en'?'.':',')+' '+units[i]};
  const fmtDate=d=>d?new Date(d.length===10?d+'T12:00:00':d).toLocaleDateString(window.OrbisI18n.tag,{day:'2-digit',month:'short',year:'numeric'}):'—';
  const localDate=d=>{let a=d.getFullYear(),m=String(d.getMonth()+1).padStart(2,'0'),n=String(d.getDate()).padStart(2,'0');return a+'-'+m+'-'+n};
  const taskWhen=(date,time)=>date?fmtDate(date)+(time?T(" às ")+time:''):'—';
  const today=()=>localDate(new Date());const difference=(a,b)=>Math.round((Date.parse(a+'T00:00:00Z')-Date.parse(b+'T00:00:00Z'))/86400000);
  const statusNames={todo:T("A fazer"),doing:T("Em andamento"),done:T("Concluído")};
  const prioNames={low:T("Baixa"),normal:'Normal',high:T("Alta")};
  const views=[['home','⌂',T("Visão geral")],['notes','▤',T("Notas")],['tasks','☑',T("Tarefas")],['kanban','▥','Kanban'],['calendar','▦',T("Calendário")],['timeline','≋',T("Cronograma")],['chat','◫','Chat'],['team','◎',T("Equipes")],['manager','▥',T("Gestão")],['files','▱',T("Arquivos")],['graph','◎',T("Rede de notas")],['boards','▧',T("Referências")],['ai','◇',T("IA opcional")]];
  // Canonical 24×24 outline navigation icons; identical paths are used by native desktop.
  const navigationIconPaths={"home":["M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z"],"notes":["M6 3h13a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a3 3 0 0 1-3-3V6a3 3 0 0 1 3-3z M7 3v18 M10 8h7 M10 12h7 M10 16h4 M2 8h3 M2 16h3"],"tasks":["M3 5h6v6H3z M4.5 7.5l1.5 1.5 3-4 M12 6h9 M12 10h6 M3 15h6v6H3z M12 16h9 M12 20h6"],"kanban":["M3 4h5v16H3z M10 4h5v12h-5z M17 4h4v8h-4z M4.5 8h2 M11.5 8h2 M18.3 8h1.4"],"calendar":["M3 6h18v15H3z M3 10h18 M7 3v6 M17 3v6 M7 13h1 M12 13h1 M17 13h1 M7 17h1 M12 17h1 M17 17h1"],"timeline":["M4 3v18h17 M7 6h7v3H7z M10 11h10v3H10z M15 16h6v3h-6z"],"chat":["M3 4h13v10H8l-5 4z M9 14v3h8l4 4V9h-5 M6 8h7 M6 11h4"],"team":["M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M2 21v-3a6 6 0 0 1 6-6h2a6 6 0 0 1 6 6v3 M17 4a3.5 3.5 0 0 1 0 7 M18 13a5 5 0 0 1 4 5v3"],"manager":["M3 3v18h18 M7 17v-4 M12 17V9 M17 17V5 M6 10l5-5 4 2 5-4"],"files":["M3 6h7l2 3h9v11H3z M3 6V4h7l2 2h7v3"],"graph":["M5 12l6-7 M5 12l7 7 M13 5l6 5 M13 19l6-7 M12 7v10","M5 10a2 2 0 1 0 0 4 2 2 0 0 0 0-4z M12 3a2 2 0 1 0 0 4 2 2 0 0 0 0-4z M12 17a2 2 0 1 0 0 4 2 2 0 0 0 0-4z M20 9a2 2 0 1 0 0 4 2 2 0 0 0 0-4z"],"boards":["M3 4h18v16H3z M5 17l5-6 4 4 2-2 3 4 M15 8a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3z"],"ai":["M12 2l2.5 6.5L21 11l-6.5 2.5L12 20l-2.5-6.5L3 11l6.5-2.5L12 2z M20 2v4 M18 4h4 M4 18v4 M2 20h4"],"browser":["M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20z M16 8l-2 6-6 2 2-6 6-2z"],"profile":["M12 3a4 4 0 1 0 0 8 4 4 0 0 0 0-8z M4 21v-2a7 7 0 0 1 7-7h2a7 7 0 0 1 7 7v2"],"storage":["M4 4h16v6H4z M4 14h16v6H4z M7 7h1 M7 17h1 M11 7h6 M11 17h6"],"update":["M20 6v5h-5 M20 11A8 8 0 1 0 19 17 M4 18v-5h5"],"settings":["M12 3l2 2 3-.3 1.3 2.6 2.7 1-.3 3 1.3 2.7-2 2.2-.7 3-3 .4-2.3 2-2.4-1.7-3 .2-1.1-2.8-2.5-1.5.5-3-1.1-2.8 2.1-2.1.8-2.9 3-.3L12 3z M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"],"logout":["M10 4H4v16h6 M9 12h12 M16 7l5 5-5 5"],"expand":["M9 3H3v18h6 M9 3v18 M12 8l5 4-5 4 M19 3h2v18h-2"],"collapse":["M9 3H3v18h6 M9 3v18 M17 8l-5 4 5 4 M19 3h2v18h-2"],"spaces":["M3 5h8v7H3z M13 5h8v7h-8z M3 14h8v5H3z M13 14h8v5h-8z"]};
  function navigationIcon(id,cls='nav-icon'){const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg');svg.classList.add(cls);svg.setAttribute('viewBox','0 0 24 24');svg.setAttribute('fill','none');svg.setAttribute('stroke','currentColor');svg.setAttribute('stroke-width','2');svg.setAttribute('stroke-linecap','round');svg.setAttribute('stroke-linejoin','round');svg.setAttribute('aria-hidden','true');svg.setAttribute('focusable','false');for(const d of navigationIconPaths[id]||navigationIconPaths.home){const p=document.createElementNS(ns,'path');p.setAttribute('d',d);svg.append(p)}return svg}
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
    if(S.offline&&method!=='GET')throw Error(T("O computador está desconectado. As alterações não foram enviadas. Reconecte antes de salvar."));
    let u=new URL('api.php',location.href);u.searchParams.set('action',action);if(space)u.searchParams.set('space',space);Object.entries(query).forEach(([k,v])=>{if(v!==''&&v!=null)u.searchParams.set(k,v)});
    let opts={method,cache:'no-store',headers:{Authorization:'Bearer '+S.token,...headers},signal};
    if(body!==undefined){if(raw)opts.body=body;else{opts.body=JSON.stringify(body);opts.headers['Content-Type']='application/json'}}
    let res=await fetch(u,opts);
    if(!res.ok){let details='';try{let j=await res.json();details=j.error||j.message||''}catch{};if(res.status===401)details=T("Código inválido ou acesso revogado.");throw Object.assign(new Error(T(details)||T("Erro HTTP ")+res.status),{status:res.status})}
    if(raw&&method==='GET')return res;
    let j=await res.json();if(j.error)throw new Error(T(j.error));return j;
  }
  const guarded=fn=>async(...args)=>{try{return await fn(...args)}catch(e){if(e.name!=='AbortError')notify(e.message||T("Não foi possível concluir."))}};
  async function refreshSession(){S.session=await request('session',{space:''});S.storage=S.session.storage;updateChrome()}
  async function refreshMembers(sp=S.space,force=false){
    if(!sp||sp!==S.space||(!force&&Date.now()-S.membersAt<8000))return false;
    try{const r=await request('team_members',{space:sp});if(sp!==S.space)return false;const arr=Array.isArray(r.members)?r.members:[];const changed=JSON.stringify(arr)!==JSON.stringify(S.members);S.members=arr;S.membersAt=Date.now();return changed}catch{return false}
  }
  const avatars={initials:'',planet:'🪐',star:'⭐',moon:'🌙',leaf:'🌿',cat:'🐈',fox:'🦊',bird:'🐦',lightning:'⚡',flame:'🔥',wave:'🌊',gem:'💎',sun:'☀️'};
  const roleLabel=role=>role==='owner'?T("Proprietário"):role==='write'?T("Editor"):T("Leitura");
  const member=id=>S.members.find(m=>m.id===id)||(S.session?.profile?.id===id?{...S.session.profile,role:S.session.role,active:true}:null);
  const validAvatarImage=s=>{if(typeof s!=='string'||s.length>48*1024||s.length<16||s.length%4!==0||!s.startsWith('/9j/')||! /^[A-Za-z0-9+/]+={0,2}$/.test(s))return false;try{return atob(s.slice(-8)).endsWith('\xff\xd9')}catch{return false}};
  function avatarNode(profile={},small=false){let name=(profile.name||T("Membro")).trim(),initial=(name.split(/\s+/).filter(Boolean).slice(0,2).map(x=>Array.from(x)[0]||'').join('').toUpperCase()||'?');let mark=el('span','team-avatar'+(small?' small':''),avatars[profile.avatar]||initial);mark.title=name;mark.setAttribute('aria-hidden','true');if(validAvatarImage(profile.avatarImage)){const img=el('img','avatar-photo');img.alt='';img.decoding='async';img.src='data:image/jpeg;base64,'+profile.avatarImage;img.onerror=()=>mark.replaceChildren(document.createTextNode(avatars[profile.avatar]||initial));mark.replaceChildren(img)}return mark}
  async function cropAvatarPhoto(file){
    if(!file||file.size<12||file.size>20*1024*1024)throw Error(T("Escolha uma imagem de até 20 MB."));const b=new Uint8Array(await file.slice(0,16).arrayBuffer());const text=String.fromCharCode(...b),isJPEG=b[0]===255&&b[1]===216&&b[2]===255,isPNG=b[0]===137&&text.slice(1,4)==='PNG',isWebP=text.slice(0,4)==='RIFF'&&text.slice(8,12)==='WEBP',isGIF=text.startsWith('GIF87a')||text.startsWith('GIF89a'),isBMP=text.startsWith('BM'),isAVIF=text.slice(4,8)==='ftyp'&&['avif','avis'].includes(text.slice(8,12));if(!(isJPEG||isPNG||isWebP||isGIF||isBMP||isAVIF))throw Error(T("Use uma imagem JPEG, PNG, WebP, GIF, BMP ou AVIF."));
    let bitmap,url;try{if(typeof createImageBitmap==='function')bitmap=await createImageBitmap(file);else{url=URL.createObjectURL(file);bitmap=await new Promise((resolve,reject)=>{const img=new Image();img.onload=()=>resolve(img);img.onerror=()=>reject(Error(T("Imagem inválida.")));img.src=url})}
      const w=bitmap.width,h=bitmap.height;if(!w||!h||w>8192||h>8192||w*h>32000000)throw Error(T("Imagem muito grande; escolha uma foto menor."));const canvas=document.createElement('canvas');canvas.width=canvas.height=128;const ctx=canvas.getContext('2d');if(!ctx)throw Error(T("Não foi possível preparar a imagem."));ctx.fillStyle='#ffffff';ctx.fillRect(0,0,128,128);const side=Math.min(w,h);ctx.drawImage(bitmap,(w-side)/2,(h-side)/2,side,side,0,0,128,128);for(const quality of [.88,.72,.55,.4]){const data=canvas.toDataURL('image/jpeg',quality).slice('data:image/jpeg;base64,'.length);if(validAvatarImage(data))return data}throw Error(T("Não foi possível compactar a foto."));
    }finally{bitmap?.close?.();if(url)URL.revokeObjectURL(url)}
  }
  function profileName(profile={}){return profile.name?.trim()||T("Membro")}
  function personBadge(profile={},prefix='',small=true){const roster=profile.id?member(profile.id):null;return box('person-badge',avatarNode({...profile,avatarImage:roster?.active!==false&&roster?.avatarImage||profile.avatarImage},small),el('span','',prefix+profileName(profile)))}
  function taskPeople(t){let creator=t.createdBy?{id:t.createdBy,name:t.createdByName||member(t.createdBy)?.name||T("Membro"),avatar:t.createdByAvatar||member(t.createdBy)?.avatar}:null;let assigned=t.assigneeId?{id:t.assigneeId,name:t.assigneeName||member(t.assigneeId)?.name||T("Membro"),avatar:t.assigneeAvatar||member(t.assigneeId)?.avatar}:null;return box('task-people',creator?personBadge(creator,T("Criado por ")):el('span','person-muted',T("Criador não registrado")),assigned?personBadge(assigned,T("Responsável: ")):el('span','person-muted',T("Sem responsável")))}

  // Native stores this intentionally limited last-synced snapshot encrypted for the paired PC.
  // No chat/files or tokens. Deleted records are excluded; long note bodies are visibly shortened.
  function cacheNativeSnapshot(state){
    if(!window.MirandeskAndroid?.cacheOfflineSnapshot||state?.space?.id!==S.space)return;
    try{
      const clean=(v,limit)=>{const text=typeof v==='string'?v:'';return text.length>limit?text.slice(0,Math.max(0,limit-25))+T("\n[Prévia abreviada]"):text};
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
    const e=++draftEpoch;clearTimeout(draftTimer);noteDrafts.clear();noteBases.clear();noteLoaded.clear();manualNoteQueue.clear();noteListRefresh=null;notePostingSpace='';noteLinksOpen.clear();draftSending=false;draftContext=null;
    const native=window.MirandeskAndroid,c={epoch:e,prefix:'orbis-note-draft-v1:'+draftHash(location.origin+'\0draft-scope\0'+token)+':',key:null,native:!!(native?.storeNoteDraft&&native?.readNoteDraft&&native?.deleteNoteDraft)};
    if(!c.native&&crypto.subtle){try{const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(location.origin+'\0orbis-public-draft-key\0'+token));c.key=await crypto.subtle.importKey('raw',bytes,'AES-GCM',false,['encrypt','decrypt'])}catch{}}
    if(e===draftEpoch&&S.token===token)draftContext=c;
  }
  // Only a boolean preference is stored outside the existing encrypted draft
  // journal. The scope is a digest of app origin, authenticated token and space.
  let manualNoteQueue=new Map(),noteListRefresh=null,notePostingSpace='',noteLinksOpen=new Map();
  const noteAutosaveKey=space=>'orbis'+'-note-autosave-v1:'+draftHash(location.origin+'\0'+S.token+'\0'+space);
  // Local-only note IDs are opaque random identifiers, never note contents. The
  // unchanged encrypted journal carries the content; the local index enables recovery
  // for IDs which do not exist in the server catalog yet (including Android bridge).
  const localNotePrefix=()=>'orbis'+'-local-note-ids-v1:'+draftHash(location.origin+'\0'+S.token)+':';
  const localNoteKey=space=>localNotePrefix()+draftHash(space);
  const validLocalId=id=>typeof id==='string'&&/^[A-Za-z0-9_-]{16,80}$/.test(id);
  function localNoteIds(space){const raw=localStorage.getItem(localNoteKey(space));if(!raw)return[];const ids=JSON.parse(raw);if(!Array.isArray(ids)||ids.length>128||ids.some(id=>!validLocalId(id)))throw Error(T("Índice de notas locais inválido."));return [...new Set(ids)]}
  function setLocalNoteId(space,id,present){const ids=localNoteIds(space),next=present?[...new Set([...ids,id])]:ids.filter(v=>v!==id);if(next.length>128)throw Error(T("Há muitas notas locais. Salve ou descarte uma nota antes de criar outra."));const k=localNoteKey(space);if(next.length)localStorage.setItem(k,JSON.stringify(next));else localStorage.removeItem(k)}
  function localNotePlaceholder(r){return {id:r.id,...r.value,updatedAt:new Date(r.at).toISOString(),localNew:true}}
  function editorNotes(space=S.space){const list=active('notes');for(const r of noteDrafts.values())if(r.space===space&&!list.some(n=>n.id===r.id))list.push({...localNotePlaceholder(r),localNew:!!r.localNew});return list}
  async function createLocalNote(space){const id=normalId();try{setLocalNoteId(space,id,true)}catch(e){notify(e.message||T("Não foi possível garantir a recuperação da nova nota local."));return null}const base=noteSnapshot({}),value=noteSnapshot({title:T("Nova nota"),body:'',links:[]}),r={schema:1,space,id,base,value,at:Date.now(),conflict:false,durable:false,localNew:true};noteDrafts.set(draftKey(space,id),r);noteBases.set(draftKey(space,id),base);await persistNoteDraft(r);return {item:localNotePlaceholder(r)}}
  function noteAutoEnabled(space=S.space){if(!S.token||!space)return false;try{return localStorage.getItem(noteAutosaveKey(space))!=='off'}catch{return false}}
  function setNoteAuto(space,on){if(!S.session?.spaces?.some(x=>x.id===space)||!['owner','write'].includes(S.session.role))return false;try{const k=noteAutosaveKey(space),v=on?'on':'off';localStorage.setItem(k,v);if(localStorage.getItem(k)!==v)throw Error(T("Preferência indisponível."));return true}catch{notify(T("Não foi possível guardar a preferência neste aparelho. O modo de salvamento não foi alterado."));return false}}
  window.addEventListener('beforeunload',e=>{if([...noteDrafts.values()].some(r=>!r.durable)){e.preventDefault();e.returnValue=''}});window.addEventListener('storage',e=>{if(S.token&&S.space&&e.key===noteAutosaveKey(S.space)){paintDraftStatus();scheduleNoteDrafts(0)}});
  function noteListChanged(space,id){if(noteListRefresh?.space===space&&noteListRefresh.valid())noteListRefresh.update(id)}
  function draftStatus(r,space=S.space){const auto=noteAutoEnabled(space);if(!['owner','write'].includes(S.session?.role))return T("Somente leitura");if(!r)return auto?T("Salvo automaticamente"):T("Salvo");if(r.conflict)return T("● Outra versão encontrada. Rascunho mantido.");if(r.sending)return T("● Salvando…");if(r.error)return r.durable?(auto?T("● Sem sincronização · rascunho protegido"):T("● Falha ao salvar · rascunho protegido")):T("● Falha ao salvar · mantenha o app aberto");if(!auto)return r.durable?T("● Rascunho protegido · aguarda salvar"):T("● Rascunho pendente · mantenha o app aberto");return r.durable?T("● Rascunho protegido · sincronizando…"):T("● Alteração pendente")}
  function paintDraftStatus(changed){if(changed)noteListChanged(changed.space,changed.id);const node=document.querySelector('.note-save-status');if(!node)return;const r=noteDrafts.get(draftKey(S.space,S.noteId));node.textContent=draftStatus(r);S.noteDirty=!!r;const copy=document.querySelector('.note-recovery-copy'),save=document.querySelector('.note-manual-save button'),toggle=document.querySelector('.note-auto-toggle input');if(copy)copy.hidden=!r?.conflict;if(save)save.disabled=!canWrite()||!r||!!r.conflict||!!r.sending;if(toggle)toggle.disabled=notePostingSpace===S.space;if(toggle&&toggle.checked!==noteAutoEnabled(S.space)){toggle.checked=noteAutoEnabled(S.space);toggle.dispatchEvent(new Event('note-mode-refresh'))}}
  async function persistNoteDraft(r){
    const c=draftContext,k=draftKey(r.space,r.id),json=JSON.stringify({schema:1,space:r.space,id:r.id,base:r.base,value:r.value,at:r.at});
    if(!c||!S.token||noteDrafts.get(k)!==r)return;
    try{
      if(c.native){r.durable=window.MirandeskAndroid.storeNoteDraft(S.token,r.space,r.id,json)===true}
      else if(c.key){const name=draftStorageKey(c,r.space,r.id),iv=crypto.getRandomValues(new Uint8Array(12)),cipher=new Uint8Array(await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:new TextEncoder().encode(name)},c.key,new TextEncoder().encode(json)));
        if(c!==draftContext||noteDrafts.get(k)!==r)return;localStorage.setItem(name,JSON.stringify({v:1,iv:toB64(iv),data:toB64(cipher)}));r.durable=true}
    }catch{r.durable=false}
    if(c===draftContext&&noteDrafts.get(k)===r)paintDraftStatus(r)
  }
  async function recoverNoteDrafts(data,space){
    const c=draftContext;if(!c||!S.session?.spaces?.some(x=>x.id===space)||!['owner','write'].includes(S.session.role))return;let ids=[];try{ids=localNoteIds(space)}catch{}
    const indexed=new Set(ids),candidates=new Map((data.notes||[]).map(n=>[n.id,n]));for(const id of ids)if(!candidates.has(id))candidates.set(id,null);
    for(const [id,n] of candidates){const k=draftKey(space,id);if(noteLoaded.has(k))continue;noteLoaded.add(k);
      try{let json='';
        if(c.native)json=window.MirandeskAndroid.readNoteDraft(S.token,space,id)||'';
        else if(c.key){const name=draftStorageKey(c,space,id),v=JSON.parse(localStorage.getItem(name)||'null');if(v?.v===1)json=new TextDecoder().decode(await crypto.subtle.decrypt({name:'AES-GCM',iv:fromB64(v.iv),additionalData:new TextEncoder().encode(name)},c.key,fromB64(v.data)))}
        if(c!==draftContext||!json||noteDrafts.has(k))continue;const r=JSON.parse(json);
        if(draftValid(r,space,id)){r.durable=true;r.localNew=indexed.has(id);r.conflict=r.localNew?!!n&&(!!n.deletedAt||!noteEqual(n,r.value)):!n||!!n.deletedAt||(!noteEqual(n,r.base)&&!noteEqual(n,r.value));noteDrafts.set(k,r);noteBases.set(k,r.base);if(n&&!n.deletedAt&&noteEqual(n,r.value))deleteNoteDraft(r)}
      }catch{}
    }
    if(c===draftContext){S.noteDirty=noteDrafts.has(draftKey(S.space,S.noteId));if(noteDrafts.size)scheduleNoteDrafts(80)}
  }
  function deleteNoteDraft(r){
    const c=draftContext,k=draftKey(r.space,r.id);if(noteDrafts.get(k)!==r)return;noteDrafts.delete(k);manualNoteQueue.delete(k);
    try{if(c?.native)window.MirandeskAndroid.deleteNoteDraft(S.token,r.space,r.id);else if(c?.key)localStorage.removeItem(draftStorageKey(c,r.space,r.id));if(r.localNew)setLocalNoteId(r.space,r.id,false)}catch{}
    paintDraftStatus(r)
  }
  function clearNoteDrafts(){
    const c=draftContext;++draftEpoch;clearTimeout(draftTimer);draftContext=null;
    if(c){try{if(c.native){for(const r of noteDrafts.values())window.MirandeskAndroid.deleteNoteDraft(S.token,r.space,r.id)}
      else for(let i=localStorage.length-1;i>=0;i--){const key=localStorage.key(i);if(key?.startsWith(c.prefix))localStorage.removeItem(key)}}catch{}}
    try{const prefix=localNotePrefix();for(let i=localStorage.length-1;i>=0;i--){const k=localStorage.key(i);if(k?.startsWith(prefix))localStorage.removeItem(k)}}catch{}
    noteDrafts.clear();noteBases.clear();noteLoaded.clear();manualNoteQueue.clear();noteListRefresh=null;notePostingSpace='';noteLinksOpen.clear();draftSending=false
  }
  function draftAllowed(r){return !!r&&S.session?.spaces?.some(x=>x.id===r.space)&&['owner','write'].includes(S.session.role)}
  function autoDraftReady(r){return draftAllowed(r)&&!r.conflict&&!r.error&&noteAutoEnabled(r.space)}
  function hasPendingNoteSends(){return manualNoteQueue.size>0||[...noteDrafts.values()].some(autoDraftReady)}
  function scheduleNoteDrafts(ms=750){clearTimeout(draftTimer);if(hasPendingNoteSends())draftTimer=setTimeout(()=>void flushNoteDrafts(),ms)}
  function editNoteDraft(space,id,base,value){if(!S.session?.spaces?.some(x=>x.id===space)||!['owner','write'].includes(S.session.role))return null;const k=draftKey(space,id),previous=noteDrafts.get(k),snapshot=noteSnapshot(value),baseline=previous?.base||noteBases.get(k)||noteSnapshot(base);
    if(previous&&noteEqual(previous.value,snapshot))return previous;if(!previous&&noteEqual(baseline,snapshot))return null;
    const r={schema:1,space,id,base:baseline,value:snapshot,at:Date.now(),conflict:previous?.conflict||false,durable:false,localNew:!!previous?.localNew};noteDrafts.set(k,r);void persistNoteDraft(r);paintDraftStatus(r);scheduleNoteDrafts();return r
  }
  function saveNoteNow(space,id){const k=draftKey(space,id),r=noteDrafts.get(k);if(!draftAllowed(r)||r.conflict||!canWrite())return;r.error=false;manualNoteQueue.set(k,r);void flushNoteDrafts()}
  async function flushNoteDrafts(){
    if(draftSending||!draftContext||!S.token||!['owner','write'].includes(S.session?.role)||S.offline)return;
    const c=draftContext,token=S.token;let r=null,explicit=false;
    // Explicit requests capture the exact snapshot present at the user's click.
    // Any typing after that click remains an unsent draft when autosave is off.
    for(const [key,requested] of manualNoteQueue){manualNoteQueue.delete(key);const latest=noteDrafts.get(key);if(latest&&!latest.conflict&&draftAllowed(requested)){r=requested;explicit=true;break}}
    if(!r)r=[...noteDrafts.values()].find(autoDraftReady);
    if(!r)return;draftSending=true;r.sending=true;paintDraftStatus(r);const k=draftKey(r.space,r.id);
    try{
      const state=await request('state',{space:r.space});if(c!==draftContext||token!==S.token)return;
      // A preference change while an automated GET was pending must not trigger POST.
      if(!explicit&&!noteAutoEnabled(r.space))return;
      const latestBefore=noteDrafts.get(k);if(!latestBefore||latestBefore.conflict)return;
      const current=state.notes?.find(n=>n.id===r.id),expectedBase=noteBases.get(k)||r.base,isNew=!!r.localNew&&!current;
      const conflict=r.localNew?!!current&&(!!current.deletedAt||!noteEqual(current,r.value)):!current||!!current.deletedAt||(!noteEqual(current,expectedBase)&&!noteEqual(current,r.value));if(conflict){latestBefore.conflict=true;latestBefore.sending=false;void persistNoteDraft(latestBefore);return}
      let saved=current;
      if(isNew||!noteEqual(current,r.value)){notePostingSpace=r.space;paintDraftStatus(r);const result=await request('mutate',{method:'POST',space:r.space,body:{entity:'note',op:'upsert',item:{id:r.id,...r.value},...(isNew?{expectedNoteAbsent:true}:{expectedNote:noteSnapshot(current)})}});if(c!==draftContext||token!==S.token)return;saved=result.item||{id:r.id,...r.value}}
      if(r.localNew){try{setLocalNoteId(r.space,r.id,false)}catch{notify(T("Nota salva. O índice local não pôde ser atualizado."))}r.localNew=false;const live=noteDrafts.get(k);if(live)live.localNew=false;const queued=manualNoteQueue.get(k);if(queued)queued.localNew=false}
      noteBases.set(k,noteSnapshot(saved));const queuedAfter=manualNoteQueue.get(k);if(queuedAfter)queuedAfter.base=noteSnapshot(saved);if(S.space===r.space&&S.data){const at=S.data.notes?.findIndex(n=>n.id===r.id);if(at>=0)S.data.notes[at]=saved;else if(saved)S.data.notes.push(saved)}
      const latest=noteDrafts.get(k);if(latest===r)deleteNoteDraft(r);else if(latest){latest.base=noteSnapshot(saved);latest.sending=false;void persistNoteDraft(latest)}
    }catch(e){if(c!==draftContext)return;const latest=noteDrafts.get(k);if(latest){latest.sending=false;latest.conflict=e.status===409;latest.error=!latest.conflict;void persistNoteDraft(latest)}if(e.status===401||e.status===403){logout(false);return}}
    finally{r.sending=false;if(c===draftContext){notePostingSpace='';draftSending=false;paintDraftStatus(r);if(hasPendingNoteSends())scheduleNoteDrafts(60)}}
  }
  function retryNoteDrafts(){for(const r of noteDrafts.values())if(noteAutoEnabled(r.space))r.error=false;if(hasPendingNoteSends())scheduleNoteDrafts(80)}
  async function saveRecoveredCopy(space,id){
    const r=noteDrafts.get(draftKey(space,id));if(!r||!r.conflict||!canWrite()||S.space!==space)return;
    if(!confirm(T("Criar uma nova nota com seu rascunho, mantendo a versão do outro dispositivo?")))return;
    await mutate('note',{id:normalId(),...r.value,title:r.value.title+T(" (rascunho recuperado)")});deleteNoteDraft(r);dockBodies.delete('notes');render();notify(T("Cópia recuperada salva."))
  }
  async function fetchState(force=false){
    if(!S.space||!S.token||S.busy)return;const sp=S.space;S.busy=true;try{
      let d=await request('state',{space:sp});if(sp!==S.space)return;const reconnect=S.offline;S.offline=false;const rosterChanged=await refreshMembers(sp,force||reconnect||S.lastRevision!==d.revision);if(sp!==S.space)return;
      await recoverNoteDrafts(d,sp);if(sp!==S.space)return;retryNoteDrafts();
      const lostRoom=(S.data?.chatChannels||[]).some(c=>c.restricted&&!(d.chatChannels||[]).some(n=>n.id===c.id));
      if(lostRoom){stopRecorder();S.upload?.controller?.abort();revokeURLs();if($('dialog').open)$('dialog').close();for(const v of ['chat','files','boards','ai'])dockBodies.get(v)?.replaceChildren();if(!(d.chatChannels||[]).some(c=>c.id===S.chatChannel)){S.chatChannel='general';S.chatDraft='';S.chatFiles=[]}notify(T("O acesso a uma sala foi alterado."))}
      if(force||reconnect||rosterChanged||S.lastRevision!==d.revision||lostRoom){S.data=d;prunePrivateMedia();if(pdfReaderGuard&&!pdfReaderGuard())closePdfReader(true);S.lastRevision=d.revision;S.pendingRender=true;cacheNativeSnapshot(d);updateChrome();if(lostRoom)render()}if(S.pendingRender&&!document.querySelector('dialog[open]')&&!S.rendering&&!dockDrag&&!dockPress&&!dockResize&&(!S.noteDirty||!noteAutoEnabled(S.space))&&!document.activeElement?.matches('.note-title,.note-body')&&!(document.activeElement?.closest('.dock-panel[data-view=ai]')&&document.activeElement?.tagName==='TEXTAREA')&&!(window.__dragCanvas)){let chatId=document.activeElement?.id,chatFocus=chatId==='chat-compose'||chatId?.startsWith('monitor-chat-'),room=chatFocus?document.activeElement.dataset.room:null,start=chatFocus?document.activeElement.selectionStart:0,end=chatFocus?document.activeElement.selectionEnd:0;S.pendingRender=false;render();if(chatFocus){let ta=$(chatId);if(ta&&(!room||ta.dataset.room===room)){ta.focus();ta.setSelectionRange(start,end)}}}
      syncState(true,T("Sincronizado"));
    }catch(e){const wasOnline=!S.offline;S.offline=true;syncState(false,T("PC desconectado"));if(e.status===401||e.status===403){try{window.MirandeskAndroid?.revokeSession?.()}catch{};logout(false);notify(T("Acesso revogado. Entre novamente."))}else if(wasOnline){if(S.data&&!S.noteDirty&&!document.querySelector('dialog[open]')&&!dockDrag&&!dockResize)render();notify(T("PC desconectado. Os dados já carregados permanecem disponíveis para consulta; alterações não são sincronizadas."))}else if(force)notify(T("Não foi possível conectar. Confira se o Orbis está aberto no computador e se ambos estão na mesma rede."))}finally{S.busy=false}
  }
  async function reload(){// avoid a poll already in flight swallowing a mutation refresh
    for(let i=0;S.busy&&i<100;i++)await new Promise(r=>setTimeout(r,30));
    await fetchState(true);
  }
  async function mutate(entity,item,op='upsert'){if(!canWrite())throw new Error(S.offline?T("PC desconectado; reconecte para salvar."):T("Este acesso é somente leitura."));const sp=S.space;let r=await request('mutate',{method:'POST',space:sp,body:{entity,op,item}});if(sp===S.space)await reload();if(entity==='task'||entity==='event')try{window.MirandeskAndroid?.refreshTasksWidget?.()}catch{}return r}
  function updateChrome(){let session=S.session;if(!session)return;refreshBrandChrome();let spaces=$('spaces');spaces.replaceChildren(...(session.spaces||[]).map(s=>{let o=el('option','',s.name);o.value=s.id;return o}));spaces.value=S.space;$('new-space').hidden=!owner();let profileButton=$('my-profile');if(profileButton){let me=session.profile||{};profileButton.replaceChildren(avatarNode(me),box('profile-chip-label',el('strong','',me.name?.trim()||T("Meu perfil")),el('small','',roleLabel(session.role))),el('span','dim','✎'));profileButton.title=T("Meu perfil")+': '+(me.name||'');profileButton.onclick=()=>profileDialog()}$('crumb-space').textContent=session.spaces?.find(s=>s.id===S.space)?.name||T("Espaço privado");$('crumb-view').textContent=titles[S.view];if(!dockDrag&&!dockPress)$('nav').replaceChildren(...views.filter(v=>viewAllowed(v[0])).map(v=>{let b=btn('',()=>navigate(v[0]),'nav-item'+(S.view===v[0]?' active':''));b.append(navigationIcon(v[0]),el('span','nav-label',v[2]));b.setAttribute('aria-label',v[2]);if(S.view===v[0])b.setAttribute('aria-current','page');b.dataset.view=v[0];if(leafViews(dock).includes(v[0])&&S.view!==v[0])b.classList.add('dock-open');if(v[0]==='ai')b.append(el('small','',S.aiMode==='off'?'OFF':'ON'));let grip=el('span','nav-grip','⠿');b.append(grip);b.title=v[2]+' · '+T("Clique para abrir · arraste para encaixar");dragSource(b,v[0],b);return b}));let st=S.storage||{};const b=$('storage-mini');b.setAttribute('aria-label',T("Armazenamento"));b.title=T("Armazenamento");b.replaceChildren(navigationIcon('storage','rail-footer-icon'),el('strong','',st.quotaBytes==null?T("Armazenamento do espaço"):T("Armazenamento")));if(st.quotaBytes!=null){let p=el('progress');p.max=1;p.value=Math.min(1,st.usedBytes/st.quotaBytes);b.append(p,el('small','',fmtSize(st.freeBytes)+T(" livres / ")+fmtSize(st.quotaBytes)))}else b.append(el('small','',fmtSize(st.usedBytes)+T(" em uso")));if(Number.isFinite(st.physicalFreeBytes))b.append(el('small','',fmtSize(st.physicalFreeBytes)+T(" livres no disco")));$('warning').hidden=!st.warning&&!st.physicalWarning;$('warning').textContent=st.physicalWarning?T("Atenção: ")+fmtSize(st.physicalFreeBytes)+T(" livres no disco do computador. Revise os arquivos armazenados."):st.warning?T("Atenção: menos de ")+fmtSize(st.warningBytes)+T(" disponíveis no limite alocado. Revise os maiores arquivos."):'';}
  async function login(token){S.token=token.trim();if(!S.token)return;try{await refreshSession();S.offline=false;if(S.session.role==='bridge')throw new Error(T("Use o código de acesso ao espaço, não ao assistente local."));await initNoteDrafts(S.token);S.space=S.session.spaces?.[0]?.id||'';const link=readWidgetLink();if(link&&S.session.spaces?.some(sp=>sp.id===link.space))S.space=link.space;restoreDock();$('gate').hidden=true;$('app').hidden=false;try{if(window.MirandeskAndroid){window.MirandeskAndroid.rememberSession(S.token);window.MirandeskAndroid.sessionReady(S.token)}else sessionStorage.setItem('orbis_session',S.token)}catch{};await fetchState(true);render();handleWidgetLink(link);if(S.session.profile&&!S.session.profile.name?.trim()&&!link)profileDialog(true);else {const setup=await firstOpenStorage().catch(()=>false);if(!setup&&!link&&(window.MirandeskAndroid||isHost()))maybeTour()}checkDesktopVersion().catch(()=>{});clearInterval(S.poll);let count=0;S.poll=setInterval(()=>{if(document.visibilityState!=='visible')return;fetchState();if(++count%10===0)refreshSession().catch(()=>{})},2000)}catch(e){S.token='';$('login-status').textContent=e.status===401||e.status===403?T("Acesso inválido. Confira ou refaça o pareamento."):T("Não foi possível conectar ao computador. Abra o Orbis no PC e confirme a rede Wi-Fi.");if(e.status===401||e.status===403){sessionStorage.removeItem('orbis_session');try{window.MirandeskAndroid?.revokeSession?.();window.MirandeskAndroid?.forgetSession(false)}catch{}}}}
  function readWidgetLink(){const q=new URLSearchParams(location.search),view=q.get('widget');if(!['tasks','calendar','chat'].includes(view))return null;return {view,space:q.get('space')||'',task:view==='tasks'?q.get('task')||'':'',create:view==='tasks'&&q.get('new')==='1'}}
  function handleWidgetLink(link){if(!link)return;const u=new URL(location.href);for(const k of ['widget','space','task','new'])u.searchParams.delete(k);history.replaceState(null,'',u.href);
    if(!S.space||(link.space&&link.space!==S.space)){notify(T("Este espaço não está disponível na sessão atual."));return}
    if(link.view==='calendar'){S.calendarDate=new Date();navigate('calendar');render();return}
    if(link.view==='chat'){navigate('chat');render();return}
    S.taskQuery='';S.taskFilter='open';navigate('tasks');render();
    if(link.task){const task=find('tasks',link.task);if(task&&!task.deletedAt)taskDialog(task);else notify(T("Esta tarefa não está mais disponível."))}
    else if(link.create){if(canWrite())taskDialog();else notify(T("Este acesso é somente leitura."))}
  }
  function logout(manual=true){if(manual&&localInstance.team){returnLocal();return}if(manual&&!confirm(noteDrafts.size?T("Existem rascunhos ainda não sincronizados. Encerrar a sessão e remover esses rascunhos do aparelho?"):T("Encerrar esta sessão?")))return;closePdfReader(true);clearNoteDrafts();resetChatMonitor();clearInterval(S.poll);S.token='';S.session=null;S.data=null;S.offline=false;managerReport=null;managerRequest=null;desktopRelease=null;desktopCheckFailed=false;$('desktop-version').hidden=true;S.space='';S.members=[];S.membersAt=0;dockBodies.clear();dock={view:'home'};S.view='home';S.lastRevision=-1;S.noteDirty=false;S.aiKey='';S.aiMode='off';S.aiDraft='';S.aiManual='';S.aiModel='';S.chatFiles=[];S.chatDraft='';S.chatChannel='general';S.aiContext={notes:new Set(),tasks:new Set(),files:new Set()};S.aiJob=null;S.upload?.controller?.abort();stopRecorder();revokeURLs();try{sessionStorage.removeItem('orbis_session');window.MirandeskAndroid?.forgetSession(manual)}catch{};$('app').hidden=true;$('gate').hidden=false;$('code').value='';$('page').replaceChildren()}
  function revokeURLs(){stopPrivateMedia();for(let v of S.urls.values())URL.revokeObjectURL(v);S.urls.clear();clearThumbs()}
  async function changeSpace(sp){if(!sp||sp===S.space)return;if(S.offline){$('spaces').value=S.space;notify(T("Reconecte ao computador para trocar de espaço."));return}if(S.noteDirty){scheduleNoteDrafts(0);dockBodies.delete('notes')}if(S.upload&&!confirm(T("Há um envio em andamento. Pausar e trocar de espaço?"))){$('spaces').value=S.space;return}closePdfReader(true);S.upload?.controller?.abort();stopRecorder();resetChatMonitor();S.space=sp;managerReport=null;managerRequest=null;S.members=[];S.membersAt=0;restoreDock();S.lastRevision=-1;S.data=null;refreshBrandChrome();S.noteDirty=false;S.noteId='';S.boardId='';S.fileFolder='';S.chatFiles=[];S.chatDraft='';S.chatChannel='general';S.aiDraft='';S.aiManual='';S.aiContext={notes:new Set(),tasks:new Set(),files:new Set()};S.aiJob=null;revokeURLs();$('sidebar').classList.remove('open');await reload();render()}
  // A bounded binary split tree: one live instance of each tool, independent ratios.
  let dock={view:'home'},dockDrag='',dockResize=false,dockBodies=new Map(),dockHighlight=null,dockPress=false;
  const dockMotionQuery=matchMedia('(prefers-reduced-motion: reduce)');
  let dockSettle=null;
  const MAX_PANELS=4;
  const leafViews=n=>!n?[]:n.view?[n.view]:[...leafViews(n.a),...leafViews(n.b)];
  const dockKey=()=> 'orbis_dock_v1:'+S.space;
  // Named presentation-only presets, local to the authenticated space. Existing
  // current-layout autosave is unchanged; no credential or note/chat data stored.
  function layoutPresetKey(){if(!S.token||!S.space)throw Error(T("Abra um espaço de trabalho primeiro."));return 'orbis_layout_presets_v1:'+draftHash(location.origin+'\0'+S.token+'\0'+S.space)}
  function readLayoutPresets(){const raw=localStorage.getItem(layoutPresetKey());if(!raw)return[];const list=JSON.parse(raw);if(!Array.isArray(list)||list.some(x=>!x||typeof x.id!=='string'||typeof x.name!=='string'||typeof x.focus!=='string'||typeof x.tree!=='object'))throw Error(T("Os perfis locais não puderam ser lidos. O arquivo de configuração não foi alterado."));return list}
  function writeLayoutPresets(list){try{localStorage.setItem(layoutPresetKey(),JSON.stringify(list))}catch{throw Error(T("Não há espaço local para gravar os perfis. Os perfis existentes foram mantidos."))}}
  function cleanLayoutTree(n,seen=new Set(),depth=0){if(!n||typeof n!=='object'||depth>3)throw Error(T("Layout inválido."));if(n.view){if(!viewAllowed(n.view)||seen.has(n.view)||seen.size>=MAX_PANELS)throw Error(T("Este perfil contém uma ferramenta que não está disponível nesta sessão."));seen.add(n.view);return {view:n.view}}
    if(!['x','y'].includes(n.axis)||!Number.isFinite(n.ratio)||n.ratio<.1||n.ratio>.9)throw Error(T("Proporção do layout inválida."));return {axis:n.axis,ratio:n.ratio,a:cleanLayoutTree(n.a,seen,depth+1),b:cleanLayoutTree(n.b,seen,depth+1)}}
  function restoreLayoutProfile(profile,scope){if(scope!==layoutPresetKey())throw Error(T("Espaço alterado."));const tree=cleanLayoutTree(profile.tree);if(dockDrag||dockResize||S.upload||recording){notify(T("Conclua ou pause o trabalho em andamento antes de trocar o layout."));return}if(S.noteDirty)scheduleNoteDrafts(0);S.noteDirty=false;dockBodies.clear();dock=tree;const leaves=leafViews(tree);S.view=leaves.includes(profile.focus)?profile.focus:leaves[0];saveDock();if($('dialog').open)$('dialog').close();$('sidebar').classList.remove('open');updateChrome();render();notify(T("Perfil restaurado: ")+profile.name)}
  function refreshLayoutPresetMenu(){if(!S.space||!S.token)return;const menu=$('layout-presets');let placeholder=el('option','',T("▦ Perfis de tela"));placeholder.value='';placeholder.disabled=true;placeholder.hidden=true;menu.replaceChildren(placeholder);const create=el('option','',T("Novo Perfil"));create.value='new';menu.append(create);for(const p of readLayoutPresets()){const option=el('option','',p.name);option.value='profile:'+p.id;menu.append(option)}const manage=el('option','',T("Gerenciar perfis…"));manage.value='manage';menu.append(manage);menu.value=''}
  function layoutPresetMenuChanged(e){const value=e.currentTarget.value;e.currentTarget.value='';if(value==='new'){editLayoutPreset();return}if(value==='manage'){layoutPresetDialog();return}if(value.startsWith('profile:')){const p=readLayoutPresets().find(r=>r.id===value.slice(8));if(!p)throw Error(T("Perfil não encontrado."));restoreLayoutProfile(p,layoutPresetKey())}}
  function layoutPresetDialog(){
    if(!S.space||!S.token){notify(T("Abra um espaço para configurar perfis de tela."));return}
    const scope=layoutPresetKey(),list=readLayoutPresets(),same=()=>scope===layoutPresetKey();
    const cards=list.map(profile=>{let tree=null;try{tree=cleanLayoutTree(profile.tree)}catch{}const available=!!tree,views=available?leafViews(tree).map(v=>titles[v]||T("Ferramenta")).join(' · '):'';
      const restore=btn(T("Restaurar"),guarded(()=>{if(!same())throw Error(T("Espaço alterado."));const tree=cleanLayoutTree(profile.tree);
        if(dockDrag||dockResize||S.upload||recording){notify(T("Conclua ou pause o trabalho em andamento antes de trocar o layout."));return}
        if(S.noteDirty)scheduleNoteDrafts(0);S.noteDirty=false;dockBodies.clear();dock=tree;const leaves=leafViews(tree);S.view=leaves.includes(profile.focus)?profile.focus:leaves[0];saveDock();$('dialog').close();$('sidebar').classList.remove('open');updateChrome();render();notify(T("Perfil restaurado: ")+profile.name)
      }),'primary');restore.disabled=!available;
      return box('card layout-preset-card',el('h3','',profile.name),el('p','muted tiny',available?views:T("Algumas ferramentas não estão disponíveis nesta sessão.")),box('actions',restore,btn(T("Renomear"),()=>editLayoutPreset(profile),'outlined'),btn(T("Excluir"),guarded(()=>{if(!same())throw Error(T("Espaço alterado."));if(confirm(T("Excluir o perfil de tela “")+profile.name+T("”? A disposição atual e os dados do projeto serão mantidos."))){writeLayoutPresets(readLayoutPresets().filter(x=>x.id!==profile.id));layoutPresetDialog()}}),'danger')))
    });
    dialog(T("Perfis de tela"),[el('p','notice',T("Salve e recupere disposições com nomes próprios neste espaço e aparelho. Os registros do projeto e os rascunhos não fazem parte de um perfil.")),btn(T("＋ Salvar layout atual"),()=>editLayoutPreset(),'primary'),...(cards.length?cards:[empty(T("Nenhum perfil salvo."),T("Organize seus painéis e salve sua primeira disposição."))])],null,{kicker:T("WORKSPACE / DISPOSIÇÕES")})
  }
  function editLayoutPreset(profile=null){
    const scope=layoutPresetKey(),name=input('text',profile?.name||'',T("Ex.: Planejamento semanal"));name.required=true;name.maxLength=80;name.autofocus=true;
    dialog(profile?T("Renomear perfil"):T("Salvar layout atual"),[field(T("Nome do perfil"),name)],()=>{if(scope!==layoutPresetKey())throw Error(T("Espaço alterado."));const value=name.value.trim();if(!value)throw Error(T("Escreva um nome para o perfil."));const list=readLayoutPresets();if(list.some(x=>x.id!==profile?.id&&x.name.toLocaleLowerCase()===value.toLocaleLowerCase()))throw Error(T("Já existe um perfil com este nome."));
      if(profile){const target=list.find(x=>x.id===profile.id);if(!target)throw Error(T("O perfil foi removido."));target.name=value}
      else list.push({id:normalId(),name:value,tree:cleanLayoutTree(dock),focus:S.view});
      writeLayoutPresets(list);notify(T("Perfil de tela salvo."));layoutPresetDialog();return false
    },{submit:T("Salvar perfil")})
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
  const ROOT_DOCK='@workspace';
  function dockTool(v,target,side){cancelDockSettle();if(!(viewAllowed(v))||!['left','right','top','bottom','center'].includes(side))return;const leaves=leafViews(dock),existing=leaves.includes(v),root=target===ROOT_DOCK;
    if(root){if(side==='center'||existing&&leaves.length===1)return;if(!existing&&leaves.length>=MAX_PANELS){notify(T("Máximo de quatro painéis. Feche um para abrir outro."));return}const base=existing?removeLeaf(dock,v):dock;if(!base)return;const axis=['left','right'].includes(side)?'x':'y',first=['left','top'].includes(side);dock={axis,ratio:.5,a:first?{view:v}:base,b:first?base:{view:v}}}
    else {if(!leaves.includes(target)||v===target)return;if(side==='center'){if(existing){focusPanel(v,true);return}if(!discardNoteIfNeeded(target))return;dock=replaceLeaf(dock,target,{view:v})}
      else {if(!existing&&leaves.length>=MAX_PANELS){notify(T("Máximo de quatro painéis. Feche um para abrir outro."));return}if(existing)dock=removeLeaf(dock,v);let axis=['left','right'].includes(side)?'x':'y',first=['left','top'].includes(side),a={view:first?v:target},b={view:first?target:v};dock=replaceLeaf(dock,target,{axis,ratio:.5,a,b})}}
    S.view=v;saveDock();$('sidebar').classList.remove('open');updateChrome();const epoch=S.viewEpoch;render();if(S.viewEpoch!==epoch)settleDockedPanel(v,side)}
  function resetDock(){if(leafViews(dock).length===1)return;if(S.view!=='notes'&&!discardNoteIfNeeded('notes'))return;dock={view:S.view};saveDock();updateChrome();render()}
  function dockPicker(target){let other=views.filter(v=>v[0]!==target&&viewAllowed(v[0])),tool=select(other.map(v=>[v[0],v[2]+(leafViews(dock).includes(v[0])?T(" (aberto)"):'')]));
    let side=select([['right',T("À direita do painel")],['left',T("À esquerda do painel")],['top',T("Acima do painel")],['bottom',T("Abaixo do painel")],['root-right',T("À direita do quadro inteiro")],['root-left',T("À esquerda do quadro inteiro")],['root-top',T("Acima do quadro inteiro")],['root-bottom',T("Abaixo do quadro inteiro")]],'right');tool.setAttribute('aria-label',T("Ferramenta"));side.setAttribute('aria-label',T("Posição"));
    dialog(T("Encaixar painel"),[field(T("Ferramenta"),tool),field(T("Posição"),side),el('p','muted tiny',T("Arraste até uma borda interna para dividir o painel, ou até a borda externa do quadro para encaixar em toda a área. Máximo de quatro painéis."))],()=>{const value=side.value;dockTool(tool.value,value.startsWith('root-')?ROOT_DOCK:target,value.startsWith('root-')?value.slice(5):value)},{submit:T("Encaixar")})}
  const DOCK_MIME='application/x-orbis-panel';
  function dockMotionEnabled(){return !dockMotionQuery.matches&&typeof Element.prototype.animate==='function'}
  function cancelDockSettle(){if(!dockSettle)return;const current=dockSettle;dockSettle=null;current.animation.cancel();current.panel.style.removeProperty('will-change')}
  function settleDockedPanel(view,side){
    if(!dockMotionEnabled())return;cancelDockSettle();const panel=document.querySelector('.dock-panel[data-view="'+view+'"]');if(!panel)return;
    // Only the presentation transforms briefly. The tree and panel dimensions were
    // already committed, so no animation timer delays the actual docking operation.
    panel.classList.remove('motion-enter');panel.style.willChange='transform';
    const origin=({left:'left center',right:'right center',top:'center top',bottom:'center bottom',center:'center'})[side]||'center';
    const horizontal=side==='left'||side==='right',first=horizontal?'scale(.982,.995)':'scale(.995,.982)',overshoot=horizontal?'scale(1.005,.997)':'scale(.997,1.005)';
    const animation=panel.animate([{transform:first,transformOrigin:origin,offset:0,easing:'cubic-bezier(.16,.82,.3,1)'},{transform:overshoot,transformOrigin:origin,offset:.48,easing:'ease-out'},{transform:'scale(.999,1.001)',transformOrigin:origin,offset:.77,easing:'ease-out'},{transform:'scale(1)',transformOrigin:origin,offset:1}],{duration:205,fill:'none'});
    const current={panel,animation};dockSettle=current;
    animation.onfinish=()=>{if(dockSettle===current){dockSettle=null;panel.style.removeProperty('will-change')}};
  }
  function dropHintRect(hit){
    const root=$('page').getBoundingClientRect(),r=hit.root?hit.rect:hit.panel.getBoundingClientRect(),side=hit.side,wide=side==='left'||side==='right',tall=side==='top'||side==='bottom';
    const w=wide?r.width/2:r.width,h=tall?r.height/2:r.height,x=r.left+(side==='right'?r.width/2:0),y=r.top+(side==='bottom'?r.height/2:0);
    // Clamp cosmetic overlay to the visible workspace, as the old nested overlay
    // was clipped by its containing panel. Hit testing still sees actual geometry.
    const left=Math.max(x,root.left,0),top=Math.max(y,root.top,0),right=Math.min(x+w,root.right,innerWidth),bottom=Math.min(y+h,root.bottom,innerHeight);
    return {x:left,y:top,w:Math.max(0,right-left),h:Math.max(0,bottom-top)}
  }
  function dropHintLabel(hit){return hit.side==='center'?T("Abrir aqui"):({left:T("Encaixar à esquerda"),right:T("Encaixar à direita"),top:T("Encaixar acima"),bottom:T("Encaixar abaixo")})[hit.side]}
  function clearDockHighlight(immediate=false){
    const h=dockHighlight;if(!h||h.hiding&&!immediate)return;h.hiding=true;h.key='';
    if(immediate||!dockMotionEnabled()){h.animations.forEach(a=>a.cancel());h.node.remove();dockHighlight=null;return}
    // Freeze the composited rectangle and current opacity before cancelling its
    // tween: leaving a target halfway through a tween never snaps or flashes.
    const opacity=Number(getComputedStyle(h.node).opacity),r=h.surface.getBoundingClientRect(),l=h.label.getBoundingClientRect();
    h.animations.forEach(a=>a.cancel());h.animations=[];
    Object.assign(h.surface.style,{left:r.left+'px',top:r.top+'px',width:r.width+'px',height:r.height+'px'});
    Object.assign(h.label.style,{left:(l.left+l.width/2)+'px',top:(l.top+l.height/2)+'px'});
    h.node.style.opacity=String(opacity);const a=h.node.animate([{opacity},{opacity:0}],{duration:85,easing:'ease-out',fill:'forwards'});h.animations.push(a);
    a.onfinish=()=>{if(dockHighlight===h&&h.hiding){h.node.remove();dockHighlight=null}};
  }
  function stopDockDrag(commit=false){clearDockHighlight(commit);dockDrag='';document.documentElement.classList.remove('docking')}
  function startDockDrag(v){clearDockHighlight(true);cancelDockSettle();dockDrag=v;document.documentElement.classList.add('docking')}
  dockMotionQuery.addEventListener?.('change',()=>{cancelDockSettle();if(dockMotionQuery.matches){if(dockHighlight?.hiding)clearDockHighlight(true);else if(dockHighlight){dockHighlight.animations.forEach(a=>a.cancel());dockHighlight.animations=[]}}});
  // Immediate pointer/keyboard interaction cancels settle, keeping a rapid second
  // drag, keyboard resize or click aligned to final panel geometry.
  document.addEventListener('pointerdown',cancelDockSettle,true);
  document.addEventListener('keydown',e=>{cancelDockSettle();if(e.key==='Escape'&&dockDrag)stopDockDrag(true)},true);
  window.addEventListener('blur',()=>{if(dockDrag)stopDockDrag(true)});
  document.addEventListener('visibilitychange',()=>{if(document.hidden){stopDockDrag(true);cancelDockSettle()}});
  function dragSource(n,v,touchGrip=n){n.draggable=true;n.addEventListener('dragstart',e=>{startDockDrag(v);e.dataTransfer.setData(DOCK_MIME,v);e.dataTransfer.effectAllowed='move'});n.addEventListener('dragend',()=>stopDockDrag());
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
        if(dockDrag!==v)return; // Escape, blur or visibility cancellation remains final for this gesture.
        const hit=dockHit(ev.clientX,ev.clientY,true);target=hit?.target||null;side=hit?.side||null;if(hit&&canDock(v,target,side))highlightDockHit(hit);else clearDockHighlight()
      }
      function finish(ev){if(ev.pointerId!==tid)return;clearTimeout(timer);dockPress=false;touchGrip.removeEventListener('pointermove',move);touchGrip.removeEventListener('pointerup',finish);touchGrip.removeEventListener('pointercancel',finish);touchGrip.removeEventListener('lostpointercapture',finish);
        if(kind){ev.preventDefault();swallow=Date.now()+500}if(kind==='dock'){const hit=ev.type==='pointerup'?dockHit(ev.clientX,ev.clientY,true):null;const allowed=dockDrag===v&&hit&&canDock(v,hit.target,hit.side);stopDockDrag(!!allowed);if(allowed)dockTool(v,hit.target,hit.side)}}
      touchGrip.addEventListener('pointermove',move);touchGrip.addEventListener('pointerup',finish);touchGrip.addEventListener('pointercancel',finish);touchGrip.addEventListener('lostpointercapture',finish)
    })
  }
  function dropSide(p,x,y){let r=p.getBoundingClientRect(),nx=(x-r.left)/r.width,ny=(y-r.top)/r.height;const portrait=matchMedia('(max-width:999px) and (orientation:portrait)').matches;const edgeX=portrait?Math.min(.4,Math.max(.28,30/Math.max(1,r.width))):.28,edgeY=.28;let ds=[['left',nx/edgeX],['right',(1-nx)/edgeX],['top',ny/edgeY],['bottom',(1-ny)/edgeY]].sort((a,b)=>a[1]-b[1]);return ds[0][1]<1?ds[0][0]:'center'}
  function canDock(v,target,side){if(!(viewAllowed(v))||!target||!['left','right','top','bottom','center'].includes(side))return false;const leaves=leafViews(dock),existing=leaves.includes(v);if(target===ROOT_DOCK)return side!=='center'&&!(existing&&leaves.length===1)&&(existing||leaves.length<MAX_PANELS);return leaves.includes(target)&&v!==target&&(side==='center'||existing||leaves.length<MAX_PANELS)}
  function dockHit(x,y,touch=false){const root=$('page');if(!root||!root.querySelector('.dock-panel'))return null;const r=root.getBoundingClientRect();if(x<r.left||x>r.right||y<r.top||y>r.bottom)return null;
    // Reserve a distinct, narrow perimeter of the visible dock for the complete tree.
    // An inner panel's edge remains a local split; never turn a nominal drop outside
    // the dock/over a different application into a workspace action.
    const bandX=Math.min(r.width*.16,touch?Math.max(27,Math.min(44,r.width*.045)):Math.max(16,Math.min(36,r.width*.04))),bandY=Math.min(r.height*.16,touch?Math.max(27,Math.min(44,r.height*.045)):Math.max(16,Math.min(36,r.height*.04)));const edges=[['left',(x-r.left)/Math.max(1,bandX)],['right',(r.right-x)/Math.max(1,bandX)],['top',(y-r.top)/Math.max(1,bandY)],['bottom',(r.bottom-y)/Math.max(1,bandY)]].sort((a,b)=>a[1]-b[1]);if(edges[0][1]<=1)return {target:ROOT_DOCK,side:edges[0][0],root:true,rect:r};
    const p=document.elementFromPoint(x,y)?.closest('.dock-panel');return p&&root.contains(p)?{target:p.dataset.view,side:dropSide(p,x,y),panel:p}:null
  }
  function highlightDockHit(hit){
    const rect=dropHintRect(hit);if(rect.w<2||rect.h<2){clearDockHighlight();return}
    const key=hit.target+':'+hit.side;let h=dockHighlight;
    if(h&&!h.hiding&&h.key===key&&['x','y','w','h'].every(k=>Math.abs(h.rect[k]-rect[k])<.5))return;
    let prev=null,priorOpacity=0,priorCenter=null;
    if(h){
      prev=h.surface.getBoundingClientRect();priorCenter=h.label.getBoundingClientRect();priorOpacity=Number(getComputedStyle(h.node).opacity);
      h.animations.forEach(a=>a.cancel());h.animations=[];h.hiding=false;
    }else{
      const node=box('dock-motion-overlay'),surface=box('dock-motion-surface'),label=box('dock-motion-label');
      node.setAttribute('aria-hidden','true');node.append(surface,label);document.body.append(node);
      h={node,surface,label,animations:[],hiding:false,key:'',rect:null};dockHighlight=h;
    }
    const changed=h.key!==key||h.node.dataset.scope!==(hit.root?'workspace':'panel');h.key=key;h.rect=rect;
    h.node.dataset.side=hit.side;h.node.dataset.target=hit.target;h.node.dataset.scope=hit.root?'workspace':'panel';
    if(changed){h.label.replaceChildren(hit.root?box('dock-root-label',el('strong','',T("Quadro inteiro")),el('span','',dropHintLabel(hit))):el('span','dock-panel-label',dropHintLabel(hit)))}
    const {x,y,w,height}= {x:rect.x,y:rect.y,w:rect.w,height:rect.h};Object.assign(h.surface.style,{left:x+'px',top:y+'px',width:w+'px',height:height+'px'});
    Object.assign(h.label.style,{left:(x+w/2)+'px',top:(y+height/2)+'px',maxWidth:Math.max(1,w-12)+'px'});h.node.style.opacity='1';
    if(!dockMotionEnabled())return;
    // One rectangle, one label. On retarget, start from the currently visible
    // composited position rather than a stale prior target; no per-move writes
    // or restarting an animation when the destination is unchanged.
    if(prev&&prev.width>0&&prev.height>0){
      const transform='translate3d('+(prev.left-x)+'px,'+(prev.top-y)+'px,0) scale('+prev.width/w+','+prev.height/height+')';
      h.animations.push(h.surface.animate([{transform},{transform:'none'}],{duration:115,easing:'cubic-bezier(.2,.8,.2,1)'}));
      if(priorCenter){const dx=priorCenter.left+priorCenter.width/2-(x+w/2),dy=priorCenter.top+priorCenter.height/2-(y+height/2);h.animations.push(h.label.animate([{transform:'translate(-50%,-50%) translate3d('+dx+'px,'+dy+'px,0)'},{transform:'translate(-50%,-50%)'}],{duration:115,easing:'cubic-bezier(.2,.8,.2,1)'}))}
    }else{
      h.animations.push(h.surface.animate([{transform:'scale(.985)'},{transform:'none'}],{duration:100,easing:'ease-out'}));
    }
    if(priorOpacity<.999)h.animations.push(h.node.animate([{opacity:priorOpacity},{opacity:1}],{duration:90,easing:'ease-out'}));
  }
  const dockRoot=$('page');dockRoot.addEventListener('scroll',()=>{if(dockDrag)clearDockHighlight(true)},{passive:true});dockRoot.addEventListener('dragover',e=>{if(!dockDrag||!e.dataTransfer?.types.includes(DOCK_MIME))return;e.stopPropagation();const hit=dockHit(e.clientX,e.clientY);if(!hit||!canDock(dockDrag,hit.target,hit.side)){clearDockHighlight();return}e.preventDefault();e.dataTransfer.dropEffect='move';highlightDockHit(hit)},true);
  dockRoot.addEventListener('dragleave',e=>{if(!dockDrag||dockRoot.contains(e.relatedTarget))return;const r=dockRoot.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)clearDockHighlight()},true);
  dockRoot.addEventListener('drop',e=>{if(!dockDrag||!e.dataTransfer?.types.includes(DOCK_MIME))return;e.preventDefault();e.stopPropagation();const source=dockDrag,hit=dockHit(e.clientX,e.clientY);const allowed=hit&&canDock(source,hit.target,hit.side);stopDockDrag(!!allowed);if(allowed)dockTool(source,hit.target,hit.side)},true);
  document.addEventListener('dragover',e=>{if(dockDrag&&!dockRoot.contains(e.target))clearDockHighlight()},true);
  const motionCard=(node,key)=>{node.dataset.motionKey=key;return node};
  let previousMotionSpace='';
  const portraitDockHeight=n=>n.view?240:n.axis==='y'?portraitDockHeight(n.a)+32+portraitDockHeight(n.b):Math.max(portraitDockHeight(n.a),portraitDockHeight(n.b));
  function renderDockNode(n,epoch){if(n.view){let v=n.view,p=box('dock-panel'+(v===S.view?' focused':''));p.dataset.view=v;
      let grip=el('span','dock-grip','⠿');grip.title=T("Arrastar painel");let handle=box('dock-title',grip,el('span','',titles[v]));dragSource(handle,v,handle);
      let add=btn('＋',()=>dockPicker(v),'dock-control',T("Encaixar outra ferramenta"));let close=btn('×',()=>closePanel(v),'dock-control',T("Fechar painel ")+titles[v]);close.hidden=leafViews(dock).length===1;
      let header=box('dock-header',handle,box('top-spacer'),add,close),body=dockBodies.get(v)||box('page dock-body');body.dataset.view=v;
      let preserve=v==='notes'&&dockBodies.has(v)&&(S.noteDirty||body.contains(document.activeElement)&&document.activeElement?.matches('.note-title,.note-body'));
      if(!preserve){let top=body.scrollTop,left=body.scrollLeft;let innerScroll=[...body.querySelectorAll('.timeline-scroll,.kanban,.messages')].map(x=>[x.scrollLeft,x.scrollTop]);body.onkeydown=null;body.ondragover=null;body.ondrop=null;body.replaceChildren();try{const fn={home:renderHome,notes:renderNotes,tasks:renderTasks,kanban:renderKanban,calendar:renderCalendar,timeline:renderTimeline,chat:renderChat,files:renderFiles,graph:renderGraph,boards:renderBoards,ai:renderAI,team:renderTeam,manager:renderManager}[v];fn(body,epoch)}catch(e){console.error(e);body.append(empty(T("Não foi possível exibir esta tela."),e.message,btn(T("Atualizar"),guarded(reload),'outlined')))}requestAnimationFrame(()=>{body.scrollTop=top;body.scrollLeft=left;[...body.querySelectorAll('.timeline-scroll,.kanban,.messages')].forEach((x,i)=>{if(innerScroll[i]&& !x.classList.contains('messages'))[x.scrollLeft,x.scrollTop]=innerScroll[i]})})}
      dockBodies.set(v,body);p.append(header,body);p.addEventListener('pointerdown',()=>focusPanel(v));p.addEventListener('focusin',()=>focusPanel(v));return p}
    let branch=box('dock-branch dock-'+n.axis),a=renderDockNode(n.a,epoch),b=renderDockNode(n.b,epoch),sep=box('dock-divider');sep.tabIndex=0;sep.setAttribute('role','separator');sep.setAttribute('aria-label',T("Redimensionar painéis"));sep.title=T("Arraste para redimensionar");branch.style.setProperty('--dock-stack-min',portraitDockHeight(n)+'px');
    const axis=()=>getComputedStyle(branch).getPropertyValue('--dock-visual-axis').trim()==='y'?'y':n.axis;
    const updateAxis=()=>sep.setAttribute('aria-orientation',axis()==='x'?'vertical':'horizontal');const apply=()=>{branch.style.setProperty('--dock-ratio',(n.ratio*100)+'%');sep.setAttribute('aria-valuenow',String(Math.round(n.ratio*100)));updateAxis()};sep.setAttribute('aria-valuemin','10');sep.setAttribute('aria-valuemax','90');apply();
    let start=null;function bounded(value,ax,len){const compact=matchMedia('(max-width:999px) and (orientation:portrait)').matches;const panelMin=ax==='x'&&compact?Math.min(76,Math.max(42,(len-28)*.25))+14:ax==='x'?140:110;const min=Math.min(.45,Math.max(.1,panelMin/Math.max(1,len)));return Math.max(min,Math.min(1-min,value))}
    function resize(ev){if(!start||ev.pointerId!==start.id)return;if(ev.cancelable)ev.preventDefault();const pos=start.axis==='x'?ev.clientX:ev.clientY;n.ratio=bounded(start.ratio+(pos-start.pos)/start.len,start.axis,start.len);apply()}
    function finish(ev){if(!start||(ev.pointerId!==undefined&&ev.pointerId!==start.id))return;const original=start;start=null;if(ev.type==='pointercancel'||ev.type==='blur'){n.ratio=original.ratio;apply()}dockResize=false;sep.classList.remove('resizing');document.documentElement.classList.remove('dock-resizing');window.removeEventListener('pointermove',resize,true);window.removeEventListener('pointerup',finish,true);window.removeEventListener('pointercancel',finish,true);window.removeEventListener('blur',finish);sep.removeEventListener('lostpointercapture',finish);try{if(sep.hasPointerCapture(original.id))sep.releasePointerCapture(original.id)}catch{}saveDock()}
    sep.onpointerdown=e=>{if(start||dockResize||dockDrag||dockPress||e.isPrimary===false||(e.pointerType!=='touch'&&e.button!==0))return;const ax=axis(),r=branch.getBoundingClientRect(),len=ax==='x'?r.width:r.height;if(!Number.isFinite(len)||len<1)return;e.preventDefault();e.stopPropagation();start={id:e.pointerId,ratio:n.ratio,axis:ax,len,pos:ax==='x'?e.clientX:e.clientY};dockResize=true;sep.classList.add('resizing');document.documentElement.classList.add('dock-resizing');window.addEventListener('pointermove',resize,{capture:true,passive:false});window.addEventListener('pointerup',finish,true);window.addEventListener('pointercancel',finish,true);window.addEventListener('blur',finish);sep.addEventListener('lostpointercapture',finish);try{sep.setPointerCapture(e.pointerId)}catch{}};
    sep.onkeydown=e=>{const ax=axis(),r=branch.getBoundingClientRect(),len=ax==='x'?r.width:r.height,delta=(ax==='x'?['ArrowLeft','ArrowRight']:['ArrowUp','ArrowDown']).indexOf(e.key);if(delta<0&&e.key!=='Home'&&e.key!=='End')return;e.preventDefault();n.ratio=bounded(e.key==='Home'?0:e.key==='End'?1:n.ratio+(delta===0?-.05:.05),ax,len);apply();saveDock()};sep.ondblclick=()=>{n.ratio=.5;apply();saveDock()};branch.append(a,sep,b);requestAnimationFrame(()=>{if(sep.isConnected)updateAxis()});return branch}
  function updateDockOrientations(){document.querySelectorAll('.dock-branch > .dock-divider').forEach(sep=>{const branch=sep.parentElement,ax=getComputedStyle(branch).getPropertyValue('--dock-visual-axis').trim()==='y'||branch.classList.contains('dock-y')?'y':'x';sep.setAttribute('aria-orientation',ax==='x'?'vertical':'horizontal')})}
  window.addEventListener('resize',()=>{if(!dockResize)updateDockOrientations();cancelDockSettle();if(dockDrag)clearDockHighlight(true)},{passive:true});;
  function heading(title,desc,kicker,actions=[]){return box('headline',box('',el('div','eyebrow',kicker),el('h1','',title),el('p','',desc)),box('actions',...actions))}
  function subTabs(tabs,selected,fn){return box('subtabs',...tabs.map(t=>btn(t[1],()=>fn(t[0]),t[0]===selected?'active':'')))}
  function dialog(title,fields,save,opts={}){let d=$('dialog');if(pdfReaderCleanup&&!opts.pdfReader)closePdfReader();if(mediaViewer&&!opts.mediaReader)closeMediaViewer();d.classList.toggle('media-dialog',!!opts.mediaReader);d.classList.remove('media-expanded');d.classList.toggle('pdf-dialog',!!opts.pdfReader);d.classList.toggle('settings-dialog',!!opts.settings);$('dialog-title').textContent=title;$('dialog-kicker').textContent=opts.kicker||T("ORBIS / EDITAR");$('dialog-body').replaceChildren(...fields);$('dialog-status').textContent='';$('dialog-submit').textContent=opts.submit||T("Salvar");$('dialog-submit').hidden=!save;$('dialog-cancel').hidden=false;$('dialog-cancel').textContent=save?T("Cancelar"):T("Fechar");$('dialog-form').onsubmit=async e=>{e.preventDefault();if(!save){d.close();return}$('dialog-submit').disabled=true;try{let keep=await save();if(keep!==false)d.close()}catch(err){$('dialog-status').textContent=err.message||T("Falha ao salvar.")}finally{$('dialog-submit').disabled=false}};if(d.open)d.close();d.showModal();d.querySelector('[autofocus]')?.focus()}
  $('dialog-close').onclick=$('dialog-cancel').onclick=()=>{const d=$('dialog');if(d.classList.contains('media-dialog')){closeMediaViewer();if(activeInlineAudio?.root.closest('#dialog'))stopInlineAudio()}d.close()};
  function render(){if(!owner()&&leafViews(dock).includes('manager')){dock=removeLeaf(dock,'manager')||{view:'home'};S.view=leafViews(dock)[0];dockBodies.delete('manager')}if(!$('app')||$('app').hidden||dockDrag||dockPress||dockResize)return;if(recording&&!recording.released){if(leafViews(dock).includes('chat')){S.pendingRender=true;return}stopRecorder()}cancelDockSettle();S.rendering=true;S.pendingRender=false;let p=$('page');const epoch=++S.viewEpoch;
    try{p.className='dock-root';if(!S.space){p.replaceChildren(box('page',heading(T("Seu espaço de trabalho."),T("Crie um espaço para começar."),'ORBIS'),empty(T("Nenhum espaço"),T("Use espaços independentes para projetos e trabalho."),owner()?btn(T("＋ Criar espaço"),newSpace,'primary'):null)));return}
      if(!S.data){p.replaceChildren(box('page',empty(T("Sincronizando…"),T("Aguarde um instante."))));return}
      for(let v of dockBodies.keys())if(!leafViews(dock).includes(v))dockBodies.delete(v);
      const oldPanels=new Map();if(previousMotionSpace===S.space)for(const panel of p.querySelectorAll('.dock-panel'))oldPanels.set(panel.dataset.view,new Set([...panel.querySelectorAll('[data-motion-key]')].map(n=>n.dataset.motionKey)));
      let node=renderDockNode(dock,epoch);p.replaceChildren(node);prunePrivateMedia(true);previousMotionSpace=S.space;
      for(const panel of p.querySelectorAll('.dock-panel')){const old=oldPanels.get(panel.dataset.view);if(!old){panel.classList.add('motion-enter');continue}for(const card of panel.querySelectorAll('[data-motion-key]'))if(!old.has(card.dataset.motionKey))card.classList.add('motion-enter')}p.classList.toggle('multi',leafViews(dock).length>1);$('dock-reset').hidden=leafViews(dock).length===1;
      $('crumb-view').textContent=titles[S.view];updateChrome()
    }finally{S.rendering=false}}
  $('dock-reset').onclick=resetDock;$('layout-presets').onpointerdown=guarded(refreshLayoutPresetMenu);$('layout-presets').onfocus=guarded(refreshLayoutPresetMenu);$('layout-presets').onchange=guarded(layoutPresetMenuChanged);
  function newSpace(team=false){let name=input('text','',team===true?T("Ex.: Equipe de produção"):T("Ex.: Meu projeto"));name.required=true;let kind=select([['personal',T("Pessoal")],['work',T("Trabalho")],['project',T("Projeto")],['team',T("Equipe compartilhada")]],team===true?'team':'project');kind.setAttribute('aria-label',T("Tipo de espaço"));dialog(team===true?T("Criar equipe"):T("Novo espaço"),[field(T("Nome"),name),field(T("Tipo"),kind),el('p','notice tiny',T("Cada espaço tem seus próprios registros e arquivos. Códigos de acesso podem ser limitados a um espaço."))],async()=>{const r=await request('space_create',{method:'POST',space:'',body:{name:name.value.trim(),kind:kind.value}});await refreshSession();if(r.space?.id)await changeSpace(r.space.id);else await reload();if(team===true)navigate('team');notify(team===true?T("Equipe criada. Convide os membros na aba Equipes."):T("Espaço criado."))})}
  const sidebarCollapseKey='orbis-public.sidebar.collapsed.v1';
  let sidebarCollapsed=null,lastSidebarOverlay=null;
  try{const saved=localStorage.getItem(sidebarCollapseKey);if(saved==='0'||saved==='1')sidebarCollapsed=saved==='1'}catch{}
  const sidebarIsOverlay=()=>getComputedStyle($('app')).getPropertyValue('--orbis-sidebar-overlay').trim()==='1';
  function syncModuleSidebar(){
    const overlay=sidebarIsOverlay(),sidebar=$('sidebar'),menu=$('menu');
    if(lastSidebarOverlay!==overlay){lastSidebarOverlay=overlay;sidebar.classList.toggle('open',overlay&&sidebarCollapsed===false)}
    const collapsed=overlay?!sidebar.classList.contains('open'):sidebarCollapsed===true;
    $('app').classList.toggle('sidebar-collapsed',collapsed);
    menu.setAttribute('aria-expanded',String(!collapsed));menu.setAttribute('aria-label',collapsed?T("Mostrar navegação"):T("Recolher navegação"));
    menu.title=menu.getAttribute('aria-label');menu.replaceChildren(navigationIcon(collapsed?'expand':'collapse','rail-toggle-icon'));
  }
  function toggleModuleSidebar(){
    if(dockDrag||dockResize||dockPress)return;
    if(sidebarIsOverlay()){const open=!$('sidebar').classList.contains('open');$('sidebar').classList.toggle('open',open);sidebarCollapsed=!open}
    else sidebarCollapsed=sidebarCollapsed!==true;
    try{localStorage.setItem(sidebarCollapseKey,sidebarCollapsed?'1':'0')}catch{}
    syncModuleSidebar();updateDockOrientations();
  }
  function decorateRailFooter(){
    for(const [id,icon] of [['sidebar-update','update'],['settings','settings'],['logout','logout']]){
      const b=$(id);if(!b)continue;const title=b.getAttribute('aria-label')||b.textContent.trim().replace(/[⚙↗↻]/g,'').trim();b.setAttribute('aria-label',title);b.title=title;
      b.replaceChildren(navigationIcon(icon,'rail-footer-icon'),el('span','rail-label',title));
    }
  }
  $('menu').setAttribute('aria-controls','sidebar');
  if(!$('android-drawer-close')){const c=btn('',()=>toggleModuleSidebar(),'icon android-drawer-close',T("Recolher navegação"));c.id='android-drawer-close';c.append(navigationIcon('collapse','rail-toggle-icon'));$('workspace-brand-sidebar').append(c)}

  new MutationObserver(syncModuleSidebar).observe($('sidebar'),{attributes:true,attributeFilter:['class']});
  window.addEventListener('resize',syncModuleSidebar,{passive:true});
  window.addEventListener('load',syncModuleSidebar);
  document.addEventListener('load',e=>{if(e.target?.id==='orbis-android-layout')syncModuleSidebar()},true);
  syncModuleSidebar();
  $('new-space').onclick=newSpace;$('spaces').onchange=e=>guarded(changeSpace)(e.target.value);$('menu').onclick=toggleModuleSidebar;$('refresh').onclick=guarded(async()=>{await refreshSession();await reload()});$('logout').onclick=()=>logout();$('storage-mini').onclick=()=>navigate('files');$('login-form').onsubmit=e=>{e.preventDefault();login($('code').value)};$('settings').onclick=()=>settings();
  decorateRailFooter();
  function decoratePersonalRailButton(){const b=$('orbis-personal-home');if(!b||b.querySelector('svg'))return;let title=b.textContent.trim().replace(/^←\s*/,'');b.setAttribute('aria-label',title);b.title=title;b.replaceChildren(navigationIcon('home','rail-footer-icon'),el('span','rail-label',title))}
  decoratePersonalRailButton();new MutationObserver(decoratePersonalRailButton).observe(document.querySelector('.sidebar-bottom'),{childList:true});
  document.addEventListener('visibilitychange',()=>{if(document.hidden)stopRecorder();if(!document.hidden&&S.token){fetchState();refreshSession().catch(()=>{});checkDesktopVersion().catch(()=>{})}});
  function renderHome(p){let tasks=active('tasks'),notes=active('notes'),files=active('files'),events=active('events'),messages=active('messages'),open=tasks.filter(t=>t.status!=='done'),due=open.filter(t=>t.dueDate&&t.dueDate<=today());p.append(heading(T("Seu espaço de trabalho."),T("Organize ideias, projetos e referências num único plano."),T("VISÃO GERAL / ")+(S.data.space?.name||''),[writeBtn(T("＋ Tarefa"),()=>taskDialog()),writeBtn(T("＋ Nota"),()=>newNote(),'outlined')]));let cards=[[T("A fazer"),open.length,'tasks',T("Tarefas em aberto")],[T("Prazos próximos"),due.length,'calendar',T("Até hoje, inclusive")],[T("Notas"),notes.length,'notes',T("Conhecimento conectado")],[T("Arquivos"),files.length,'files',fmtSize(files.reduce((a,b)=>a+(b.bytes||0),0))],[T("Referências"),active('boards').length,'boards',T("Quadros visuais")],[T("Mensagens"),messages.length,'chat',T("Entre seus dispositivos")]];p.append(box('grid',...cards.map(c=>{let b=btn('',()=>navigate(c[2]),'card overview-card');b.append(el('div','eyebrow',c[0]),el('strong','number',c[1]),el('span','',c[3]));return b})));p.append(box('section-heading',el('h2','',T("Prioridades")),btn(T("Todas →"),()=>navigate('tasks'))));let overdue=open.slice().sort((a,b)=>(a.dueDate||'9999').localeCompare(b.dueDate||'9999')).slice(0,5);p.append(overdue.length?box('card',...overdue.map(taskRow)):empty(T("Nenhuma pendência."),T("As tarefas abertas aparecerão aqui."),writeBtn(T("Criar tarefa"),()=>taskDialog(),'outlined')));p.append(box('section-heading',el('h2','',T("Atividade recente")),btn(T("Notas →"),()=>navigate('notes'))));const recent=notes.slice().sort((a,b)=>(b.updatedAt||'').localeCompare(a.updatedAt||'')).slice(0,4);p.append(recent.length?box('card',...recent.map(n=>row(box('grow',el('strong','',n.title||T("Sem título")),el('small','',fmtDate(n.updatedAt))),btn(T("Abrir"),()=>openNote(n.id),'outlined')))):empty(T("Nenhuma nota"),T("Comece anotando uma ideia.")))}
  let localInstance={team:false,hostUrl:'',teamUrl:'',teamSaved:false};
  const isLoopback=()=>['127.0.0.1','localhost','[::1]'].includes(location.hostname)&&!window.MirandeskAndroid;
  const isHost=()=>isLoopback()&&!localInstance.team&&owner();
  let desktopRelease=null,desktopCheckFailed=false,desktopCheck=null,desktopDownloading=false;
  async function localConfig(){
    if(!isLoopback())throw Error(T("Abra o Orbis no computador para obter o código."));
    let lastError;
    for(let attempt=0;attempt<3;attempt++){
      const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),3500);
      try{
        const response=await fetch('/orbis/local',{method:'GET',headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin',signal:controller.signal});
        if(!response.ok){lastError=new Error(T("O serviço local respondeu HTTP ")+response.status+T(". Abra o executável do Orbis neste PC."));if(response.status<500)break;continue}
        const config=await response.json();
        if(!config||typeof config.token!=='string'||!/^[A-Za-z0-9_-]{32,160}$/.test(config.token)||!Array.isArray(config.pairingCodes))throw Error(T("Configuração local inválida. Reabra o Orbis."));
        localInstance={team:config.team===true,hostUrl:typeof config.hostUrl==='string'?config.hostUrl:'',teamUrl:typeof config.teamUrl==='string'?config.teamUrl:'',teamSaved:config.teamSaved===true,fingerprint:typeof config.fingerprint==='string'?config.fingerprint:''};return config;
      }catch(e){lastError=e instanceof TypeError||e.name==='AbortError'?Error(T("O servidor local não respondeu. Salve o que estiver editando, abra o Orbis no computador e tente novamente.")):e}
      finally{clearTimeout(timer)}
      if(attempt<2)await new Promise(r=>setTimeout(r,450*(attempt+1)))
    }
    throw lastError||Error(T("Servidor local indisponível."));
  }
  const releasePage='https://github.com/erikemiranda/orbis/releases';
  const updateLabels={checking:T("Verificando…"),current:T("Atualizado"),available:T("Nova versão"),offline:T("Não verificado")};
  function updateIndicator(){
    const indicator=$('desktop-version');if(!S.token||!isLoopback()){indicator.hidden=true;return}
    const status=desktopRelease?.status||'offline',label=updateLabels[status]||updateLabels.offline;
    indicator.hidden=false;indicator.dataset.updateStatus=status;indicator.textContent='Orbis '+(desktopRelease?.currentVersion||'1.1.2')+' · '+label;indicator.title=indicator.textContent;
    indicator.setAttribute('aria-label',T("Atualizações: ")+label);
  }
  function updateCard(){
    const status=desktopRelease?.status||'offline';let card=box('card update-card',el('div','eyebrow',T("ORBIS / ATUALIZAÇÕES")),el('h3','',updateLabels[status]||updateLabels.offline),el('p','muted tiny',T("Versão instalada: ")+(desktopRelease?.currentVersion||'1.1.2')));
    if(status==='available'&&desktopRelease?.latestVersion)card.append(el('p','notice',T("Nova versão: ")+desktopRelease.latestVersion));
    if(status==='offline')card.append(el('p','muted tiny',T("Não foi possível verificar a versão mais recente. Tente novamente quando houver internet.")));
    if(status==='checking')card.append(el('p','muted tiny',T("Consultando os lançamentos públicos do Orbis…")));
    if(desktopRelease?.checkedAt)card.append(el('p','muted tiny',T("Última consulta: ")+new Date(desktopRelease.checkedAt).toLocaleString(window.OrbisI18n.tag)));
    const actions=box('actions',btn(T("Verificar agora"),guarded(async()=>{await checkDesktopVersion();refreshUpdateDialog()}),'outlined'));
    if(status==='available'&&desktopRelease.downloadAllowed===true&&isHost())actions.append(btn(T("Baixar nova versão"),guarded(downloadDesktopUpdate),'primary'));
    else if(status==='available'&&localInstance.team)actions.append(btn(T("Voltar ao meu workspace"),returnLocal,'outlined'));
    const releaseLink=el('a','outlined',T("Lançamentos públicos"));releaseLink.href=releasePage;releaseLink.target='_blank';releaseLink.rel='noopener noreferrer';actions.append(releaseLink);card.append(actions,el('p','muted tiny',T("Nenhuma atualização é instalada automaticamente. Seus dados permanecem separados dos arquivos do programa.")));return card
  }
  function refreshUpdateDialog(){if($('dialog').open&&$('dialog-title').textContent===T("Atualizações do Orbis"))$('dialog-body').replaceChildren(updateCard())}
  async function checkDesktopVersion(){
    if(!isLoopback()||!S.token)return;
    if(desktopCheck)return desktopCheck;
    const token=S.token;desktopRelease={status:'checking',currentVersion:'1.1.2'};updateIndicator();refreshUpdateDialog();
    desktopCheck=(async()=>{try{
      for(let attempt=0;attempt<10;attempt++){
        const response=await fetch('/orbis/update/status'+(attempt===0?'?refresh=1':''),{headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin',signal:AbortSignal.timeout(6000)});
        if(!response.ok)throw Error(T("Não foi possível verificar a atualização."));
        const state=await response.json();
        if(!state||!Object.hasOwn(updateLabels,state.status)||typeof state.currentVersion!=='string')throw Error(T("Resposta de atualização inválida."));
        if(S.token!==token)return;
        desktopRelease=state;updateIndicator();refreshUpdateDialog();
        if(state.status!=='checking')return;
        await new Promise(r=>setTimeout(r,2000));
      }
      if(S.token===token){desktopRelease={status:'offline',currentVersion:'1.1.2'};updateIndicator();refreshUpdateDialog()}
    }catch{if(S.token===token){desktopRelease={status:'offline',currentVersion:'1.1.2'};updateIndicator();refreshUpdateDialog()}}finally{desktopCheck=null}})();
    return desktopCheck;
  }
  function desktopUpdateDialog(){dialog(T("Atualizações do Orbis"),[updateCard()],null,{kicker:T("ORBIS / VERSÃO")});if(!desktopRelease)checkDesktopVersion()}
  async function downloadDesktopUpdate(){
    if(!isHost()||desktopRelease?.status!=='available'||desktopRelease?.downloadAllowed!==true)throw Error(T("A atualização não está disponível para baixar neste workspace."));
    if(desktopDownloading)return;
    if(!confirm(T("Baixar a nova versão do Orbis para a pasta Downloads? O executável será verificado, mas não será aberto nem instalado automaticamente.")))return;
    const token=S.token;desktopDownloading=true;
    $('dialog-status').textContent=T("Baixando e verificando o executável…");
    try{
      const response=await fetch('/orbis/update/download',{method:'POST',headers:{'X-Orbis-Local':'1','Content-Type':'application/json'},body:JSON.stringify({confirm:true}),cache:'no-store',credentials:'same-origin'});
      const data=await response.json().catch(()=>({}));
      if(!response.ok||typeof data.path!=='string'||!data.path||!Number.isFinite(data.bytes)||!/^([a-f0-9]{64})$/i.test(data.sha256||''))throw Error(data.error||T("Não foi possível baixar e verificar o executável."));
      if(S.token!==token)return;
      dialog(T("Atualização baixada"),[el('p','notice',T("O executável foi baixado e verificado. Encerre o servidor local e abra o novo Orbis quando estiver pronto. Nenhuma instalação automática foi feita.")),el('div','token-result',data.path),el('p','muted tiny',fmtSize(data.bytes)),el('p','muted tiny',T("SHA-256: ")+data.sha256)],null,{kicker:T("ORBIS / VERSÃO")});
    }catch(e){$('dialog-status').textContent=e.message||T("Falha no download.")}finally{desktopDownloading=false}
  }
  $('desktop-version').onclick=desktopUpdateDialog;
  $('sidebar-update').onclick=guarded(async()=>{if(window.MirandeskAndroid?.checkPublicUpdate){window.MirandeskAndroid.checkPublicUpdate();return}if(window.MirandeskAndroid?.checkForUpdate){window.MirandeskAndroid.checkForUpdate(S.token);return}if(!isLoopback()){notify(T("Verifique as atualizações no computador anfitrião."));return}desktopUpdateDialog();await checkDesktopVersion()});
  async function copyPairing(code,text){
    if(navigator.clipboard?.writeText){try{await navigator.clipboard.writeText(code);notify(T("Código copiado."));return}catch{}}
    text.focus();text.select();try{if(document.execCommand('copy')){notify(T("Código copiado."));return}}catch{}
    notify(T("Código selecionado. Use Ctrl+C para copiar."));
  }
  async function pairingDialog(){
    let config;
    dialog(T("Parear com o celular"),[el('p','notice',T("Consultando o servidor local…"))],null,{kicker:T("ORBIS / SINCRONIZAÇÃO LOCAL")});
    const session=S.token;
    try{config=await localConfig()}catch(e){
      if(S.token!==session||!$('dialog').open||$('dialog-title').textContent!==T("Parear com o celular"))return;
      dialog(T("Parear com o celular"),[el('p','notice',e.message),el('p','muted tiny',T("O código não depende do GitHub nem da internet. Confirme que o executável está aberto e que o computador e celular estão na mesma rede.")),btn(T("Tentar novamente"),guarded(pairingDialog),'primary')],null,{kicker:T("ORBIS / SINCRONIZAÇÃO LOCAL")});return
    }
    if(S.token!==session||!$('dialog').open||$('dialog-title').textContent!==T("Parear com o celular"))return;
    const valid=config.pairingCodes.filter(x=>x&&typeof x.address==='string'&&typeof x.code==='string'&&validPairingCode(x.code));
    const instructions=el('ol','pairing-instructions');
    for(const step of [T("Deixe o Orbis aberto neste computador e conecte os dois dispositivos à mesma rede Wi-Fi."),T("Abra o Orbis no Android e selecione parear com um computador."),T("Cole o código abaixo. A conexão verifica a identidade criptográfica deste computador.")])instructions.append(el('li','',step));
    let contents=[el('p','notice',T("Os dados permanecem no computador. Não é necessário criar uma conta nem usar um servidor externo.")),instructions,el('p','notice tiny',T("Guarde o código como uma senha: quem o possui pode acessar este workspace."))];
    if(valid.length){
      for(let x of valid){let code=textarea(x.code);code.className='pairing-code';code.readOnly=true;code.rows=4;code.setAttribute('aria-label',T("Código de pareamento ")+x.address);let qr=el('canvas','pairing-qr');qr.setAttribute('role','img');qr.setAttribute('aria-label',T("QR Code de pareamento ")+x.address);try{window.OrbisQR(x.code,qr)}catch{qr=null}contents.push(box('card pairing-card',el('strong','pairing-address',x.address),qr?box('pairing-visual',qr,el('p','muted tiny',T("Escaneie o QR Code para copiar o código no celular ou use o campo abaixo."))):null,code,btn(T("Copiar código"),()=>copyPairing(x.code,code),'primary')))}
      contents.push(el('p','muted tiny',T("Se houver mais de um endereço, escolha o da rede à qual seu celular está conectado.")))
    }else contents.push(el('p','notice',T("Nenhuma interface de rede privada encontrada. Conecte este computador ao Wi-Fi ou à rede local e reabra o Orbis.")));
    contents.push(btn(T("Recarregar códigos"),guarded(pairingDialog),'outlined'));
    dialog(T("Parear com o celular"),contents,null,{kicker:T("ORBIS / SINCRONIZAÇÃO LOCAL")});
  }
  async function stopLocalServer(){
    if(!isHost())throw Error(T("Apenas o computador que hospeda o workspace pode encerrar o servidor."));
    if(S.noteDirty&&!confirm(T("Sua nota tem alterações não salvas. Encerrar mesmo assim?")))return;
    if(S.upload&&!confirm(T("Um envio está em andamento. Encerrar mesmo assim?")))return;
    if(!confirm(T("Encerrar o servidor local do Orbis? O celular será desconectado até que você abra o Orbis novamente no computador.")))return;
    const response=await fetch('/orbis/stop',{method:'POST',headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin'});
    if(!response.ok)throw Error(T("Não foi possível encerrar o servidor."));
    $('dialog').close();logout(false);$('login-status').textContent=T("Servidor local encerrado. Abra o Orbis novamente no computador para continuar.");
  }
  // Appearance is a local preference; it is never transmitted to the workspace.
  const appearanceKey='orbis_appearance_v1',autoThemeDefault={enabled:false,dayTheme:'light',nightTheme:'graphite',dayStart:'07:00',nightStart:'19:00'},appearanceDefault={theme:'light',accent:'amber',custom:'#f0ba69',font:'ibmplex',size:'normal',autoTheme:autoThemeDefault};
  const themeChoices=[['graphite',T("Grafite")],['black',T("Preto puro")],['light',T("Claro")],['sepia',T("Sépia / quente")]];
  const accentChoices=[['mint',T("Menta")],['blue',T("Azul")],['purple',T("Roxo")],['amber',T("Âmbar")],['red',T("Vermelho")],['green',T("Verde")],['cyan',T("Ciano")],['rose',T("Rosa")],['custom',T("Cor personalizada")]];
  const fontChoices=[['ibmplex','IBM Plex Sans'],['jetbrains','JetBrains Mono'],['sans',T("Sans-serif do sistema")],['serif',T("Serifada do sistema")],['mono',T("Monoespaçada do sistema")]];
  const sizeChoices=[['small',T("Pequeno")],['normal','Normal'],['large',T("Grande")]];
  const accentColors={mint:'#83d4c0',blue:'#83b9ff',purple:'#c0a2ff',amber:'#f0ba69',red:'#f598a1',green:'#9dcc7a',cyan:'#79d8ed',rose:'#e5a0d1'};
  const validThemeTime=t=>typeof t==='string'&&/^([01]\d|2[0-3]):[0-5]\d$/.test(t);
  function cleanAutoTheme(value){
    const a=value&&typeof value==='object'?value:{},choice=(v,def)=>themeChoices.some(x=>x[0]===v)?v:def;
    let dayStart=validThemeTime(a.dayStart)?a.dayStart:autoThemeDefault.dayStart,nightStart=validThemeTime(a.nightStart)?a.nightStart:autoThemeDefault.nightStart;
    if(dayStart===nightStart){dayStart=autoThemeDefault.dayStart;nightStart=autoThemeDefault.nightStart}
    return {enabled:a.enabled===true,dayTheme:choice(a.dayTheme,autoThemeDefault.dayTheme),nightTheme:choice(a.nightTheme,autoThemeDefault.nightTheme),dayStart,nightStart}
  }
  function cleanAppearance(a){a=a||{};const choice=(v,list,def)=>list.some(x=>x[0]===v)?v:def;return {theme:choice(a.theme,themeChoices,appearanceDefault.theme),accent:choice(a.accent,accentChoices,appearanceDefault.accent),custom:typeof a.custom==='string'&&/^#[a-f0-9]{6}$/i.test(a.custom)?a.custom.toLowerCase():appearanceDefault.custom,font:choice(a.font,fontChoices,appearanceDefault.font),size:choice(a.size,sizeChoices,appearanceDefault.size),autoTheme:cleanAutoTheme(a.autoTheme)}}
  function themeSchedulePeriod(schedule,now=new Date()){
    const time=t=>Number(t.slice(0,2))*60+Number(t.slice(3)),minute=now.getHours()*60+now.getMinutes(),start=time(schedule.dayStart),end=time(schedule.nightStart);
    return (start<end?minute>=start&&minute<end:minute>=start||minute<end)?'day':'night';
  }
  function activeAppearance(a,now=new Date()){
    return a.autoTheme.enabled?{...a,theme:themeSchedulePeriod(a.autoTheme,now)==='day'?a.autoTheme.dayTheme:a.autoTheme.nightTheme}:a;
  }
  function updateAutoThemeStatus(a,now=new Date()){
    const status=$('auto-theme-state');
    if(status)status.textContent=!a.autoTheme.enabled?T("Tema manual ativo."):themeSchedulePeriod(a.autoTheme,now)==='day'?T("Tema diurno ativo."):T("Tema noturno ativo.");
  }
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
    a=cleanAppearance(a);const manual=a;const now=new Date();a=activeAppearance(manual,now);const root=document.documentElement;
    root.dataset.theme=a.theme;root.dataset.font=a.font;root.dataset.size=a.size;
    const light=a.theme==='light'||a.theme==='sepia',bg=getComputedStyle(root).getPropertyValue('--tone-1b2227').trim()||'#1b2227';
    const raw=a.accent==='custom'?a.custom:accentColors[a.accent],accent=contrastColor(raw,bg,3);
    const ink=contrast('#000000',accent)>=contrast('#ffffff',accent)?'#000000':'#ffffff';
    const surface=mixColor(bg,accent,light?.16:.22),panel=mixColor(bg,accent,light?.08:.12);
    const fg=contrastColor(accent,surface,4.5),fgSoft=contrastColor(accent,bg,4.5);
    for(const [k,v] of Object.entries({'--accent':accent,'--accent-hover':contrastColor(mixColor(accent,light?'#000000':'#ffffff',.12),bg,3),'--accent-ink':ink,'--accent-surface':surface,'--accent-panel':panel,'--accent-border':contrastColor(accent,bg,3),'--accent-fg':fg,'--accent-fg-soft':fgSoft,'--accent-glow':accent+'2b'}))root.style.setProperty(k,v);
    if(persist){appearance=manual;try{localStorage.setItem(appearanceKey,JSON.stringify(manual))}catch{notify(T("A aparência foi aplicada, mas o dispositivo não conseguiu guardar a preferência."))}}
    updateAutoThemeStatus(manual,now);
  }
  applyAppearance(appearance);
  function refreshAutoTheme(){
    const effective=activeAppearance(appearance);
    if(document.documentElement.dataset.theme!==effective.theme)applyAppearance(appearance);
    else updateAutoThemeStatus(appearance);
  }
  // Use the device's local clock. Re-check on resume and periodically, without
  // writing the automatically selected theme over the stored manual choice.
  setInterval(refreshAutoTheme,15000);
  document.addEventListener('visibilitychange',()=>{if(!document.hidden)refreshAutoTheme()});
  window.addEventListener('focus',refreshAutoTheme);
  window.addEventListener('pageshow',refreshAutoTheme);
  function appearanceCard(){
    const before=cleanAppearance(appearance);
    const th=select(themeChoices,before.theme),ac=select(accentChoices,before.accent),font=select(fontChoices,before.font),size=select(sizeChoices,before.size),custom=input('color',before.custom);custom.className='appearance-custom';for(const [control,label] of [[th,T("Tema")],[ac,T("Cor de destaque")],[font,T("Fonte")],[size,T("Tamanho do texto")],[custom,T("Cor personalizada")]])control.setAttribute('aria-label',label);
    const customField=field(T("Cor de destaque personalizada"),custom),sample=box('appearance-preview',el('div','eyebrow',T("PRÉVIA")),el('h2','',T("Seu espaço, do seu jeito.")),el('p','muted tiny',T("Notas, tarefas e calendário com a leitura que você preferir.")),box('preview-row',box('preview-dot'),el('span','', T("Conectado")),el('span','pill',T("Projeto")),el('span','primary',T("＋ Nova tarefa"))),box('appearance-swatch'));
    const auto=input('checkbox'),dayTheme=select(themeChoices,before.autoTheme.dayTheme),nightTheme=select(themeChoices,before.autoTheme.nightTheme),dayStart=input('time',before.autoTheme.dayStart),nightStart=input('time',before.autoTheme.nightStart);
    auto.checked=before.autoTheme.enabled;
    const autoLabel=el('label','backup-consent');autoLabel.append(auto,el('span','',T("Alternar automaticamente entre tema diurno e noturno")));
    for(const [control,label] of [[auto,T("Alternar automaticamente entre tema diurno e noturno")],[dayTheme,T("Tema diurno")],[nightTheme,T("Tema noturno")],[dayStart,T("Início do dia")],[nightStart,T("Início da noite")]])control.setAttribute('aria-label',label);
    const status=el('p','notice tiny');status.id='auto-theme-state';
    const scheduleDetails=box('stack',box('dialog-grid',field(T("Tema diurno"),dayTheme),field(T("Tema noturno"),nightTheme)),box('dialog-grid',field(T("Início do dia"),dayStart),field(T("Início da noite"),nightStart)),el('p','muted tiny',T("Os horários seguem o relógio local do aparelho. O tema manual fica salvo e volta ao desativar a alternância.")));
    const schedule=box('stack',el('h3','',T("Tema automático")),autoLabel,scheduleDetails,status);
    function current(){return cleanAppearance({theme:th.value,accent:ac.value,custom:custom.value,font:font.value,size:size.value,autoTheme:{enabled:auto.checked,dayTheme:dayTheme.value,nightTheme:nightTheme.value,dayStart:dayStart.value,nightStart:nightStart.value}})}
    function scheduleChanged(){
      if(!validThemeTime(dayStart.value)||!validThemeTime(nightStart.value)||dayStart.value===nightStart.value){
        dayStart.value=appearance.autoTheme.dayStart;nightStart.value=appearance.autoTheme.nightStart;notify(T("Escolha dois horários diferentes e válidos."));return;
      }
      preview();
    }
    const palettes={graphite:['#1b2227','#253239','#e0eaeb'],black:['#020202','#0e0e0e','#e8e8e8'],light:['#f2f4f7','#eaecef','#2e353b'],sepia:['#f4ebdb','#ece3d3','#3c352b']};
    const thumbs=box('theme-tiles');const tiles=[];
    for(const [theme,themeLabel] of themeChoices)for(const [accent,accentLabel] of accentChoices.filter(x=>x[0]!=='custom')){const [bg,panel,ink]=palettes[theme],tint=contrastColor(accentColors[accent],bg,3);const thumb=box('theme-tile-art',box('theme-tile-side',el('i'),el('i'),el('i')),box('theme-tile-content',el('i'),box('theme-tile-row',el('i'),el('i')),el('i')));thumb.setAttribute('aria-hidden','true');const tile=btn('',()=>{th.value=theme;ac.value=accent;preview()},'theme-tile');tile.style.setProperty('--tile-bg',bg);tile.style.setProperty('--tile-panel',panel);tile.style.setProperty('--tile-ink',ink);tile.style.setProperty('--tile-accent',tint);tile.append(thumb,el('span','theme-tile-name',themeLabel+' / '+accentLabel));tile.setAttribute('aria-pressed','false');tiles.push({tile,theme,accent});thumbs.append(tile)}
    function preview(persist=true){customField.hidden=ac.value!=='custom';scheduleDetails.hidden=!auto.checked;if(persist)applyAppearance(current(),true);const a=current();status.textContent=!a.autoTheme.enabled?T("Tema manual ativo."):themeSchedulePeriod(a.autoTheme)==='day'?T("Tema diurno ativo."):T("Tema noturno ativo.");for(const {tile,theme,accent} of tiles)tile.setAttribute('aria-pressed',String(theme===th.value&&accent===ac.value))}
    for(const node of [th,ac,font,size])node.onchange=preview;custom.oninput=preview;for(const node of [auto,dayTheme,nightTheme,dayStart,nightStart])node.onchange=scheduleChanged;
    const reset=btn(T("Restaurar aparência padrão"),()=>{th.value=appearanceDefault.theme;ac.value=appearanceDefault.accent;custom.value=appearanceDefault.custom;font.value=appearanceDefault.font;size.value=appearanceDefault.size;auto.checked=autoThemeDefault.enabled;dayTheme.value=autoThemeDefault.dayTheme;nightTheme.value=autoThemeDefault.nightTheme;dayStart.value=autoThemeDefault.dayStart;nightStart.value=autoThemeDefault.nightStart;preview()},'outlined');
    preview(false);return box('card settings-appearance',el('h3','',T("Aparência")),el('p','notice tiny',T("As escolhas são aplicadas e salvas automaticamente neste aplicativo/navegador. A cor de destaque é ajustada automaticamente para manter contraste.")),el('h3','',T("Paletas prontas · 32 prévias")),thumbs,box('dialog-grid',field(T("Tema"),th),field(T("Cor de destaque"),ac)),customField,box('dialog-grid',field(T("Fonte"),font),field(T("Tamanho do texto"),size)),schedule,sample,reset,btn(T("Rever tour"),showTour,'outlined'));
  }
  async function backupDialog(){
    if(!isHost())throw Error(T("Abra o Orbis no computador proprietário para criar o backup."));
    const endpoint='/orbis/backup',headers={'X-Orbis-Local':'1'};
    let r=await fetch(endpoint,{headers,cache:'no-store',credentials:'same-origin'});if(!r.ok)throw Error(T("O recurso de backup não está disponível."));
    let info=await r.json();if(!info.available)throw Error(T("O recurso de backup não está disponível."));
    let lastFolder='';try{lastFolder=localStorage.getItem('orbis_backup_folder_v1')||''}catch{};let folder=input('text',lastFolder,T("Ex.: G:\\Meu Drive\\Backups\\Orbis"));folder.required=true;
    let hints=box('stack');
    for(const path of (info.suggestedFolders||[]).filter(v=>typeof v==='string').slice(0,8))hints.append(btn(path,()=>{folder.value=path},'outlined'));
    const chooseFolder=btn(T("Escolher pasta…"),guarded(async()=>{let picked=await fetch(endpoint+'/select',{method:'POST',headers,cache:'no-store',credentials:'same-origin'});let selection=await picked.json().catch(()=>({}));if(!picked.ok)throw Error(selection.error||T("Não foi possível abrir o seletor. Informe o caminho manualmente."));if(typeof selection.folder==='string')folder.value=selection.folder}),'outlined');
    const consent=input('checkbox');const label=el('label','backup-consent');label.append(consent,el('span','',T("Entendo que o ZIP não é criptografado e pode conter dados pessoais. Se a pasta estiver sincronizada ao Drive, será enviado à minha conta do Google.")));
    dialog(T("Backup do workspace"),[el('p','notice',T("Salve uma cópia manual dos dados e arquivos originais do Orbis em uma pasta local. Se você usa o Google Drive para computador, escolha uma pasta sincronizada para fazer o backup chegar ao Drive.")),field(T("Pasta existente no computador"),folder),chooseFolder,hints,el('p','muted tiny',T("O backup não contém os códigos de acesso, credenciais ou transferências inacabadas. O arquivo não é usado para sincronizar o celular. Uma cópia grande pode pausar novas alterações enquanto é criada.")),label],async()=>{
      if(!folder.value.trim()||!consent.checked)throw Error(T("Escolha uma pasta e confirme que entende como o backup será armazenado."));
      $('dialog-status').textContent=T("Criando cópia local, aguarde…");
      const response=await fetch(endpoint,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({folder:folder.value.trim(),confirm:true}),cache:'no-store',credentials:'same-origin'});
      let data=await response.json().catch(()=>({}));if(!response.ok)throw Error(data.error||T("Não foi possível criar o backup."));try{localStorage.setItem('orbis_backup_folder_v1',folder.value.trim())}catch{};
      dialog(T("Backup concluído"),[el('p','notice',T("O ZIP foi criado no computador. Se esta pasta for sincronizada, o aplicativo Google Drive enviará a cópia à sua conta.")),el('div','token-result',data.path||T("Arquivo criado")),el('p','muted tiny',fmtSize(data.bytes)+' · '+(data.files||0)+T(" arquivos originais")),el('p','muted tiny',T("SHA-256: ")+(data.sha256||'—'))],null,{kicker:T("ORBIS / BACKUP LOCAL")});return false
    },{submit:T("Criar backup"),kicker:T("ORBIS / BACKUP LOCAL")});
  }
  function profileDialog(first=false){
    const current=S.session?.profile;if(!current){notify(T("Perfil indisponível. Conecte-se novamente."));return}
    let name=input('text',current.name||'',T("Seu nome")),chosen=current.avatar||'initials',photo=validAvatarImage(current.avatarImage)?current.avatarImage:'',photoEpoch=0,photoBusy=false;const token=S.token;name.required=true;name.maxLength=80;name.setAttribute('aria-label',T("Seu nome"));
    let position=input('text',current.position||'',T("Ex.: Designer")),company=input('text',current.company||'',T("Ex.: Minha empresa"));position.maxLength=120;company.maxLength=160;let avatarGrid=box('avatar-options'),preview=box('profile-preview'),pick=input('file'),photoStatus=el('p','muted tiny',T("A foto é recortada ao centro, exibida em círculo e compactada. Será visível aos membros deste espaço."));pick.accept='image/jpeg,image/png,image/webp,image/gif,image/bmp,image/avif';pick.setAttribute('aria-label',T("Escolher foto de perfil"));const remove=btn(T("Remover foto"),()=>{photoEpoch++;photo='';photoBusy=false;$('dialog-submit').disabled=false;pick.value='';draw()},'outlined');
    function draw(){preview.replaceChildren(avatarNode({name:name.value||T("Seu nome"),avatar:chosen,avatarImage:photo}),el('strong','',name.value||T("Seu nome")));for(const b of avatarGrid.children){b.classList.toggle('selected',!photo&&b.dataset.avatar===chosen);b.setAttribute('aria-pressed',String(!photo&&b.dataset.avatar===chosen))}remove.hidden=!photo}
    for(const [key,icon] of Object.entries(avatars)){let b=btn(icon||'Aa',()=>{photoEpoch++;photoBusy=false;photo='';chosen=key;pick.value='';$('dialog-submit').disabled=false;draw()},'avatar-option',key==='initials'?T("Iniciais"):({planet:T("Planeta"),star:T("Estrela"),moon:T("Lua"),leaf:T("Folha"),cat:T("Gato"),fox:T("Raposa"),bird:T("Pássaro"),lightning:T("Raio"),flame:T("Fogo"),wave:T("Onda"),gem:T("Gema"),sun:T("Sol")})[key]);b.dataset.avatar=key;avatarGrid.append(b)}name.oninput=draw;pick.onchange=async()=>{const file=pick.files?.[0];if(!file)return;const seq=++photoEpoch;photoBusy=true;$('dialog-submit').disabled=true;photoStatus.textContent=T("Preparando foto…");try{const data=await cropAvatarPhoto(file);if(seq!==photoEpoch||token!==S.token||!pick.isConnected)return;photo=data;photoStatus.textContent=T("Foto pronta. Salve o perfil para compartilhar.");draw()}catch(e){if(seq===photoEpoch&&pick.isConnected)photoStatus.textContent=e.message||T("Não foi possível abrir a imagem.")}finally{if(seq===photoEpoch&&token===S.token&&pick.isConnected){photoBusy=false;$('dialog-submit').disabled=false;pick.value=''}}};draw();
    dialog(first?(owner()?T("Configure seu perfil"):T("Bem-vindo à equipe")):T("Meu perfil"),[el('p','notice',T("Escolha como seus colegas verão você nas mensagens e nas tarefas.")),field(T("Seu nome"),name),box('dialog-grid',field(T("Cargo (opcional)"),position),field(T("Empresa (opcional)"),company)),el('p','muted tiny',T("Cargo e empresa são informações de apresentação, não concedem permissões de administrador.")),el('div','eyebrow','AVATAR'),avatarGrid,field(T("Foto do dispositivo (opcional)"),pick),photoStatus,remove,preview],async()=>{if(photoBusy)throw Error(T("Aguarde o preparo da foto."));let value=name.value.trim();if(value.length<1||value.length>80)throw Error(T("Informe um nome com até 80 caracteres."));let r=await request('profile_update',{method:'POST',space:'',body:{name:value,avatar:chosen,avatarImage:photo,position:position.value.trim(),company:company.value.trim()}});if(r.profile)S.session.profile=r.profile;await refreshSession();await refreshMembers(S.space,true);render();notify(T("Perfil atualizado."))},{submit:T("Salvar perfil"),kicker:T("ORBIS / EQUIPE")});
    if(first){$('dialog-cancel').textContent=T("Decidir depois");$('dialog').addEventListener('close',async()=>{if($('dialog').open)return;const setup=owner()?await firstOpenStorage().catch(()=>false):false;if(!setup)maybeTour()},{once:true})}
  }
  function validPairingCode(code){return /^orbis1\|https:\/\/[^|]+\|[a-f0-9]{64}\|[A-Za-z0-9_-]{32,160}$/.test(code)}
  function inviteDialog(){
    if(!isHost()){notify(T("Crie os convites no computador proprietário, pela rede local."));return}
    if(!S.space)return;
    const sp=S.space,spaceName=S.session.spaces.find(x=>x.id===sp)?.name||T("Espaço"),name=input('text','',T("Ex.: Rafa")),role=select([['write',T("Editor · pode criar e editar")],['read',T("Leitura · somente consultar")]],'write');
    name.required=true;name.maxLength=80;name.setAttribute('aria-label',T("Nome do convidado"));role.setAttribute('aria-label',T("Permissão do convite"));
    dialog(T("Convidar membro"),[el('p','notice',T("Equipe: ")+spaceName+T(". Crie um código exclusivo para cada pessoa. Ela só terá acesso a este espaço.")),field(T("Nome do convidado"),name),field(T("Permissão"),role)],async()=>{
      if(S.space!==sp)throw Error(T("Espaço alterado. Abra o convite novamente."));
      const config=await localConfig(),addresses=config.pairingCodes.filter(x=>x&&typeof x.address==='string'&&validPairingCode(x.code));
      if(!addresses.length)throw Error(T("Nenhuma rede privada disponível. Conecte o computador à rede e reabra o Orbis."));
      const r=await request('space_token',{method:'POST',space:'',body:{spaceId:sp,role:role.value,label:name.value.trim()}});
      if(typeof r.token!=='string'||!/^[A-Za-z0-9_-]{32,160}$/.test(r.token))throw Error(T("Convite inválido."));
      await refreshMembers(sp,true);render();
      // Only scoped member token is emitted. Host pairing token never appears in this dialog.
      const codes=addresses.map(x=>({address:x.address,code:x.code.split('|').slice(0,3).concat(r.token).join('|')}));
      const content=[el('p','notice',T("Compartilhe este código somente com ")+name.value.trim()+T(". Ele não dá acesso aos seus espaços pessoais.")),el('p','muted tiny',T("No computador: Equipes → Participar de uma equipe. No Android: use o mesmo código na tela de pareamento. Ambos precisam ter acesso à rede local do computador anfitrião."))];
      for(const x of codes){const value=textarea(x.code);value.readOnly=true;value.className='pairing-code';value.setAttribute('aria-label',T("Código do convite"));const qr=el('canvas','pairing-qr');qr.setAttribute('aria-label',T("QR do convite"));try{window.OrbisQR(x.code,qr)}catch{}content.push(box('card pairing-card',el('strong','pairing-address',x.address),qr,value,btn(T("Copiar convite"),()=>copyPairing(x.code,value),'primary')))}
      content.push(el('p','muted tiny',T("O convite só é exibido agora. Você pode revogar o acesso do membro na aba Equipes.")));
      dialog(T("Convite criado"),content,null,{kicker:T("ORBIS / CONVITE INDIVIDUAL")});return false;
    },{submit:T("Gerar convite"),kicker:T("ORBIS / EQUIPE")});
  }
  function safeLoopbackURL(raw){try{const u=new URL(raw);return u.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(u.hostname)&&!u.username&&!u.password?u.href:''}catch{return ''}}
  async function joinTeamCode(value){
    if(!isHost())throw Error(T("Abra seu workspace local no computador."));
    const r=await fetch('/orbis/team/join',{method:'POST',headers:{'X-Orbis-Local':'1','Content-Type':'application/json'},body:JSON.stringify({code:value}),cache:'no-store',credentials:'same-origin'});
    const data=await r.json().catch(()=>({}));if(!r.ok)throw Error(data.error||T("Não foi possível entrar na equipe."));
    const target=safeLoopbackURL(data.url);if(!target||new URL(target).origin===location.origin)throw Error(T("Endereço de conexão inválido."));location.assign(target);
  }
  async function rejoinSavedTeam(){const config=await localConfig();if(!config.teamSaved)throw Error(T("Nenhuma equipe salva."));const url=safeLoopbackURL(config.teamUrl);if(url&&new URL(url).origin!==location.origin){location.assign(url);return}await joinTeamCode('')}
  async function disconnectTeam(){if(!isHost())throw Error(T("Abra seu workspace local."));if(!confirm(T("Desconectar a equipe salva deste computador? Você poderá entrar novamente com um novo convite. O anfitrião mantém os dados.")))return;let r=await fetch('/orbis/team/leave',{method:'POST',headers:{'X-Orbis-Local':'1'},cache:'no-store',credentials:'same-origin'});if(!r.ok)throw Error(T("Não foi possível desconectar a equipe."));await localConfig();render();notify(T("Conexão com a equipe removida."))}
  function joinTeamDialog(){
    if(!isHost()){notify(T("Abra a edição local do Orbis no seu computador para entrar em outra equipe."));return}
    const code=textarea('',T("Cole o código do convite (orbis1|https://...)"));code.required=true;code.setAttribute('aria-label',T("Código do convite da equipe"));
    dialog(T("Participar de uma equipe"),[el('p','notice',T("Cole o convite individual recebido do anfitrião. Seu workspace local permanece separado. O computador anfitrião deve estar ligado e conectado à mesma rede privada.")),field(T("Código do convite"),code)],async()=>{const value=code.value.trim();if(!validPairingCode(value))throw Error(T("Código de convite inválido. Confira com o anfitrião."));await joinTeamCode(value);return false},{submit:T("Entrar na equipe"),kicker:T("ORBIS / REDE LOCAL")});
  }
  function returnLocal(){const url=safeLoopbackURL(localInstance.hostUrl);if(!url){notify(T("Reabra o Orbis no computador para voltar ao seu workspace."));return}if((S.noteDirty||S.upload)&&!confirm(T("Há trabalho em andamento. Voltar para seu workspace mesmo assim?")))return;location.assign(url)}
  async function revokeMember(m){if(!isHost()||m.role==='owner'||!m.active)return;if(!confirm(T("Revogar o acesso de ")+profileName(m)+T("? O histórico de mensagens e tarefas permanece.")))return;await request('space_token_revoke',{method:'POST',space:'',body:{id:m.id}});await refreshMembers(S.space,true);render();notify(T("Acesso revogado."))}
  function currentBrand(){const b=S.data?.branding||{};return {name:typeof b.name==='string'?b.name:'',logoFileId:typeof b.logoFileId==='string'?b.logoFileId:''}}
  function brandContent(target){
    const brand=currentBrand(),file=brand.logoFileId?find('files',brand.logoFileId):null,key=S.space+':'+brand.name+':'+brand.logoFileId+':'+(file?.updatedAt||'');
    if(target.dataset.brandKey===key)return;target.dataset.brandKey=key;target.replaceChildren();
    target.hidden=!brand.name&&!file;if(target.hidden)return;
    if(file&&!file.deletedAt&&['image/png','image/jpeg','image/webp'].includes(file.mime)){
      const img=el('img','workspace-logo');img.alt=brand.name?T("Logo de ")+brand.name:T("Logo da empresa");img.hidden=true;target.append(img);
      const sp=S.space;getObjectURL(file,true).then(url=>{if(S.space===sp&&target.dataset.brandKey===key){img.src=url;img.hidden=false}}).catch(()=>{})
    }
    if(brand.name)target.append(el('strong','workspace-brand-name',brand.name))
  }
  function refreshBrandChrome(){const target=$('workspace-brand-sidebar'),img=$('workspace-brand-logo'),name=$('workspace-brand-name');if(!target||!img||!name)return;const brand=currentBrand(),file=brand.logoFileId?find('files',brand.logoFileId):null,valid=file&&!file.deletedAt&&['image/png','image/jpeg','image/webp'].includes(file.mime),key=JSON.stringify([S.space,brand.name,valid?file.id:'',valid?file.updatedAt:'']);if(target.dataset.brandKey===key)return;
    target.dataset.brandKey=key;name.textContent=brand.name.trim()||'Orbis';target.setAttribute('aria-label',name.textContent);img.onerror=null;img.src='monogram.svg';img.alt='';target.classList.toggle('custom-brand',!!brand.name.trim()||!!valid);if(!valid)return;
    const sp=S.space,token=S.token;getObjectURL(file,true).then(url=>{if(S.space!==sp||S.token!==token||target.dataset.brandKey!==key)return;img.onerror=()=>{if(target.dataset.brandKey===key){img.onerror=null;img.src='monogram.svg';img.alt=''}};img.alt=T("Logo de ")+name.textContent;img.src=url}).catch(()=>{if(target.dataset.brandKey===key)img.alt=''})
  }
  function brandBanner(){let n=box('workspace-brand brand-banner');brandContent(n);return n}
  function workspaceBrandDialog(){
    if(!owner()||!canWrite())return;
    let branding=currentBrand(),name=input('text',branding.name,T("Ex.: Nome da empresa"));name.maxLength=160;name.setAttribute('aria-label',T("Nome da empresa no espaço"));
    const pick=input('file');pick.accept='image/png,image/jpeg,image/webp';pick.setAttribute('aria-label',T("Selecionar logo da empresa"));
    const existing=select([['',T("Sem logo")],...active('files').filter(f=>(f.channelId||'general')==='general'&&['image/png','image/jpeg','image/webp'].includes(f.mime)&&f.bytes<=2*1024*1024).map(f=>[f.id,f.filename])],branding.logoFileId);existing.setAttribute('aria-label',T("Logo existente"));
    dialog(T("Identidade da empresa"),[el('p','notice',T("Personalize somente este espaço. O nome e o logo aparecem para todos os seus membros.")),field(T("Nome da empresa"),name),brandBanner(),field(T("Logo existente"),existing),field(T("Ou envie um novo logo"),pick),el('p','muted tiny',T("PNG, JPEG ou WebP até 2 MiB e 2048 px. Recomendado: PNG transparente horizontal 640 × 160. Escolher “Sem logo” remove a associação, sem apagar o arquivo original."))],async()=>{
      let id=existing.value||'',f=pick.files?.[0],sp=S.space;
      if(f){if(!['image/png','image/jpeg','image/webp'].includes(f.type)||f.size>2*1024*1024)throw Error(T("Escolha PNG, JPEG ou WebP de até 2 MiB."));$('dialog-status').textContent=T("Enviando o logo…");let files=await uploadFiles([f],'');if(files.length!==1||sp!==S.space)throw Error(T("O logo não foi enviado."));id=files[0].id}
      await request('workspace_branding',{method:'POST',space:sp,body:{name:name.value.trim(),logoFileId:id}});await reload();render();notify(T("Identidade atualizada."));
    },{submit:T("Salvar identidade"),kicker:T("ORBIS / IDENTIDADE DO ESPAÇO")});
  }
  let managerDays=30,managerReport=null,managerRequest=null;
  function renderManager(p){
    if(!owner()){p.append(empty(T("Acesso exclusivo"),T("Esta área é reservada ao administrador.")));return}
    p.append(heading(T("Gestão."),T("Acompanhe o andamento das tarefas, sem monitoramento de pessoas."),T("ADMINISTRAÇÃO / ESTATÍSTICAS")));
    const period=select([['7',T("Últimos 7 dias")],['30',T("Últimos 30 dias")],['90',T("Últimos 90 dias")],['0',T("Todo o período")]],String(managerDays));period.setAttribute('aria-label',T("Período do relatório"));
    const body=box('manager-report');period.onchange=()=>{managerDays=Number(period.value);render()};
    p.append(box('toolbar',field(T("Período"),period),btn(T("Atualizar"),()=>{managerReport=null;render()},'outlined')),body);
    const key=S.space+':'+S.lastRevision+':'+managerDays;
    function draw(report){
      if(!owner()||!body.isConnected&&body.parentNode!==p)return;
      const t=report.totals||{},pct=n=>n==null?'—':Math.round(Number(n))+'%',hours=n=>n==null?'—':Number(n).toLocaleString(window.OrbisI18n.tag,{maximumFractionDigits:1})+' h',num=n=>Number(n||0).toLocaleString(window.OrbisI18n.tag);
      const stats=[[T("Tarefas"),num(t.tasks)],[T("Concluídas"),num(t.done)],[T("Em aberto"),num(t.open)],[T("Em atraso"),num(t.overdue)],[T("Taxa de conclusão"),pct(t.completionRate)],[T("Concluídas no período"),num(t.completedInPeriod)],[T("Tempo médio total"),hours(t.avgElapsedHours)],[T("Tempo médio em andamento"),hours(t.avgFlowHours)]];
      body.replaceChildren(box('grid manager-stats',...stats.map(([label,value])=>box('card manager-number',el('div','eyebrow',label),el('strong','',value)))),el('p','notice tiny',T("Contagens gerais refletem o quadro atual; o período filtra conclusões e tempos medidos. Tempo total mede criação até conclusão; tempo em andamento mede a primeira entrada em andamento até concluir. Não representa horas trabalhadas. Sem registro de tempo, aparece —.")));
      let members=(report.members||[]).slice().sort((a,b)=>Number(b.completedInPeriod||0)-Number(a.completedInPeriod||0)||profileName(a).localeCompare(profileName(b)));
      body.append(box('section-heading',el('h2','',T("Resultados por pessoa")),btn(T("Exportar CSV"),()=>{let rows=[[T("Pessoa"),T("Atribuídas"),T("Concluídas"),T("Em aberto"),T("Em atraso"),T("Concluídas no período (atribuídas)"),T("Concluídas pela pessoa"),T("Tempo total (h)"),T("Tempo em andamento (h)")],...members.map(m=>[m.name,m.assigned,m.done,m.open,m.overdue,m.completedInPeriod,m.completedBy,m.avgElapsedHours,m.avgFlowHours])];const safe=v=>{v=String(v??'');if(/^[=+@-]/.test(v))v="'"+v;return '"'+v.replace(/"/g,'""')+'"'};let blob=new Blob(['\ufeff'+rows.map(r=>r.map(safe).join(';')).join('\n')],{type:'text/csv;charset=utf-8'}),url=URL.createObjectURL(blob),a=el('a');a.href=url;a.download='orbis-relatorio.csv';a.click();setTimeout(()=>URL.revokeObjectURL(url),5000)},'outlined')));
      for(const [rank,m] of members.entries()){let bar=el('progress');bar.max=100;bar.value=Math.max(0,Math.min(100,Number(m.completionRate)||0));body.append(box('card manager-member',box('row',el('strong','dim','#'+(rank+1)),personBadge(m),el('span','chip',m.id==='unassigned'?T("Sem responsável"):roleLabel(m.role))),el('p','muted tiny',num(m.assigned)+T(" atribuídas · ")+num(m.done)+T(" concluídas · ")+num(m.open)+T(" abertas · ")+num(m.overdue)+T(" em atraso")),bar,el('p','muted tiny',pct(m.completionRate)+T(" concluídas · ")+num(m.completedInPeriod)+T(" atribuídas concluídas no período · ")+num(m.completedBy)+T(" concluídas pela pessoa")),el('p','muted tiny',T("Tempo total ")+hours(m.avgElapsedHours)+T(" · em andamento ")+hours(m.avgFlowHours))))}
      let daily=report.daily||[],max=Math.max(1,...daily.map(d=>Number(d.completed)||0));body.append(box('section-heading',el('h2','',T("Conclusões ao longo do tempo"))));
      let chart=box('card manager-chart');for(const d of daily){let b=box('manager-day'),fill=box('manager-bar');fill.style.height=(100*(Number(d.completed)||0)/max)+'%';b.title=d.date+': '+d.completed;b.append(fill,el('span','',String(d.completed)),el('small','',d.date.slice(-5)));chart.append(b)}body.append(daily.length?chart:empty(T("Ainda sem conclusões"),T("Os dados aparecerão conforme as tarefas forem concluídas.")));
    }
    if(managerReport?.key===key){draw(managerReport.data);return}
    body.append(empty(T("Carregando relatório…"),T("Consultando as tarefas deste espaço.")));
    if(!S.offline){const pending=managerRequest?.key===key?managerRequest.promise:request('manager_report',{query:{days:managerDays}});managerRequest={key,promise:pending};pending.then(data=>{if(!owner()||key!==S.space+':'+S.lastRevision+':'+managerDays)return;managerReport={key,data};draw(data)}).catch(e=>{if(body.isConnected)body.replaceChildren(empty(T("Relatório indisponível."),e.message))}).finally(()=>{if(managerRequest?.promise===pending)managerRequest=null})}
  }
  function renderTeam(p){
    const me=S.session.profile||{},space=S.data?.space?.name||T("Seu espaço");const actions=[btn(T("Meu perfil"),()=>profileDialog(),'outlined')];if(owner()&&canWrite())actions.push(btn(T("Identidade da empresa"),workspaceBrandDialog,'outlined'));
    if(isHost()){actions.push(btn(T("＋ Criar equipe"),()=>newSpace(true),'outlined'),btn(T("＋ Convidar"),()=>inviteDialog(),'primary'),btn(T("Participar de uma equipe"),joinTeamDialog,'outlined'));if(localInstance.teamSaved)actions.push(btn(T("Reabrir equipe salva"),guarded(rejoinSavedTeam),'outlined'),btn(T("Desconectar equipe salva"),guarded(disconnectTeam),'danger'))}else if(localInstance.team)actions.push(btn(T("Voltar ao meu workspace"),returnLocal,'outlined'));
    p.append(heading(T("Equipes."),T("Colabore em um espaço partilhado pela rede privada. Cada pessoa tem seu perfil e permissões."),T("ORGANIZAÇÃO / ")+space,actions));
    const roster=S.members,live=roster.filter(x=>x.active!==false);
    p.append(box('card team-summary',personBadge(me),box('grow',el('strong','',space),el('p','muted tiny',live.length+T(" membro(s) ativo(s) · ")+roleLabel(S.session.role))),el('span','chip',localInstance.team?T("Equipe conectada"):T("Rede local"))));
    p.append(box('section-heading',el('h2','',T("Membros")),btn(T("Atualizar"),guarded(async()=>{await refreshMembers(S.space,true);render()}),'outlined')));
    if(!roster.length)p.append(empty(T("Nenhum membro carregado."),T("A lista será atualizada quando houver conexão ao anfitrião.")));
    for(const m of roster){const assignments=active('tasks').filter(t=>t.assigneeId===m.id&&t.status!=='done').length;const name=profileName(m)+(m.id===me.id?T(" (você)"):'');p.append(box('card team-member',avatarNode(m),box('grow',el('strong','',name),el('p','muted tiny',[m.position,m.company,roleLabel(m.role)].filter(Boolean).join(' · ')+' · '+(m.active===false?T("Acesso revogado"):m.configured===false?T("Convite aguardando perfil"):T("Ativo"))+' · '+assignments+T(" tarefa(s) aberta(s)"))),m.active!==false&&isHost()&&m.role!=='owner'?btn(T("Revogar acesso"),guarded(()=>revokeMember(m)),'danger'):null))}
    p.append(box('card',el('h3','',T("Conexão da equipe")),el('p','muted tiny',T("O computador anfitrião armazena e sincroniza os dados. A equipe não precisa de conta externa, mas todos precisam ter acesso à rede privada do anfitrião. Códigos individuais podem ser revogados."))));
  }
  const tourKey='orbis_intro_tour_v1';
  function maybeTour(){if(!S.token||document.querySelector('dialog[open]'))return;try{if(localStorage.getItem(tourKey)==='done')return}catch{};showTour()}
  function showTour(){
    const steps=[
      [T("Bem-vindo ao Orbis"),T("Seu workspace, sem uma conta obrigatória. No menu lateral, alterne entre ferramentas e escolha um espaço de trabalho. No celular, toque em ☰ para abrir o menu."),'navigation'],
      [T("Monte sua própria tela"),T("Arraste uma ferramenta pelo menu lateral ou pelo puxador ⠿ até as bordas de um painel. Divida a tela em até quatro partes; arraste as divisórias para ajustar. O botão ＋ de cada painel também abre as opções de encaixe."),'dock'],
      [T("Organize o seu dia"),T("Crie tarefas com prioridade, horários e prazos. Veja os mesmos compromissos no calendário, mude o status no Kanban ou acompanhe o cronograma. Na equipe, atribua responsáveis."),'tasks'],
      [T("Guarde ideias e arquivos"),T("Crie notas, conecte referências ou arraste imagens em quadros visuais. O Chat recebe textos, imagens e arquivos originais; Arquivos mostra o espaço de armazenamento disponível."),'chat'],
      isHost()?[T("Conecte seus dispositivos"),T("Em Configurações, gere o código de pareamento para o Android ou convide membros de uma equipe. O computador anfitrião armazena os dados; mantenha-o ligado na mesma rede privada. A pasta central e os backups também ficam nas Configurações."),'team']:[T("Conectado ao anfitrião"),T("A conexão com o computador anfitrião mantém seus dados sincronizados na rede privada. No espaço de equipe, personalize seu nome e avatar; suas tarefas e mensagens identificam você."),'team']
    ];
    let index=0;
    function finish(){try{localStorage.setItem(tourKey,'done')}catch{};$('dialog').close()}
    function visual(kind){
      const preview=box('tour-visual');
      if(kind==='dock'){preview.classList.add('tour-docking');preview.append(box('tour-mini-nav',el('span','',T("⠿  Notas")),el('span','',T("⠿  Tarefas")),el('span','',T("⠿  Agenda"))),box('tour-mini-panels',box('tour-mini-panel',el('strong','',T("Notas")),el('span','tour-line'),el('span','tour-line short')),box('tour-mini-panel target',el('strong','',T("＋ Encaixar")),el('span','',T("Arraste aqui"))),box('tour-mini-panel',el('strong','',T("Calendário")),el('span','tour-line')),box('tour-mini-panel',el('strong','',T("Cronograma")),el('span','tour-line short'))));return preview}
      const labels={navigation:[T("⌂  Visão geral"),T("▤  Notas"),T("☑  Tarefas"),T("▦  Calendário")],tasks:[T("☑  Tarefas"),T("▥  Kanban"),T("▦  Calendário"),T("≋  Cronograma")],chat:[T("▤  Notas"),T("▧  Referências"),T("◫  Chat"),T("▱  Arquivos")],team:[T("◎  Equipes"),T("Aa  Perfil"),isHost()?T("▱  Armazenamento"):T("✓  Sincronização"), T("⚙  Configurações")]}[kind];
      preview.append(...labels.map((l,n)=>box('tour-tool'+(n===0?' selected':''),el('strong','',l))));return preview
    }
    function draw(){const [title,desc,kind]=steps[index],dots=box('tour-dots');for(let i=0;i<steps.length;i++)dots.append(el('span',i===index?'active':''));
      dialog(title,[box('tour-step',el('span','eyebrow',T("GUIA RÁPIDO · ")+(index+1)+' / '+steps.length),dots),visual(kind),el('p','tour-description',desc),box('tour-controls',btn(T("Pular tour"),finish,'subtle'),index?btn(T("Voltar"),()=>{index--;draw()},'outlined'):null,btn(index===steps.length-1?T("Concluir"):T("Próximo"),()=>{if(index===steps.length-1)finish();else{index++;draw()}},'primary'))],null,{kicker:T("ORBIS / PRIMEIRO ACESSO")});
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
    const useDefault=()=>{rememberStorageSetup();$('dialog').close();maybeTour();notify(T("Pasta padrão mantida. Você pode alterá-la nas Configurações."))};
    dialog(T("Onde deseja salvar seus dados?"),[el('p','notice',T("Bem-vindo ao Orbis! Escolha onde este computador armazenará suas notas, tarefas, conversas e arquivos originais.")),box('card setup-option',el('div','eyebrow',T("01 / PASTA LOCAL RECOMENDADA")),el('h3','',T("Neste computador")),el('div','token-result',info.path),Number.isFinite(free)?el('p','muted tiny',fmtSize(free)+T(" livres no disco")):el('p','muted tiny',T("Espaço livre não informado")),btn(T("Usar pasta padrão"),useDefault,'primary')),box('card setup-option',el('div','eyebrow',T("02 / LOCAL PERSONALIZADO")),el('h3','',T("Outra pasta ou NAS")),el('p','muted tiny',T("Escolha uma pasta existente e vazia em outro disco ou na rede. A mudança copia e verifica os dados, preserva a pasta original e exige reabrir o Orbis.")),btn(T("Escolher outra pasta…"),guarded(()=>centralStorageDialog(info)),'outlined')),box('card setup-option',el('div','eyebrow',T("03 / COLABORAR")),el('h3','',T("Entrar em uma equipe existente")),el('p','muted tiny',T("Se recebeu um convite, use o espaço que já está hospedado em outro computador. Seus dados locais ficam separados.")),btn(T("Entrar em equipe existente"),joinTeamDialog,'outlined')),el('p','muted tiny',T("Você pode fechar esta janela e decidir depois em Configurações. Sem escolha, o Orbis usa a pasta padrão e perguntará novamente na próxima abertura."))],null,{kicker:T("ORBIS / PRIMEIRA CONFIGURAÇÃO")});
    $('dialog-cancel').textContent=T("Decidir depois");
    const d=$('dialog');d.addEventListener('close',()=>{if(!d.open)maybeTour()},{once:true});
    return true;
  }
  async function centralStorageDialog(initialInfo=null){
    if(!isHost())throw Error(T("A configuração central é exclusiva do computador proprietário."));
    const endpoint='/orbis/storage',headers={'X-Orbis-Local':'1'};
    let info=initialInfo;
    if(!info){const r=await fetch(endpoint,{headers,cache:'no-store',credentials:'same-origin'});info=await r.json().catch(()=>({}));if(!r.ok)throw Error(info.error||T("Não foi possível consultar o armazenamento ativo."));}
    const folder=input('text','',T("Ex.: Z:\\Equipe"));folder.required=true;folder.setAttribute('aria-label',T("Pasta central existente"));
    const choose=btn(T("Escolher pasta…"),guarded(async()=>{const pick=await fetch(endpoint+'/select',{method:'POST',headers,cache:'no-store',credentials:'same-origin'});const choice=await pick.json().catch(()=>({}));if(!pick.ok)throw Error(choice.error||T("Não foi possível abrir o seletor de pastas. Informe o caminho manualmente."));if(typeof choice.folder==='string')folder.value=choice.folder}),'outlined');
    const consent=input('checkbox'),label=el('label','backup-consent');label.append(consent,el('span','',T("Entendo que os dados serão copiados para uma pasta OrbisData dentro do destino escolhido; o original será mantido e o serviço parará para reiniciar com a nova localização.")));
    dialog(T("Armazenamento central / NAS"),[el('p','notice',T("O computador anfitrião pode usar uma pasta do disco ou um compartilhamento NAS como armazenamento ativo das equipes. Isto não é um backup.")),box('card',el('div','eyebrow',T("LOCAL ATIVO")),el('div','token-result',info.path||T("Não informado")),el('p','muted tiny',info.external?T("Pasta central configurada"):T("Pasta padrão neste computador"))),field(T("Pasta central existente"),folder),choose,el('p','notice tiny',T("Use um único computador anfitrião para gravar no armazenamento. Não abra a mesma pasta OrbisData como servidor simultaneamente em outros PCs. Os clientes continuam conectando-se ao anfitrião pela rede privada.")),el('p','muted tiny',T("Conclua todos os envios antes de migrar. O destino precisa ser uma pasta existente, acessível e vazia. Se o NAS ficar indisponível, o Orbis não inicia com uma cópia local alternativa.")),label],async()=>{
      if(!folder.value.trim()||!consent.checked)throw Error(T("Escolha a pasta e confirme que entende a migração."));
      if(S.noteDirty||S.upload)throw Error(T("Salve sua nota e conclua os envios antes de migrar."));
      $('dialog-status').textContent=T("Copiando e verificando dados. Não feche o aplicativo…");
      const response=await fetch(endpoint,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({folder:folder.value.trim(),confirm:true}),cache:'no-store',credentials:'same-origin'});
      const data=await response.json().catch(()=>({}));if(!response.ok)throw Error(data.error||T("Não foi possível migrar o armazenamento."));
      rememberStorageSetup();clearInterval(S.poll);dialog(T("Armazenamento migrado"),[el('p','notice',T("A cópia foi verificada. Os dados originais foram preservados. Feche e reabra o Orbis para utilizar o novo armazenamento.")),el('div','token-result',data.path||T("Novo local configurado")),el('p','muted tiny',fmtSize(data.bytes)+' · '+(data.files||0)+T(" arquivos copiados"))],null,{kicker:T("ORBIS / ARMAZENAMENTO CENTRAL")});return false
    },{submit:T("Copiar e migrar"),kicker:T("ORBIS / ADMINISTRAÇÃO LOCAL")});
  }
  const hasQuickBrowser=()=>typeof window.MirandeskAndroid?.openInternalBrowser==='function';
  function quickBrowserURL(value){let text=String(value||'').trim();if(!text||text.length>2048)throw Error(T("Informe um endereço válido."));if(!/^[a-z][a-z0-9+.-]*:/i.test(text))text='https://'+text;
    let u;try{u=new URL(text)}catch{throw Error(T("Endereço inválido."))}if(!['https:','http:'].includes(u.protocol)||!u.hostname||u.username||u.password)throw Error(T("Use um endereço HTTP ou HTTPS sem credenciais."));return u.href
  }
  function openQuickURL(raw){
    const url=quickBrowserURL(raw);if(hasQuickBrowser()){if(window.MirandeskAndroid.openInternalBrowser(url)===false)throw Error(T("Não foi possível abrir o navegador rápido."));return}
    const a=el('a');a.href=url;a.target='_blank';a.rel='noopener noreferrer';a.referrerPolicy='no-referrer';document.body.append(a);a.click();a.remove()
  }
  function quickBrowserDialog(){
    const url=input('text','','https://exemplo.com');url.required=true;url.autofocus=true;url.maxLength=2048;const internal=hasQuickBrowser();
    dialog(internal?T("Navegador rápido"):T("Navegador externo"),[el('p','notice',internal?T("Abre em uma janela de navegador isolada do workspace."):T("Abre uma nova aba no navegador externo.")),field(T("Endereço"),url)],()=>openQuickURL(url.value),{submit:internal?T("Abrir navegador"):T("Abrir aba externa")})
  }
  function appendTextLinks(target,text){const re=/https?:\/\/[^\s<>"'\x60]+/gi;let at=0;
    for(const m of String(text).matchAll(re)){let raw=m[0].replace(/[.,;!?)}\]]+$/,'');target.append(document.createTextNode(text.slice(at,m.index)));try{quickBrowserURL(raw);target.append(btn(raw,guarded(()=>openQuickURL(raw)),'md-link',hasQuickBrowser()?T("Abrir no navegador rápido: ")+raw:T("Abrir no navegador externo: ")+raw))}catch{target.append(document.createTextNode(raw))}at=m.index+raw.length}
    target.append(document.createTextNode(text.slice(at)))
  }
  function languageCard(){
    const choice=select([['en','English'],['pt','Português (Brasil)'],['fr','Français'],['es','Español']],window.OrbisI18n.code);choice.setAttribute('aria-label',T('Idioma'));
    choice.onchange=()=>{if(S.upload||recording||[...noteDrafts.values()].some(r=>!r.durable)||S.chatDraft||S.aiDraft){notify(T('Conclua o envio ou salve os rascunhos antes de trocar o idioma.'));choice.value=window.OrbisI18n.code;return}
      if(window.OrbisI18n.setLocale(choice.value))location.reload();else{notify(T('Não foi possível guardar a preferência neste aparelho.'));choice.value=window.OrbisI18n.code}};
    return box('card',el('h3','',T('Idioma')),el('p','muted tiny',T('A alteração do idioma recarrega o aplicativo.')),field(T('Idioma'),choice))
  }
  let settingsTopic='general';
  function openSettingsTopics(fields,kicker,brand){
    fields.push(languageCard());
    const groups=[
      ['general',T("Geral"),/^(Mirandesk|Orbis) ·|^Sessão$|^Idioma$/],
      ['profile',T("Equipe e perfil"),/^(Equipe e perfil|Identidade da empresa)$/],
      ['appearance',T("Aparência"),/^Aparência$/],
      ['layout',T("Layout e perfis"),/^Perfis de tela$/],
      ['access',T("Acessos e permissões"),/^Permissões de espaço$/],
      ['workspace',T("Espaços e armazenamento"),/^(Espaços de trabalho|Armazenamento|Armazenamento central \/ NAS|Backup local \/ Google Drive)$/],
      ['sync',T("Sincronização e equipes"),/^(Sincronização local|Equipe vinculada|Equipe remota)$/],
      ['updates',T("Atualizações"),/^(Atualizações|Windows|Android)$/],
      ['browser',T("Navegador"),/^(Navegador rápido|Navegador externo)$/],
      ['ai',T("Inteligência artificial"),/^(IA local \/ ponte|IA opcional)$/],
      ['about',T("Sobre"),/^Sobre$/]
    ];
    fields.push(box('card',el('h3','',T("Perfis de tela")),el('p','muted tiny',T("Salve disposições de painéis com nomes diferentes e restaure-as quando quiser.")),btn(T("Gerenciar perfis de tela"),guarded(layoutPresetDialog),'outlined')));
    fields.push(box('card',el('h3','',hasQuickBrowser()?T("Navegador rápido"):T("Navegador externo")),el('p','muted tiny',hasQuickBrowser()?T("Abra uma página na janela isolada, sem compartilhar o ambiente do workspace."):T("Abra uma página externa em uma nova aba.")),btn(hasQuickBrowser()?T("Abrir navegador rápido"):T("Abrir navegador externo"),quickBrowserDialog,'outlined')));
    fields.push(box('card',el('h3','',T("Sobre")),el('p','',brand),el('p','muted',T("Criado por Erike Miranda"))));
    const activeGroups=groups.map(([id,label,match])=>({id,label,cards:fields.filter(card=>(card.querySelector('h3')?.textContent===T('Idioma')?id==='general':match.test(window.OrbisI18n.source(card.querySelector('h3')?.textContent||''))))})).filter(g=>g.cards.length);
    const assigned=new Set(activeGroups.flatMap(g=>g.cards));const other=fields.filter(card=>!assigned.has(card));
    if(other.length)activeGroups.splice(activeGroups.length-1,0,{id:'other',label:T("Outros"),cards:other});
    const nav=box('settings-topics');nav.setAttribute('role','tablist');nav.setAttribute('aria-label',T("Tópicos das configurações"));nav.setAttribute('aria-orientation','vertical');
    const compact=select(activeGroups.map(g=>[g.id,g.label]));compact.className='settings-compact';compact.setAttribute('aria-label',T("Tópico das configurações"));
    const content=box('settings-content'),tabs=new Map(),panes=new Map();
    function choose(id,focus=false){if(!tabs.has(id))id=activeGroups[0].id;settingsTopic=id;compact.value=id;
      for(const [key,button] of tabs){const on=key===id;button.classList.toggle('active',on);button.setAttribute('aria-selected',String(on));button.tabIndex=on?0:-1;panes.get(key).hidden=!on}
      content.scrollTop=0;if(focus)tabs.get(id).focus({preventScroll:true})
    }
    for(const [index,g] of activeGroups.entries()){
      const tab=btn(g.label,()=>choose(g.id),'settings-topic');const svg=document.createElementNS('http://www.w3.org/2000/svg','svg'),path=document.createElementNS(svg.namespaceURI,'path'),paths={"general":"M2 9 10 2 18 9 M4 9v9h4v-6h4v6h4V9","profile":"M7 6a3 3 0 1 0 6 0 3 3 0 0 0-6 0 M4 18v-4l3-3h6l3 3v4","appearance":"M2 3h16v14H2z M3 15l4-5 3 3 3-3 4 5 M13 7h1","layout":"M2 2h16v16H2z M2 7h16 M8 7v11","access":"M4 9h12v9H4z M6 9V5l2-2h4l2 2v4 M10 12v3","workspace":"M2 5h6l2 2h8v10H2z M2 10h16","sync":"M4 5h12l-3-3 M16 5l-3 3 M16 15H4l3-3 M4 15l3 3","updates":"M17 8V3l-4 3 M17 8a7 7 0 1 1-4-5","browser":"M10 2a8 8 0 1 0 0 16 8 8 0 1 0 0-16 M2 10h16 M10 2c-4 4-4 12 0 16 M10 2c4 4 4 12 0 16","ai":"M10 1l2 6 7 3-7 2-2 7-2-7-7-2 7-3z","about":"M10 2a8 8 0 1 0 0 16 8 8 0 1 0 0-16 M10 9v6 M10 5v1","other":"M4 10h1 M10 10h1 M16 10h1"};svg.setAttribute('viewBox','0 0 20 20');svg.setAttribute('aria-hidden','true');svg.classList.add('settings-topic-icon');path.setAttribute('d',paths[g.id]||paths.other);svg.append(path);tab.prepend(svg);tab.id='settings-tab-'+g.id;tab.setAttribute('role','tab');tab.setAttribute('aria-controls','settings-pane-'+g.id);
      tab.addEventListener('keydown',e=>{const keys=['ArrowUp','ArrowDown','ArrowLeft','ArrowRight','Home','End'];if(!keys.includes(e.key))return;e.preventDefault();let i=e.key==='Home'?0:e.key==='End'?activeGroups.length-1:(index+(['ArrowUp','ArrowLeft'].includes(e.key)?-1:1)+activeGroups.length)%activeGroups.length;choose(activeGroups[i].id,true)});
      const pane=box('settings-pane',...g.cards);pane.id='settings-pane-'+g.id;pane.setAttribute('role','tabpanel');pane.setAttribute('aria-labelledby',tab.id);pane.tabIndex=0;nav.append(tab);content.append(pane);tabs.set(g.id,tab);panes.set(g.id,pane)
    }
    compact.onchange=()=>choose(compact.value);choose(settingsTopic);
    dialog(T("Configurações"),[box('settings-layout',nav,compact,content)],null,{kicker,settings:true})
  }
  function settings(){let fields=[box('card',el('h3','',T("Orbis · Interface web")),el('p','muted tiny',T("Layout modular com até quatro ferramentas."))),box('card',el('h3','',T("Equipe e perfil")),el('p','muted tiny',T("Perfil pessoal, membros, convites e tarefas atribuídas.")),btn(T("Meu perfil"),()=>profileDialog(),'outlined'),btn(T("Equipes"),()=>{$('dialog').close();navigate('team')},'primary')),appearanceCard(),box('card',el('h3','',T("Sessão")),el('p','muted tiny',T("Acesso: ")+(owner()?T("Proprietário"):S.session?.role==='read'?T("Somente leitura"):T("Leitura e edição"))))];
    if(isLoopback())fields.splice(1,0,box('card',el('h3','',T("Atualizações")),el('p','muted tiny',updateLabels[desktopRelease?.status||'offline']),btn(T("Verificar atualizações"),desktopUpdateDialog,'primary')));
    if(owner()){
      fields.push(box('card',el('h3','',T("Identidade da empresa")),el('p','muted tiny',T("Nome e logo compartilhados com os membros deste espaço.")),btn(T("Personalizar empresa"),workspaceBrandDialog,'outlined')));
      fields.push(box('card',el('h3','',T("Permissões de espaço")),el('p','muted tiny',T("Crie códigos separados para colaboradores ou assistentes. Cada código acessa somente o espaço escolhido.")),btn(T("Gerenciar acessos"),guarded(accessTokens),'outlined')));
      fields.push(box('card',el('h3','',T("Espaços de trabalho")),el('p','muted tiny',T("Só é possível remover um espaço não padrão e vazio. Nenhum arquivo será apagado automaticamente.")),btn(T("Remover espaço vazio"),()=>deleteSpaceDialog(),'outlined')));fields.push(box('card',el('h3','',T("Armazenamento")),el('p','muted tiny',T("Limite do aplicativo; não é a capacidade integral do seu disco.")),btn(T("Configurar cota"),quotaDialog,'outlined')));
      fields.push(box('card',el('h3','',T("IA local / ponte")),el('p','muted tiny',T("Crie um código exclusivo para a ponte Ollama que roda no seu PC. Não dá acesso aos espaços.")),btn(T("Criar código da ponte"),bridgeDialog,'outlined')));
    }
    if(isHost())fields.push(box('card',el('h3','',T("Sincronização local")),el('p','muted tiny',T("Conecte o aplicativo Android pela mesma rede Wi-Fi. O computador guarda os dados e deve permanecer ligado com o Orbis aberto.")),btn(T("Gerar código de pareamento"),guarded(pairingDialog),'primary'),el('p','muted tiny',T("O servidor pode continuar em execução mesmo após fechar a janela. Para desligá-lo e desconectar o celular:")),btn(T("Encerrar servidor local"),guarded(stopLocalServer),'outlined'),el('p','muted tiny',"Orbis · Windows 2.0.6")));
    if(isHost())fields.push(box('card',el('h3','',T("Armazenamento central / NAS")),el('p','muted tiny',T("Escolha a pasta ativa onde o anfitrião mantém os dados. Migração verificada, sem apagar o original.")),btn(T("Configurar armazenamento central"),guarded(()=>centralStorageDialog()),'outlined')));
    if(isHost())fields.push(box('card',el('h3','',T("Backup local / Google Drive")),el('p','muted tiny',T("Crie uma cópia manual em uma pasta do computador, inclusive uma pasta sincronizada pelo Google Drive.")),btn(T("Criar backup"),guarded(backupDialog),'outlined')));
    else if(window.MirandeskAndroid)fields.push(box('card',el('h3','',T("Sincronização local")),el('p','muted tiny',T("Conectado ao workspace do seu computador. Para sincronizar, o computador precisa estar ligado, com o Orbis aberto, e na mesma rede Wi-Fi. As últimas notas, tarefas e agenda sincronizadas podem ser consultadas offline; novas alterações precisam de conexão. Backups em pasta Google Drive são criados somente no computador.")),...(window.MirandeskAndroid.changePairing?[btn(T("Trocar de computador"),()=>window.MirandeskAndroid.changePairing(),'outlined')]:[])));
    if(isHost()&&localInstance.teamSaved)fields.push(box('card',el('h3','',T("Equipe vinculada")),btn(T("Reabrir equipe salva"),guarded(rejoinSavedTeam),'outlined'),btn(T("Desconectar equipe salva"),guarded(disconnectTeam),'danger')));
    if(localInstance.team)fields.push(box('card',el('h3','',T("Equipe remota")),el('p','muted tiny',T("Este espaço pertence ao anfitrião. Seus dados pessoais permanecem no Orbis local.")),btn(T("Voltar ao meu workspace"),returnLocal,'outlined')));
    if(window.MirandeskAndroid)fields.push(box('card',el('h3','','Android'),el('p','muted tiny',"Orbis · Android"),...(window.MirandeskAndroid.checkPublicUpdate||window.MirandeskAndroid.checkForUpdate?[btn(T("Verificar atualizações"),()=>{if(window.MirandeskAndroid.checkPublicUpdate)window.MirandeskAndroid.checkPublicUpdate();else window.MirandeskAndroid.checkForUpdate(S.token)},'primary')]:[])));
    fields.push(box('card',el('h3','',T("IA opcional")),el('p','muted tiny',T("Todo o restante do Orbis funciona sem usar IA.")),btn(T("Abrir chat de IA"),()=>{$('dialog').close();navigate('ai')},'outlined')));
    openSettingsTopics(fields,T("ORBIS / CONTROLE LOCAL"),'Orbis')
  }
  function deleteSpaceDialog(){let sp=select(S.session.spaces.map(x=>[x.id,x.name]),S.space);dialog(T("Remover espaço vazio"),[field(T("Espaço"),sp),el('p','notice',T("O servidor recusará a remoção se houver dados ativos, arquivos na lixeira ou envios em andamento. A ação não apaga conteúdo existente."))],async()=>{if(!confirm(T("Remover definitivamente o espaço vazio ")+sp.options[sp.selectedIndex].text+'?'))return false;let was=S.space===sp.value;await request('space_delete',{method:'POST',space:'',body:{spaceId:sp.value,confirm:true}});await refreshSession();if(was){S.space='';S.data=null;S.lastRevision=-1;if(S.session.spaces.length)await changeSpace(S.session.spaces[0].id)}render();notify(T("Espaço removido."))},{submit:T("Remover")})}
  function quotaDialog(){let st=S.storage||{},quota=input('number',Math.round((st.quotaBytes||60*2**30)/2**30)),warn=input('number',Math.round((st.warningBytes||15*2**30)/2**30));quota.min=1;warn.min=0;dialog(T("Cota alocada"),[field(T("Limite do aplicativo (GiB)"),quota),field(T("Limite de alerta / espaço livre (GiB)"),warn),el('p','notice tiny',T("A cota é específica do Orbis. O alerta não apaga arquivos. O disco do computador também tem seus próprios limites."))],async()=>{await request('storage_config',{method:'POST',space:'',body:{quotaBytes:Number(quota.value)*2**30,warningBytes:Number(warn.value)*2**30}});await refreshSession();render();notify(T("Cota atualizada."))})}
  async function accessTokens(){let r=await request('space_tokens',{space:''}),tokens=Array.isArray(r)?r:r.tokens||[];let f=[btn(T("＋ Criar código"),tokenDialog,'primary')];for(let t of tokens.filter(t=>!t.revokedAt)){f.push(row(box('grow',el('strong','',t.label||T("Código")),el('small','',(t.role||'')+' / '+(S.session.spaces.find(s=>s.id===t.spaceId)?.name||T("Ponte local")))),btn(T("Revogar"),async()=>{if(!confirm(T("Revogar este código agora?")))return;await guarded(async()=>{await request('space_token_revoke',{method:'POST',space:'',body:{id:t.id}});await accessTokens()})()},'danger')))}if(tokens.length===0)f.push(el('p','muted',T("Nenhum código adicional.")));dialog(T("Códigos de acesso"),f,null)}
  function tokenDialog(){let sp=select(S.session.spaces.map(s=>[s.id,s.name]),S.space),role=select([['read',T("Somente leitura")],['write',T("Leitura e edição")]],'read'),label=input('text','',T("Ex.: Colaborador"));dialog(T("Novo código privado"),[field(T("Espaço"),sp),field(T("Permissões"),role),field(T("Identificação"),label)],async()=>{let r=await request('space_token',{method:'POST',space:'',body:{spaceId:sp.value,role:role.value,label:label.value.trim()}});showToken(T("Código do espaço"),r.token);return false},{submit:T("Gerar")})}
  function bridgeDialog(){let label=input('text',T("Meu PC"));dialog(T("Código da ponte local"),[field(T("Identificação"),label),el('p','notice tiny',T("Este código serve apenas para enviar respostas do Ollama a solicitações de IA autorizadas. Insira no aplicativo/ponte no seu computador."))],async()=>{let r=await request('bridge_token',{method:'POST',space:'',body:{label:label.value.trim()}});showToken(T("Código da ponte"),r.token);return false},{submit:T("Gerar")})}
  function showToken(title,token){dialog(title,[el('p','notice',T("Guarde este código em local seguro. Ele só aparece uma vez.")),el('div','token-result',token),btn(T("Copiar código"),guarded(async()=>{await navigator.clipboard.writeText(token);notify(T("Copiado."))}),'outlined')],null)}
  // Notes / bidirectional links / text editor; no interpreted HTML from stored data.
  async function newNote(){if(!canWrite())return;const space=S.space;if(S.noteDirty)scheduleNoteDrafts(0);S.noteDirty=false;dockBodies.delete('notes');let r=noteAutoEnabled(space)?await guarded(async()=>mutate('note',{id:normalId(),title:T("Nova nota"),body:'',links:[]}))():await createLocalNote(space);if(S.space!==space)return;if(r){S.noteId=r.item?.id||active('notes').at(-1)?.id||'';S.noteDirty=false;dockBodies.delete('notes');navigate('notes');render();setTimeout(()=>document.querySelector('.note-title')?.select(),20)}}
  function openNote(id){if(S.noteDirty)scheduleNoteDrafts(0);S.noteId=id;S.noteDirty=noteDrafts.has(draftKey(S.space,id));dockBodies.delete('notes');navigate('notes');render()}
  function renderNotes(p){const space=S.space,linkable=active('notes');let all=editorNotes(space);if(!all.some(n=>n.id===S.noteId))S.noteId=all[0]?.id||'';let current=all.find(n=>n.id===S.noteId);
    p.append(heading(T("Notas."),T("Ideias, conhecimento e referências conectadas."),T("ESCREVER / MARKDOWN"),[btn(T("Rede de notas"),()=>navigate('graph'),'outlined'),writeBtn(T("＋ Nova nota"),newNote)]));
    let search=input('search',S.notesQuery,T("Buscar notas…"));search.oninput=()=>{S.notesQuery=search.value;fillList()};let sidebar=box('split-list notes-sidebar'),list=box('notes-list-items');sidebar.append(search,list);
    const noteView=n=>{const live=find('notes',n.id)||n,r=noteDrafts.get(draftKey(space,n.id));return {record:live,value:r?.value||live,draft:r}};
    const matches=n=>{const {value}=noteView(n),q=S.notesQuery.toLowerCase();return !q||((value.title||'')+' '+(value.body||'')).toLowerCase().includes(q)};
    const excerpt=body=>String(body||'').slice(0,1000).replace(/\s+/g,' ').trim().slice(0,115)||T("Sem conteúdo");
    const noteRows=new Map();function showRow(row,n){const {record,value,draft}=noteView(n);row.querySelector('.note-list-title').textContent=value.title||T("Sem título");row.querySelector('.note-list-preview').textContent=excerpt(value.body);row.querySelector('.note-list-meta').textContent=draft?T("Rascunho local"):fmtDate(record.updatedAt)}
    function fillList(){const top=sidebar.scrollTop,left=list.scrollLeft;noteRows.clear();list.replaceChildren(...all.filter(matches).sort((a,b)=>(b.updatedAt||'').localeCompare(a.updatedAt||'')).map(n=>{let row=btn('',()=>openNote(n.id),'listing note-list-item'+(n.id===current?.id?' active':''));row.dataset.noteId=n.id;noteRows.set(n.id,row);row.append(el('strong','note-list-title'),el('small','note-list-preview'),el('small','note-list-meta'));showRow(row,n);return motionCard(row,'note:'+n.id)}));if(!list.children.length)list.append(el('p','dim tiny',T("Nenhuma nota.")));sidebar.scrollTop=top;list.scrollLeft=left}
    function updateRow(id){const n=all.find(x=>x.id===id);if(!n)return;const row=noteRows.get(id);if(row&&matches(n))showRow(row,n);else if(row||matches(n))fillList()}
    noteListRefresh={space,valid:()=>list.isConnected,update:updateRow};fillList();
    if(!current){p.append(box('split',sidebar,empty(T("Seu caderno começa aqui."),T("Crie uma nota e conecte-a com outras."),writeBtn(T("＋ Nova nota"),newNote))));return}
    const key=draftKey(space,current.id),draft=noteDrafts.get(key);noteBases.set(key,draft?.base||noteSnapshot(current));S.noteDirty=!!draft;
    const value=draft?.value||current;let title=input('text',value.title||'',T("Título"));title.className='note-title';title.maxLength=240;let body=textarea(value.body||'',T("Escreva em Markdown. Use [[Nome da nota]] para vincular."));body.className='note-body';body.maxLength=262144;let links=new Set(value.links||[]),preview=el('div','markdown'),editor=box('editor');
    const markDirty=()=>{const found=extractLinks(body.value,linkable);found.forEach(id=>{if(links.size<300)links.add(id)});editNoteDraft(space,current.id,current,{title:title.value.trim()||T("Sem título"),body:body.value,links:[...links]});status.textContent=draftStatus(noteDrafts.get(key),space);updateRow(current.id)};
    title.oninput=body.oninput=markDirty;title.disabled=body.disabled=!['owner','write'].includes(S.session?.role);
    const writeable=['owner','write'].includes(S.session?.role),status=el('span','muted tiny note-save-status',draftStatus(draft,space)),saveSlot=box('note-manual-save'),save=writeBtn(T("Salvar agora"),guarded(()=>{markDirty();saveNoteNow(space,current.id)})),recoverCopy=writeBtn(T("Salvar cópia"),guarded(()=>saveRecoveredCopy(space,current.id)),'outlined');recoverCopy.classList.add('note-recovery-copy');recoverCopy.hidden=!draft?.conflict;
    const auto=input('checkbox');auto.checked=noteAutoEnabled(space);auto.setAttribute('aria-label',T("Salvar automaticamente"));const autoToggle=el('label','note-auto-toggle');autoToggle.append(auto,el('span','note-auto-full',T("Salvar automaticamente")),el('span','note-auto-short',T("Auto salvar")));autoToggle.hidden=!writeable;
    function modeUI(){const on=noteAutoEnabled(space);auto.checked=on;auto.disabled=notePostingSpace===space;if(on||!writeable)saveSlot.replaceChildren();else saveSlot.replaceChildren(save);status.textContent=draftStatus(noteDrafts.get(key),space);const r=noteDrafts.get(key);save.disabled=!canWrite()||!r||!!r.conflict||!!r.sending}
    auto.addEventListener('note-mode-refresh',modeUI);auto.onchange=()=>{const on=auto.checked;if(S.space===space&&setNoteAuto(space,on)){if(on){for(const r of noteDrafts.values())if(r.space===space)r.error=false;scheduleNoteDrafts(80)}else scheduleNoteDrafts(0)}modeUI()};modeUI();
    let linkContainer=box('note-links');function showLinks(){linkContainer.replaceChildren(...[...links].map(id=>find('notes',id)).filter(n=>n&&!n.deletedAt).map(n=>box('pill',btn(n.title,()=>openNote(n.id),'subtle'),canWrite()?btn('×',()=>{links.delete(n.id);markDirty();showLinks()},'subtle',T("Remover vínculo")):null)));if(!linkContainer.children.length)linkContainer.append(el('span','dim tiny',T("Nenhuma nota vinculada.")))}showLinks();
    let backlink=all.filter(n=>n.id!==current.id&&((n.links||[]).includes(current.id)||extractLinks(n.body||'',all).includes(current.id)));let previewing=false;let switchMode=btn(T("Visualizar"),()=>{previewing=!previewing;body.hidden=previewing;preview.hidden=!previewing;switchMode.textContent=previewing?T("Editar"):T("Visualizar");if(previewing)markdownInto(preview,body.value,all)},'outlined');preview.hidden=true;
    const linkBtn=writeBtn(T("Vincular nota"),()=>{if(links.size>=300){notify(T("Limite de 300 vínculos por nota."));return}let others=linkable.filter(n=>n.id!==current.id&&!links.has(n.id));if(!others.length){notify(T("Crie outra nota para vincular."));return}let s=select(others.map(n=>[n.id,n.title]));dialog(T("Vincular nota"),[field(T("Nota relacionada"),s)],()=>{links.add(s.value);markDirty();showLinks()})},'outlined'),trashBtn=writeBtn(T("Lixeira"),guarded(async()=>{const pending=noteDrafts.get(key);if(pending?.localNew){if(confirm(T("Descartar esta nota local, que ainda não foi enviada?"))){deleteNoteDraft(pending);S.noteId='';dockBodies.delete('notes');render()}return}if(pending){notify(T("Salve o rascunho ou salve uma cópia antes de mover a nota."));return}if(confirm(T("Mover esta nota para a lixeira?"))){S.noteDirty=false;await mutate('note',{id:current.id},'delete');S.noteId='';dockBodies.delete('notes');render()}}),'subtle'),noteMore=select([['',T("Ações…")],['preview',T("Visualizar")],['link',T("Vincular nota")],['trash',T("Lixeira")]],'');noteMore.className='note-more';noteMore.setAttribute('aria-label',T("Ações da nota"));const noteActions=new Map([['preview',switchMode],['link',linkBtn],['trash',trashBtn]]);for(const button of noteActions.values())button.classList.add('note-secondary');function refreshNoteActions(){for(const option of noteMore.options){const button=noteActions.get(option.value);if(button){option.disabled=button.disabled;option.textContent=button.textContent}}}refreshNoteActions();noteMore.onchange=()=>{const button=noteActions.get(noteMore.value);noteMore.value='';if(button&&!button.disabled)button.click();refreshNoteActions()};
    const linksArea=el('details','note-links-area');linksArea.append(el('summary','',T("Vínculos e referências")),el('div','small-label',T("VÍNCULOS")),linkContainer,el('div','small-label',T("REFERÊNCIAS RECEBIDAS")),backlink.length?box('note-links',...backlink.map(n=>btn(n.title,()=>openNote(n.id),'pill'))):el('p','dim tiny',T("Nenhuma nota aponta para esta nota.")));
    linksArea.open=(noteLinksOpen.get(key)??false);requestAnimationFrame(()=>{if(!linksArea.isConnected)return;if(!noteLinksOpen.has(key))linksArea.open=p.clientWidth>680});linksArea.querySelector('summary').addEventListener('click',()=>setTimeout(()=>{if(linksArea.isConnected)noteLinksOpen.set(key,linksArea.open)},0));
    editor.append(title,box('actions note-editor-toolbar',box('note-mode-row',autoToggle,saveSlot,recoverCopy),status,box('note-tool-row',switchMode,linkBtn,trashBtn,noteMore)),body,preview,linksArea);
    const trashed=(S.data.notes||[]).filter(n=>n.deletedAt);if(trashed.length)editor.append(btn(T("Lixeira de notas (")+trashed.length+')',()=>dialog(T("Restaurar notas"),trashed.map(n=>row(box('grow',el('strong','',n.title)),writeBtn(T("Restaurar"),guarded(async()=>{await mutate('note',{id:n.id},'restore');$('dialog').close()}),'outlined'))),null),'subtle'));
    p.append(box('split',sidebar,editor));p.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='s'&&writeable){e.preventDefault();markDirty();if(noteAutoEnabled(space))scheduleNoteDrafts(0);else if(!save.disabled)saveNoteNow(space,current.id)}}
  }
  function extractLinks(body,notes){return [...body.matchAll(/\[\[([^\]]+)\]\]/g)].map(m=>notes.find(n=>n.title.toLowerCase()===m[1].trim().toLowerCase()||n.id===m[1])?.id).filter(Boolean)}
  function markdownInto(target,body,notes){target.replaceChildren();let code=false,block;for(let line of String(body).split('\n')){if(line.startsWith('```')){if(!code){block=el('pre','');target.append(block)}code=!code;continue}if(code){block.append(document.createTextNode(line+'\n'));continue}
      const heading=line.match(/^(#{1,6})\s+(.+)/), bullet=line.match(/^\s*[-*+]\s+(.+)/);let n=el(heading?(heading[1].length===1?'h2':'h3'):'div');let text=heading?heading[2]:bullet?'• '+bullet[1]:line;const re=/(\[\[[^\]]+\]\]|\*\*[^*]+\*\*|`[^`]+`)/g;let last=0;for(let m of text.matchAll(re)){appendTextLinks(n,text.slice(last,m.index));let t=m[0];if(t.startsWith('[[')){let match=notes.find(a=>a.id===t.slice(2,-2)||a.title.toLowerCase()===t.slice(2,-2).toLowerCase());n.append(match?btn(match.title,()=>openNote(match.id),'md-link'):el('span','dim',t))}else n.append(el(t.startsWith('**')?'strong':'code','',t.startsWith('**')?t.slice(2,-2):t.slice(1,-1)));last=m.index+t.length}appendTextLinks(n,text.slice(last)||'\u00a0');target.append(n)}}
  function renderGraph(p){const notes=active('notes');p.append(heading(T("Rede de notas."),T("Veja as conexões entre as suas ideias. Clique em um nó para abrir."),T("CONHECIMENTO / GRAFO"),[btn(T("Voltar às notas"),()=>navigate('notes'),'outlined')]));let search=input('search',S.graphQuery,T("Filtrar notas…")),viewport=box('graph'),world=box('graph-world'),label=el('div','graph-label',notes.length+T(" nós"));viewport.append(world,label);let pan=S.graphPan;const apply=()=>{world.style.transform='translate('+pan.x+'px,'+pan.y+'px) scale('+pan.k+')';label.textContent=notes.length+T(" nós · ")+Math.round(pan.k*100)+'%'};function draw(){world.replaceChildren();let selected=notes.filter(n=>(n.title||'').toLowerCase().includes(S.graphQuery.toLowerCase()));let map={};const radius=Math.max(65,Math.min(1300,selected.length*28));let center={x:radius+100,y:radius+70};selected.forEach((n,i)=>{let a=i/Math.max(1,selected.length)*Math.PI*2-Math.PI/2;map[n.id]={x:selected.length===1?200:center.x+Math.cos(a)*radius,y:selected.length===1?140:center.y+Math.sin(a)*radius}});
      let svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('width','3000');svg.setAttribute('height','3000');world.append(svg);let edges=new Set();for(let n of selected)for(let id of new Set([...(n.links||[]),...extractLinks(n.body||'',notes)])){if(!map[id]||id===n.id)continue;let edge=[n.id,id].sort().join('/');if(edges.has(edge))continue;edges.add(edge);let l=document.createElementNS(svg.namespaceURI,'line');l.setAttribute('x1',map[n.id].x);l.setAttribute('y1',map[n.id].y);l.setAttribute('x2',map[id].x);l.setAttribute('y2',map[id].y);l.setAttribute('stroke','#686868');l.setAttribute('stroke-width','1.5');svg.append(l)}
      for(let n of selected){let b=btn(n.title||T("Sem título"),()=>openNote(n.id),'graph-node');b.style.left=map[n.id].x+'px';b.style.top=map[n.id].y+'px';world.append(b)}if(!selected.length)world.append(el('p','dim',T("Nenhuma nota.")));apply()}
    search.oninput=()=>{S.graphQuery=search.value;draw()};p.append(box('toolbar',search,btn('−',()=>{pan.k=Math.max(.15,pan.k*.8);apply()},'outlined',T("Diminuir zoom")),btn('＋',()=>{pan.k=Math.min(4,pan.k*1.25);apply()},'outlined',T("Aumentar zoom")),btn(T("Centralizar"),()=>{Object.assign(pan,{x:30,y:30,k:1});apply()},'outlined')),viewport);attachPan(viewport,pan,apply,'.graph-node');draw()}
  function attachPan(viewport,pan,apply,excluded){let drag=null;viewport.addEventListener('pointerdown',e=>{if(e.target.closest(excluded||'.canvas-item')||e.button!==0)return;drag={x:e.clientX-pan.x,y:e.clientY-pan.y};viewport.setPointerCapture(e.pointerId)});viewport.addEventListener('pointermove',e=>{if(drag){pan.x=e.clientX-drag.x;pan.y=e.clientY-drag.y;apply()}});const end=()=>{drag=null};viewport.addEventListener('pointerup',end);viewport.addEventListener('pointercancel',end);viewport.addEventListener('wheel',e=>{e.preventDefault();let r=viewport.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top,old=pan.k;pan.k=Math.min(4,Math.max(.15,pan.k*Math.exp(-e.deltaY*.0015)));pan.x=x-(x-pan.x)*pan.k/old;pan.y=y-(y-pan.y)*pan.k/old;apply()},{passive:false})}
  // Tasks, Kanban, calendar and timeline are views of the same underlying task records.
  const displayColumnTitle=c=>({todo:'A fazer',doing:'Em andamento',done:'Concluído'}[c.id]===c.title&&c.id===c.kind)?T(c.title):c.title;
  const kanbanColumns=()=>Array.isArray(S.data?.kanbanColumns)&&S.data.kanbanColumns.length?S.data.kanbanColumns:Object.entries(statusNames).map(([id,title])=>({id,title,kind:id}));
  const taskColumn=(t,columns=kanbanColumns())=>columns.find(c=>c.id===t.kanbanColumnId)||columns.find(c=>c.id===t.status)||columns.find(c=>c.kind===t.status)||columns[0];
  const defaultColumn=kind=>kanbanColumns().find(c=>c.id===kind&&c.kind===kind)||kanbanColumns().find(c=>c.kind===kind);
  const canConfigureKanban=()=>canWrite()&&(owner()||S.data?.space?.kind!=='team');
  function kanbanManager(){
    if(!canConfigureKanban())return;
    const original=kanbanColumns().map(c=>({...c}));let draft=original.map(c=>({...c})),moves={};
    const list=box('kanban-config-list');
    const newTitle=input('text','',T("Ex.: Backlog, Sprint ou Revisão"));newTitle.setAttribute('aria-label',T("Nome da nova coluna"));newTitle.maxLength=160;
    const newKind=select(Object.entries(statusNames),'todo');newKind.setAttribute('aria-label',T("Categoria da nova coluna"));
    function draw(){
      list.replaceChildren(...draft.map((c,index)=>{
        const count=(S.data.tasks||[]).filter(t=>taskColumn(t,original)?.id===c.id||moves[taskColumn(t,original)?.id]===c.id).length;
        const title=input('text',c.title);title.maxLength=160;title.setAttribute('aria-label',T("Nome da coluna ")+(index+1));title.oninput=()=>c.title=title.value;
        const up=btn('↑',()=>{[draft[index-1],draft[index]]=[draft[index],draft[index-1]];draw()},'outlined',T("Mover coluna ")+c.title+T(" para cima"));up.disabled=index===0;
        const down=btn('↓',()=>{[draft[index],draft[index+1]]=[draft[index+1],draft[index]];draw()},'outlined',T("Mover coluna ")+c.title+T(" para baixo"));down.disabled=index===draft.length-1;
        const same=draft.filter(x=>x.id!==c.id&&x.kind===c.kind);
        const dest=select(same.map(x=>[x.id,x.title]),same[0]?.id);dest.setAttribute('aria-label',T("Destino dos cartões de ")+c.title);
        const remove=btn(T("Remover"),()=>{if(!same.length)return;let replacement=dest.value;if(!draft.some(x=>x.id===replacement&&x.kind===c.kind))return;if(count&&!confirm(T("Mover ")+count+T(" cartão(ões) de ")+c.title+T(" para ")+draft.find(x=>x.id===replacement).title+T(" e remover a coluna?")))return;for(let k of Object.keys(moves))if(moves[k]===c.id)moves[k]=replacement;if(original.some(x=>x.id===c.id))moves[c.id]=replacement;draft=draft.filter(x=>x.id!==c.id);draw()},'danger',T("Remover coluna ")+c.title);remove.disabled=!same.length;
        return box('card kanban-config-row',field(T("Nome da coluna"),title),box('kanban-config-meta',el('span','chip',statusNames[c.kind]),el('span','muted tiny',count+T(" cartão(ões)")),up,down),same.length?field(T("Mover cartões para, ao remover"),dest):el('p','muted tiny',T("Mantenha ao menos uma coluna nesta categoria.")),remove)
      }));
    }
    function add(){let title=newTitle.value.trim();if(!title){notify(T("Informe o nome da nova coluna."));return}if(draft.length>=60){notify(T("Limite de 60 colunas."));return}draft.push({id:normalId(),title,kind:newKind.value});newTitle.value='';draw()}
    draw();dialog(T("Configurar colunas"),[el('p','notice',T("Personalize os nomes e a ordem do quadro. A categoria define o ciclo da tarefa (a fazer, em andamento, concluído). Remover uma coluna move seus cartões, sem concluir tarefas por acidente.")),list,box('card',el('h3','',T("Nova coluna")),field(T("Nome da nova coluna"),newTitle),field(T("Categoria"),newKind),btn(T("Adicionar coluna"),add,'outlined'))],async()=>{
      let columns=draft.map(c=>({...c,title:c.title.trim()}));if(columns.some(c=>!c.title))throw Error(T("Preencha o nome de todas as colunas."));if(!Object.keys(statusNames).every(kind=>columns.some(c=>c.kind===kind)))throw Error(T("Mantenha ao menos uma coluna de cada categoria."));const sp=S.space;
      await request('kanban_columns',{method:'POST',space:sp,body:{columns,moves,expectedColumns:original}});if(sp===S.space){await reload();render()}notify(T("Colunas salvas."));
    },{submit:T("Salvar colunas"),kicker:T("ORBIS / KANBAN")});
  }
  function taskDialog(task={},defaults={}){if(!canWrite()){dialog(task.title||T("Tarefa"),[el('p','mono',task.description||T("Sem descrição")),el('p','muted',statusNames[task.status]+' · '+(task.dueDate?taskWhen(task.dueDate,task.dueTime):T("Sem prazo"))),taskPeople(task)],null);return;}let t={status:'todo',priority:'normal',recurrence:'none',...defaults,...task},title=input('text',t.title||'',T("O que precisa ser feito?"));title.required=true;title.autofocus=true;let desc=textarea(t.description||'',T("Detalhes")),st=select(kanbanColumns().map(c=>[c.id,c.title+' · '+statusNames[c.kind]]),taskColumn(t)?.id),prio=select(Object.entries(prioNames),t.priority),start=input('date',t.startDate||''),due=input('date',t.dueDate||''),startTime=input('time',t.startTime||''),dueTime=input('time',t.dueTime||''),proj=input('text',t.project||'',T("Ex.: Meu projeto")),rec=select([['none',T("Não repetir")],['daily',T("Diariamente")],['weekly',T("Semanalmente")],['monthly',T("Mensalmente")]],t.recurrence||'none'),note=select([['',T("Sem nota")],...active('notes').map(n=>[n.id,n.title])],t.noteId||''),parent=select([['',T("Sem tarefa-pai")],...active('tasks').filter(x=>x.id!==t.id&&x.parentId!==t.id).map(x=>[x.id,x.title])],t.parentId||'');
    const candidates=S.members.filter(m=>m.active!==false&&['owner','write'].includes(m.role));if(t.assigneeId&&!candidates.some(m=>m.id===t.assigneeId))candidates.push({id:t.assigneeId,name:(t.assigneeName||member(t.assigneeId)?.name||T("Membro"))+T(" (inativo)")});
    const assignee=select([['',T("Sem responsável")],...candidates.map(m=>[m.id,profileName(m)])],t.assigneeId||'');assignee.setAttribute('aria-label',T("Responsável"));
    dialog(t.id?T("Editar tarefa"):T("Nova tarefa"),[field(T("Título"),title),field(T("Descrição"),desc),field(T("Responsável"),assignee),t.id?taskPeople(t):null,box('dialog-grid',field(T("Coluna do Kanban"),st),field(T("Prioridade"),prio),field(T("Data de início"),start),field(T("Hora de início (opcional)"),startTime),field(T("Data do prazo"),due),field(T("Hora do prazo (opcional)"),dueTime),field(T("Projeto"),proj),field(T("Recorrência"),rec),field(T("Nota relacionada"),note),field(T("Tarefa-pai"),parent)),t.id?box('actions',writeBtn(T("＋ Subtarefa"),()=>taskDialog({},{parentId:t.id,project:t.project}),'outlined'),writeBtn(T("Mover à lixeira"),guarded(async()=>{if(confirm(T("Mover esta tarefa para a lixeira?"))){await mutate('task',{id:t.id},'delete');$('dialog').close();render()}}),'danger')):null].filter(Boolean),async()=>{if(start.value&&due.value&&start.value>due.value)throw new Error(T("O prazo deve ser igual ou posterior ao início."));if((startTime.value&&!start.value)||(dueTime.value&&!due.value))throw new Error(T("Escolha a data correspondente ao horário."));if(start.value&&start.value===due.value&&startTime.value&&dueTime.value&&dueTime.value<startTime.value)throw new Error(T("O horário do prazo não pode ser anterior ao início."));await saveTask({...t,id:t.id||normalId(),title:title.value.trim(),description:desc.value,status:kanbanColumns().find(c=>c.id===st.value)?.kind||'todo',kanbanColumnId:st.value,priority:prio.value,startDate:start.value,dueDate:due.value,startTime:startTime.value,dueTime:dueTime.value,project:proj.value.trim(),recurrence:rec.value,noteId:note.value,parentId:parent.value,assigneeId:assignee.value,order:t.order??nextOrder()},task.status,true);render();notify(T("Tarefa salva."))})}
  const nextOrder=()=>Math.min(1e9,Math.max(0,...active('tasks').map(t=>Number(t.order)||0))+1);
  const nextZ=id=>Math.min(1e6,Math.max(0,...active('boardItems').filter(i=>i.boardId===id).map(i=>Number(i.z)||0))+1);
  async function saveTask(item,oldStatus,edited=false){
    if(item.status==='done'&&oldStatus!=='done'){const sp=S.space;await request('task_complete',{method:'POST',space:sp,body:{id:item.id,...(edited?{item}: {})}});if(sp===S.space)await reload();try{window.MirandeskAndroid?.refreshTasksWidget?.()}catch{}return}
    await mutate('task',item)
  }
  function taskRow(t){const ch=input('checkbox');ch.checked=t.status==='done';ch.disabled=!canWrite();ch.setAttribute('aria-label',T("Concluir ")+t.title);ch.onchange=guarded(async()=>{let status=ch.checked?'done':'todo';await saveTask({...t,status,kanbanColumnId:defaultColumn(status)?.id||status},t.status,true)});let note=find('notes',t.noteId),parent=find('tasks',t.parentId);let detail=[t.project,parent?T("Subtarefa de ")+parent.title:'',t.startDate&&t.startTime?T("Início ")+taskWhen(t.startDate,t.startTime):'',t.dueDate?T("Prazo ")+taskWhen(t.dueDate,t.dueTime):'',t.recurrence!=='none'&&t.recurrence?T("Recorrente"):'',note?T("Nota: ")+note.title:''].filter(Boolean).join(' · ');return motionCard(row(ch,box('grow',el('strong',t.status==='done'?'dim':'',t.title),el('small','',detail||T("Sem prazo")),taskPeople(t)),el('span','chip '+(t.priority==='high'?'high':''),prioNames[t.priority]||'Normal'),el('span','chip '+(t.status==='done'?'done':''),statusNames[t.status]||T("A fazer")),box('actions',note?btn(T("Nota"),()=>openNote(note.id),'subtle'):null,btn(T("Editar"),()=>taskDialog(t),'outlined'))),'task:'+t.id)}
  function filteredTasks(){let q=S.taskQuery.trim().toLowerCase();return active('tasks').filter(t=>((t.title||'')+' '+(t.description||'')+' '+(t.project||'')+' '+(t.assigneeName||'')+' '+(t.createdByName||'')).toLowerCase().includes(q)&&(S.taskFilter==='all'||t.status===S.taskFilter||S.taskFilter==='open'&&t.status!=='done')).sort((a,b)=>Number(a.order||0)-Number(b.order||0))}
  function renderTasks(p){p.append(heading(T("Tarefas."),T("Prazos, prioridades, projetos e próximos passos."),T("ORGANIZAÇÃO / LISTAS"),[writeBtn(T("＋ Nova tarefa"),()=>taskDialog())]));let q=input('search',S.taskQuery,T("Buscar tarefas ou projetos…")),filter=select([['all',T("Todas")],['open',T("Abertas")],...Object.entries(statusNames)],S.taskFilter),list=box('filetable');let repaint=()=>{let tasks=filteredTasks();list.replaceChildren(...(tasks.length?tasks.map(taskRow):[empty(T("Nenhuma tarefa aqui."),T("Ajuste os filtros ou crie uma tarefa."),writeBtn(T("Criar tarefa"),()=>taskDialog(),'outlined'))]))};q.oninput=()=>{S.taskQuery=q.value;repaint()};filter.onchange=()=>{S.taskFilter=filter.value;repaint()};p.append(box('toolbar',q,filter),list);repaint();let trash=(S.data.tasks||[]).filter(t=>t.deletedAt);if(trash.length)p.append(btn(T("Lixeira de tarefas (")+trash.length+')',()=>dialog(T("Restaurar tarefas"),trash.map(t=>row(box('grow',el('strong','',t.title)),writeBtn(T("Restaurar"),guarded(async()=>{await mutate('task',{id:t.id},'restore');$('dialog').close()}),'outlined'))),null),'subtle'))}
  const kanbanPastels=[["rose", T("Rosa")], ["peach", T("Pêssego")], ["butter", T("Amarelo")], ["mint", T("Menta")], ["sky", T("Azul")], ["lilac", T("Lilás")], ["sand", T("Areia")], ["sage", T("Sálvia")], ["coral", T("Coral")], ["lavender", T("Lavanda")], ["aqua", T("Água")], ["grey", T("Cinza")]];
  const kanbanColorKey=id=>S.data?.kanbanColumnColors?.[id]||'default';
  function kanbanColorPicker(id,title){
    if(!owner()||!canWrite())return;
    const scope=S.space;let selected=kanbanColorKey(id);
    const nameField=input('text',title);nameField.required=true;nameField.maxLength=160;
    nameField.setAttribute('aria-label',T("Nome da coluna"));
    function valid(){if(scope!==S.space||!owner()||!canWrite())throw Error(T("Espaço ou acesso alterado."))}
    const swatches=[['default',T("Padrão")],...kanbanPastels].map(([color,name])=>{
      const b=btn(name,()=>{selected=color;for(const node of swatches)node.setAttribute('aria-pressed',String(node.dataset.pastel===color))},'kanban-pastel-swatch',T("Cor ")+name);
      b.dataset.pastel=color;b.setAttribute('aria-pressed',String(color===selected));return b
    });
    const fields=[field(T("Nome da coluna"),nameField),el('p','muted tiny',T("Escolha uma cor pastel para toda a coluna.")),box('kanban-pastel-palette',...swatches)];
    const original=kanbanColumns().map(c=>({...c})),column=original.find(c=>c.id===id);
    const same=original.filter(c=>c.id!==id&&c.kind===column?.kind);
    const remove=btn(T("Excluir coluna"),guarded(async()=>{
      valid();if(!same.length)return;
      const destination=dest.value;
      if(!same.some(c=>c.id===destination))throw Error(T("Escolha uma coluna de destino."));
      if(!confirm(T("Excluir a coluna “")+title+T("”? Todos os cartões nela (inclusive os arquivados) serão preservados na coluna de destino.")))return;
      await request('kanban_columns',{method:'POST',space:scope,body:{columns:original.filter(c=>c.id!==id),moves:{[id]:destination},expectedColumns:original}});
      if(scope===S.space){$('dialog').close();await reload();render();notify(T("Coluna excluída. Cartões preservados."))}
    }),'danger');
    const dest=select(same.map(c=>[c.id,displayColumnTitle(c)]),same[0]?.id);dest.setAttribute('aria-label',T("Mover cartões para"));
    remove.disabled=!same.length;
    fields.push(same.length?field(T("Mover cartões para, ao excluir"),dest):el('p','muted tiny',T("Mantenha pelo menos uma coluna de cada categoria.")),remove);
    dialog(T("Editar coluna"),fields,async()=>{
      valid();const renamed=nameField.value.trim();if(!renamed)throw Error(T("Informe o nome da coluna."));
      await request('kanban_column_color',{method:'POST',space:scope,body:{columnId:id,color:selected,title:renamed,expectedTitle:title}});
      if(scope===S.space){await reload();render();notify(T("Coluna salva."))}
    },{kicker:T("KANBAN / APARÊNCIA"),submit:T("Salvar coluna")});
  }
  function kanbanHeaderTitle(id,title){
    const h=el('h3');
    if(owner()&&canWrite())h.append(btn(title,()=>kanbanColorPicker(id,title),'kanban-color-title',T("Cor da coluna ")+title));
    else h.textContent=title;
    return h
  }
  function applyKanbanPastel(col,id){
    const key=kanbanColorKey(id);
    if(kanbanPastels.some(([color])=>color===key))col.dataset.pastel=key;
  }
  function renderKanban(p){
    const columns=kanbanColumns();
    p.append(heading(T("Kanban."),T("Arraste cartões entre as etapas ou altere a coluna."),T("ORGANIZAÇÃO / QUADRO"),[writeBtn(T("＋ Cartão"),()=>taskDialog()),(()=>{let b=btn(T("Configurar colunas"),kanbanManager,'outlined');b.disabled=!canConfigureKanban();return b})()]));
    const wrap=box('kanban');
    const move=(t,target)=>saveTask({...t,status:target.kind,kanbanColumnId:target.id},t.status,true);
    for(const [index,c] of columns.entries()){
      const ts=active('tasks').filter(t=>taskColumn(t,columns)?.id===c.id).sort((a,b)=>Number(a.order||0)-Number(b.order||0));
      const col=box('kanban-col',box('kanban-head',box('',kanbanHeaderTitle(c.id,displayColumnTitle(c)),el('small','dim',ts.length+T(" cartões · ")+statusNames[c.kind])),writeBtn('＋',()=>taskDialog({},{status:c.kind,kanbanColumnId:c.id}),'icon',T("Adicionar cartão em ")+c.title)));col.dataset.column=c.id;applyKanbanPastel(col,c.id);
      col.ondragover=e=>{if(canWrite()){e.preventDefault();col.classList.add('drag-over')}};col.ondragleave=()=>col.classList.remove('drag-over');
      col.ondrop=guarded(async e=>{e.preventDefault();col.classList.remove('drag-over');let t=find('tasks',e.dataTransfer.getData('text/plain'));if(t&&taskColumn(t,columns)?.id!==c.id&&canWrite())await move(t,c)});
      for(const t of ts){let card=box('kanban-card',el('h3','',t.title),el('small','',[(t.project||''),t.dueDate?taskWhen(t.dueDate,t.dueTime):T("Sem prazo")].filter(Boolean).join(' · ')),el('span','chip',prioNames[t.priority]||'Normal'),taskPeople(t));motionCard(card,'task:'+t.id);card.draggable=canWrite();card.ondragstart=e=>{e.dataTransfer.setData('text/plain',t.id);e.dataTransfer.effectAllowed='move'};card.onclick=e=>{if(e.target===card||e.target===card.firstElementChild)taskDialog(t)};let next=columns[(index+1)%columns.length];card.append(box('actions',btn(T("Editar"),()=>taskDialog(t),'subtle'),writeBtn(T("Mover →"),guarded(()=>move(t,next)),'outlined',T("Mover para ")+next.title)));col.append(card)}wrap.append(col)
    }p.append(wrap)
  }
  function datetimeLocal(s){if(!s)return '';let d=new Date(s);if(isNaN(d))return s.slice(0,16);return localDate(d)+'T'+String(d.getHours()).padStart(2,'0')+':'+String(d.getMinutes()).padStart(2,'0')}
  function eventDialog(ev={},date=today()){let title=input('text',ev.title||'',T("Título"));title.required=true;let start=input('datetime-local',datetimeLocal(ev.start)||date+'T09:00'),end=input('datetime-local',datetimeLocal(ev.end)||date+'T10:00'),desc=textarea(ev.notes||'',T("Anotações")),t=select([['',T("Sem tarefa")],...active('tasks').map(a=>[a.id,a.title])],ev.taskId||''),n=select([['',T("Sem nota")],...active('notes').map(a=>[a.id,a.title])],ev.noteId||'');dialog(ev.id?T("Editar evento"):T("Novo evento"),[field(T("Título"),title),field(T("Início"),start),field(T("Fim"),end),field(T("Notas"),desc),field(T("Tarefa"),t),field(T("Nota"),n),ev.id?writeBtn(T("Mover à lixeira"),guarded(async()=>{if(confirm(T("Mover evento para a lixeira?"))){await mutate('event',{id:ev.id},'delete');$('dialog').close();render()}}),'danger'):null].filter(Boolean),async()=>{if(!start.value||!end.value||end.value<start.value)throw new Error(T("Selecione um intervalo válido."));await mutate('event',{...ev,id:ev.id||normalId(),title:title.value.trim(),start:new Date(start.value).toISOString(),end:new Date(end.value).toISOString(),notes:desc.value,taskId:t.value,noteId:n.value});render()})}
  function renderCalendar(p){let mode=S.calendarMode,d=S.calendarDate;let start=new Date(d);if(mode==='month'){start.setDate(1);start.setDate(1-start.getDay())}else if(mode==='week'){start.setDate(start.getDate()-start.getDay())}let total=mode==='month'?42:mode==='week'?7:1;let month=d.toLocaleDateString(window.OrbisI18n.tag,{month:'long',year:'numeric'});p.append(heading(T("Calendário."),T("Organize eventos e os prazos das suas tarefas."),T("TEMPO / AGENDA"),[writeBtn(T("＋ Evento"),()=>eventDialog({},localDate(d)))]));let shift=n=>{if(mode==='month'){d.setDate(1);d.setMonth(d.getMonth()+n)}else d.setDate(d.getDate()+n*(mode==='week'?7:1));render()};let datePick=input('date',localDate(d));datePick.onchange=()=>{S.calendarDate=new Date(datePick.value+'T12:00:00');render()};p.append(box('toolbar',btn('‹',()=>shift(-1),'outlined',T("Período anterior")),btn(T("Hoje"),()=>{S.calendarDate=new Date();render()},'outlined'),btn('›',()=>shift(1),'outlined',T("Próximo período")),el('strong','',mode==='month'?month:fmtDate(localDate(d))),datePick,box('top-spacer'),...['day','week','month'].map((v,i)=>btn([T("Dia"),T("Semana"),T("Mês")][i],()=>{S.calendarMode=v;render()},'pill'+(mode===v?' active':'')))));let grid=box('calendar-grid '+mode);if(mode!=='day')[T("DOM"),T("SEG"),T("TER"),T("QUA"),T("QUI"),T("SEX"),T("SÁB")].forEach(v=>grid.append(el('div','weekday',v)));for(let i=0;i<total;i++){let cd=new Date(start);cd.setDate(start.getDate()+i);let key=localDate(cd),tasks=active('tasks').filter(t=>t.dueDate===key||t.startDate===key),events=active('events').filter(e=>{let s=localDate(new Date(e.start)),end=localDate(new Date(e.end));return s<=key&&key<=end});let cell=box('calendar-cell '+mode+(cd.getMonth()!==d.getMonth()&&mode==='month'?' outside':'')+(key===today()?' today':''),box('cal-day',el('span','date',mode==='day'?fmtDate(key):cd.getDate()),writeBtn('＋',()=>eventDialog({},key),'icon',T("Criar evento em ")+fmtDate(key))));events.sort((a,b)=>a.start.localeCompare(b.start)).forEach(ev=>cell.append(btn((mode==='month'?'':new Date(ev.start).toLocaleTimeString(window.OrbisI18n.tag,{hour:'2-digit',minute:'2-digit'})+' ')+ev.title,()=>eventDialog(ev),'cal-entry')));tasks.forEach(t=>{let times=t.startDate===key&&t.dueDate===key&&t.startTime&&t.dueTime?t.startTime+'–'+t.dueTime:t.dueDate===key?t.dueTime:t.startTime;let b=btn((t.status==='done'?'✓ ':'☑ ')+(times?times+' ':'')+t.title,()=>taskDialog(t),'cal-entry task');b.title=(times?times+' · ':'')+t.title;cell.append(b)});grid.append(cell)}p.append(grid)}
  function renderTimeline(p){const task=active('tasks'),scheduled=task.filter(t=>t.startDate||t.dueDate),undated=task.filter(t=>!t.startDate&&!t.dueDate);p.append(heading(T("Cronograma."),T("Acompanhe etapas e duração de cada tarefa."),T("TEMPO / LINHA DO TEMPO"),[writeBtn(T("＋ Tarefa"),()=>taskDialog())]));let zoom=select([['21',T("Compacto")],['31','Normal'],['54',T("Detalhado")]],String(S.timelineZoom));zoom.onchange=()=>{S.timelineZoom=Number(zoom.value);render()};p.append(box('toolbar',field(T("Escala"),zoom)));if(!scheduled.length){p.append(empty(T("Sem datas programadas."),T("Defina início e prazo nas tarefas para visualizar o cronograma."),writeBtn(T("Criar tarefa"),()=>taskDialog())))}else{let min=scheduled.reduce((a,t)=>[a,t.startDate||t.dueDate].sort()[0],today()),max=scheduled.reduce((a,t)=>[a,t.dueDate||t.startDate].sort().at(-1),today());let days=Math.min(366,Math.max(14,difference(max,min)+1));let wrap=box('timeline-scroll'),inner=box('timeline-inner');let w=S.timelineZoom;inner.style.width=(200+days*w)+'px';let head=box('tl-head');head.style.gridTemplateColumns='200px repeat('+days+','+w+'px)';head.append(el('div','tl-label',T("Tarefa / dia")));for(let i=0;i<days;i++){let date=new Date(min+'T12:00:00');date.setDate(date.getDate()+i);head.append(el('div','tl-cell',date.getDate()+'/'+(date.getMonth()+1)))}inner.append(head);for(let t of scheduled){let r=box('tl-row');r.style.gridTemplateColumns='200px repeat('+days+','+w+'px)';let label=btn(t.title,()=>taskDialog(t),'tl-label');label.style.gridRow='1';label.style.gridColumn='1';r.append(label);for(let i=0;i<days;i++){let c=el('div','tl-cell');c.style.gridRow='1';c.style.gridColumn=String(i+2);r.append(c)}let a=Math.max(0,difference(t.startDate||t.dueDate,min)),b=Math.min(days-1,difference(t.dueDate||t.startDate,min));if(a<days&&b>=a){let bar=btn(t.title,()=>taskDialog(t),'tl-bar '+(t.status==='done'?'done':''));bar.title=t.title+' · '+taskWhen(t.startDate,t.startTime)+' → '+taskWhen(t.dueDate,t.dueTime);bar.style.gridRow='1';bar.style.gridColumn=(a+2)+' / '+(b+3);r.append(bar)}inner.append(r)}wrap.append(inner);p.append(wrap,el('p','notice tiny',days===366?T("Janela de até 366 dias; altere as datas para visualizar períodos posteriores."):T("Arraste horizontalmente para navegar pelo período.")))}if(undated.length){p.append(box('section-heading',el('h2','',T("Sem data"))),box('card',...undated.map(taskRow)))}}
  // Resumable originals: bounded 4 MiB chunks, SHA-256 before/after network, no recompression.
  const CHUNK=4*1024*1024;
  async function hashFile(file,onProgress,signal){let h=new StreamSHA256();for(let offset=0;offset<file.size;offset+=CHUNK){if(signal?.aborted)throw new DOMException(T("Pausado"),'AbortError');let part=new Uint8Array(await file.slice(offset,Math.min(offset+CHUNK,file.size)).arrayBuffer());h.update(part);onProgress?.(Math.min(1,(offset+part.length)/file.size))}return h.hex()}
  async function hashBlob(blob){let h=new StreamSHA256();h.update(new Uint8Array(await blob.arrayBuffer()));return h.hex()}
  function promptFiles(cb,board=false){if(!canWrite())return notify(T("Este acesso é somente leitura."));let i=$(board?'board-input':'file-input');i.value='';i.onchange=()=>{const files=[...i.files];if(files.length)guarded(cb)(files)};i.click()}
  async function uploadFiles(files,folder='',onFile,channelId=''){if(!canWrite())throw Error(T("Apenas leitura."));if(S.upload)throw Error(T("Aguarde ou pause o envio atual."));let sp=S.space,ctrl=new AbortController();S.upload={controller:ctrl,sp};let out=[];$('upload-progress').hidden=false;try{for(let f of files){if(ctrl.signal.aborted)throw new DOMException(T("Pausado"),'AbortError');$('upload-name').textContent=f.name;$('upload-detail').textContent=T("Verificando arquivo original · ")+fmtSize(f.size);$('upload-bar').value=0;let sha=await hashFile(f,v=>$('upload-bar').value=v*.13,ctrl.signal);let totalChunks=Math.max(1,Math.ceil(f.size/CHUNK));let meta={filename:f.name,mime:f.type||'application/octet-stream',bytes:f.size,chunkSize:CHUNK,totalChunks,sha256:sha,folderId:folder||'',...(channelId?{channelId}:{})};
        let st=await request('upload_start',{method:'POST',space:sp,body:meta,signal:ctrl.signal});let up=st.uploadId,chunkSize=st.chunkSize||CHUNK;if(!up&&st.file){out.push(st.file);if(onFile)await onFile(st.file);continue}if(!up)throw Error(T("O servidor não retornou a identificação do envio."));S.upload.id=up;let received=new Set((st.received||[]).map(Number));totalChunks=Math.max(1,Math.ceil(f.size/chunkSize));for(let n=0;n<totalChunks;n++){if(ctrl.signal.aborted)throw new DOMException(T("Pausado"),'AbortError');if(!received.has(n)){let piece=f.slice(n*chunkSize,Math.min((n+1)*chunkSize,f.size));let ph=await hashBlob(piece);await request('upload_chunk',{method:'POST',space:sp,raw:true,body:piece,headers:{'Content-Type':'application/octet-stream','X-Content-SHA256':ph},query:{uploadId:up,index:n},signal:ctrl.signal})}$('upload-bar').value=.13+.85*(n+1)/totalChunks;$('upload-detail').textContent=T("Enviando parte ")+(n+1)+T(" de ")+totalChunks+' · '+fmtSize(f.size)}
        $('upload-detail').textContent=T("Validando SHA-256 completo…");let done=await request('upload_finish',{method:'POST',space:sp,body:{uploadId:up},signal:ctrl.signal});if(!done.file)throw Error(T("O servidor não confirmou o arquivo."));if(done.file.sha256&&done.file.sha256.toLowerCase()!==sha.toLowerCase())throw Error(T("Hash original divergente."));out.push(done.file);$('upload-bar').value=1;if(onFile)await onFile(done.file);
      }notify(out.length+T(" arquivo(s) enviado(s) sem alteração."));return out;
    }catch(e){if(e.name==='AbortError')notify(T("Envio pausado. Selecione o mesmo arquivo para retomar as partes já enviadas."));else notify(e.message+T(" Selecione o mesmo arquivo para retomar."));return out}finally{S.upload=null;$('upload-progress').hidden=true;if(sp===S.space){await refreshSession().catch(()=>{});await reload()}}}
  $('upload-cancel').onclick=()=>S.upload?.controller.abort();
  async function getFileBlob(f,inline=false,sp=S.space){let res=await request('download',{raw:true,space:sp,query:{id:f.id,...(inline?{inline:'1'}:{})}});return await res.blob()}
  async function getObjectURL(f,inline=true){let sp=S.space,key=sp+':'+f.id+':'+f.updatedAt+':'+inline;if(S.urls.has(key))return S.urls.get(key);let b=await getFileBlob(f,inline,sp);let u=URL.createObjectURL(b);if(sp!==S.space||!find('files',f.id)){URL.revokeObjectURL(u);throw Error(T("Espaço alterado."))}S.urls.set(key,u);return u}
  async function downloadFile(f){if(!f||f.deletedAt)throw Error(T("Arquivo indisponível."));if(window.MirandeskAndroid?.downloadFile){window.MirandeskAndroid.downloadFile(S.space,f.id,f.filename,S.token);notify(T("Preparando o download do original…"));return}
    // Stream directly to a chosen path when the browser allows it. Fallback blobs are bounded to save memory.
    if(window.showSaveFilePicker){try{let handle=await window.showSaveFilePicker({suggestedName:f.filename});let stream=await handle.createWritable();try{let r=await request('download',{raw:true,query:{id:f.id}});let rd=r.body.getReader(),h=new StreamSHA256(),bytes=0;while(true){let part=await rd.read();if(part.done)break;h.update(part.value);bytes+=part.value.length;await stream.write(part.value)}if(bytes!==Number(f.bytes)||f.sha256&&h.hex()!==f.sha256.toLowerCase())throw Error(T("Download incompleto ou SHA-256 divergente."));await stream.close();notify(T("Arquivo original salvo."))}catch(e){await stream.abort().catch(()=>{});throw e}return}catch(e){if(e.name==='AbortError')return;if(e.name!=='SecurityError'&&e.name!=='NotAllowedError'&&e.name!=='TypeError')throw e}}
    if(f.bytes>512*1024*1024)throw Error(T("Este navegador não permite salvar arquivos grandes em fluxo. Use Chrome/Edge no PC ou o aplicativo Android."));
    let b=await getFileBlob(f,false);if(b.size!==Number(f.bytes))throw Error(T("Download incompleto."));if(f.sha256&&await hashFile(b)!==f.sha256.toLowerCase())throw Error(T("SHA-256 divergente."));let url=URL.createObjectURL(b),a=el('a');a.href=url;a.download=f.filename;a.rel='noopener';document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),30000);notify(T("Download original preparado."))
  }
  function childrenOf(id){return active('folders').filter(f=>(f.parentId||'')===id)}
  function folderSize(id,seen=new Set()){if(seen.has(id))return 0;seen.add(id);return active('files').filter(f=>(f.folderId||'')===id).reduce((a,b)=>a+(Number(b.bytes)||0),0)+childrenOf(id).reduce((a,b)=>a+folderSize(b.id,seen),0)}
  function folderPath(id){let path=[],seen=new Set();while(id&&!seen.has(id)){seen.add(id);let f=find('folders',id);if(!f)break;path.unshift(f);id=f.parentId||''}return path}
  function fileAction(action,f,extra={}){return request(action,{method:'POST',body:{id:f.id,...extra}}).then(async r=>{await refreshSession().catch(()=>{});await reload();render();return r})}
  function folderDlg(f){let name=input('text',f?.name||'',T("Nome da pasta"));name.required=true;dialog(f?T("Renomear pasta"):T("Nova pasta"),[field(T("Nome"),name)],async()=>{await mutate('folder',{id:f?.id||normalId(),name:name.value.trim(),parentId:f?.parentId??S.fileFolder});render()})}
  function moveFile(f){let folders=active('folders').map(a=>[a.id,folderPath(a.id).map(x=>x.name).join(' / ')]);let to=select([['',T("/ Raiz")],...folders],f.folderId||'');dialog(T("Mover arquivo"),[el('p','muted tiny',f.filename),field(T("Destino"),to)],async()=>{await fileAction('file_move',f,{folderId:to.value});notify(T("Arquivo movido."))})}
  // Local, authenticated media playback. Never put access tokens in URLs or use
  // external media/rendering services. Only selected originals are decoded.
  const mediaMime=f=>String(f?.mime||'').toLowerCase().split(';')[0].trim();
  const mediaKind=f=>{const mime=mediaMime(f);return /^image\/(jpeg|png|webp|gif|bmp|avif)$/.test(mime)?'image':/^audio\/(mpeg|mp3|mp4|aac|m4a|x-m4a|ogg|opus|wav|x-wav|wave|webm|flac|x-flac|3gpp|amr)$/.test(mime)?'audio':/^video\/(mp4|webm|ogg|quicktime|x-m4v|3gpp)$/.test(mime)?'video':''};
  const mediaLimit={image:40*1024*1024,audio:30*1024*1024,video:100*1024*1024};
  const mediaEligible=f=>{const kind=mediaKind(f),bytes=Number(f?.bytes);return !!kind&&Number.isSafeInteger(bytes)&&bytes>0&&bytes<=mediaLimit[kind]&&/^[a-f0-9]{64}$/i.test(f.sha256||'')};
  const mediaClock=t=>{t=Number.isFinite(t)&&t>=0?Math.floor(t):0;return Math.floor(t/60)+':'+String(t%60).padStart(2,'0')};
  function mediaScope(f){const space=S.space,token=S.token;return {space,token,allowed:()=>{const n=find('files',f.id);return S.space===space&&S.token===token&&!!token&&!!n&&!n.deletedAt&&n.sha256===f.sha256&&n.mime===f.mime&&n.bytes===f.bytes}}}
  async function verifiedMedia(f,scope,signal){if(!scope.allowed()||!mediaEligible(f))throw Error(T("Arquivo indisponível ou acima do limite do leitor local."));const resp=await request('download',{raw:true,space:scope.space,query:{id:f.id},signal});const length=resp.headers.get('Content-Length');if(length&&Number(length)!==Number(f.bytes))throw Error(T("Tamanho do original divergente."));const reader=resp.body?.getReader();if(!reader)throw Error(T("Não foi possível ler o original."));const chunks=[],h=new StreamSHA256();let count=0;try{for(;;){const {done,value}=await reader.read();if(done)break;count+=value.byteLength;if(count>Number(f.bytes)||!scope.allowed())throw Error(T("Arquivo ou sessão alterados."));h.update(value);chunks.push(value)}}catch(e){await reader.cancel().catch(()=>{});throw e}if(count!==Number(f.bytes)||h.hex()!==f.sha256.toLowerCase()||!scope.allowed())throw Error(T("Original incompleto, alterado ou acesso revogado."));return new Blob(chunks,{type:mediaMime(f)})}
  let activeInlineAudio=null,mediaViewer=null;
  function stopInlineAudio(){activeInlineAudio?.cleanup()}
  function closeMediaViewer(closeDialog=false){mediaViewer?.cleanup();if(closeDialog&&$('dialog').open&&$('dialog').classList.contains('media-dialog'))$('dialog').close()}
  function stopPrivateMedia(){stopInlineAudio();closeMediaViewer(true)}
  function prunePrivateMedia(checkDOM=false){pruneThumbs();if(activeInlineAudio&&(!activeInlineAudio.scope.allowed()||checkDOM&&!activeInlineAudio.root.isConnected))stopInlineAudio();if(mediaViewer&&!mediaViewer.scope.allowed())closeMediaViewer(true)}
  function inlineAudio(f,key){const scope=mediaScope(f);if(activeInlineAudio&&activeInlineAudio.key===key&&activeInlineAudio.scope.allowed())return activeInlineAudio.root;
    const root=box('inline-audio'),status=el('small','muted audio-status',T("Áudio · toque para carregar")),time=el('small','audio-time','0:00 / —'),seek=input('range','0');seek.min=0;seek.max=1000;seek.step=1;seek.disabled=true;seek.setAttribute('aria-label',T("Posição do áudio"));const wave=el('canvas','audio-wave');wave.width=144;wave.height=32;wave.setAttribute('aria-hidden','true');const play=btn('▶',guarded(toggle),'audio-play',T("Reproduzir áudio"));const rate=btn('1×',()=>{if(!session?.audio)return;session.audio.playbackRate=session.audio.playbackRate===1?1.5:session.audio.playbackRate===1.5?2:1;rate.textContent=session.audio.playbackRate+'×'},'outlined audio-rate',T("Velocidade de reprodução"));rate.disabled=true;const expand=btn(T("Ampliar"),()=>{const on=root.classList.toggle('audio-expanded');expand.textContent=on?T("Reduzir"):T("Ampliar");expand.setAttribute('aria-expanded',String(on));expand.setAttribute('aria-label',on?T("Reduzir áudio"):T("Ampliar áudio"));const parent=root.closest('#dialog');if(parent)parent.classList.toggle('media-expanded',on)},'outlined audio-expand',T("Ampliar áudio"));expand.setAttribute('aria-expanded','false');root.append(play,box('audio-track',box('audio-scrubber',wave,seek),box('audio-time-row',time,status)),rate,expand);let session=null;
    function draw(){const ctx=wave.getContext('2d');if(!ctx)return;const pct=session?.audio?.duration>0?session.audio.currentTime/session.audio.duration:0;ctx.clearRect(0,0,wave.width,wave.height);const style=getComputedStyle(root);ctx.fillStyle=style.getPropertyValue('--dim').trim()||'#777';const fill=style.getPropertyValue('--accent').trim()||style.getPropertyValue('--white').trim()||'#eee';if(session?.peaks){session.peaks.forEach((peak,i)=>{const x=i*3,h=Math.max(2,Math.round(peak*29));ctx.fillStyle=i/session.peaks.length<=pct?fill:style.getPropertyValue('--dim').trim()||'#777';ctx.fillRect(x,16-h/2,2,h)})}else{ctx.fillRect(0,15,144,2);ctx.fillStyle=fill;ctx.fillRect(0,14,144*pct,4)}}
    function sync(){const a=session?.audio;if(!a)return;const has=Number.isFinite(a.duration)&&a.duration>0;seek.disabled=!has;seek.value=has?String(Math.round(1000*a.currentTime/a.duration)):'0';time.textContent=mediaClock(a.currentTime)+' / '+(has?mediaClock(a.duration):'—');play.textContent=a.paused?'▶':'Ⅱ';play.setAttribute('aria-label',(a.paused?T("Reproduzir"):T("Pausar"))+T(" áudio"));draw()}
    seek.oninput=()=>{if(session?.audio.duration>0){session.audio.currentTime=Number(seek.value)/1000*session.audio.duration;sync()}};
    async function realWave(blob,s){const AudioCtx=window.AudioContext||window.webkitAudioContext,a=s.audio;if(!AudioCtx||!Number.isFinite(a.duration)||a.duration>180||blob.size>8*1024*1024||s.closed)return;let ctx;try{ctx=new AudioCtx();s.decoder=ctx;const buf=await ctx.decodeAudioData(await blob.arrayBuffer());if(s.closed||activeInlineAudio!==s)return;const data=buf.getChannelData(0),peaks=[];for(let i=0;i<48;i++){const first=Math.floor(i*data.length/48),last=Math.floor((i+1)*data.length/48),stride=Math.max(1,Math.floor((last-first)/1200));let peak=0;for(let j=first;j<last;j+=stride)peak=Math.max(peak,Math.abs(data[j]));peaks.push(peak)}const max=Math.max(.05,...peaks);s.peaks=peaks.map(v=>Math.min(1,v/max));draw();status.textContent=T("Forma de onda local")}catch{}finally{if(s.decoder===ctx)s.decoder=null;try{await ctx?.close()}catch{}}}
    async function toggle(){if(session&&!session.closed){if(!session.audio.src)return;if(session.audio.paused){await session.audio.play().catch(()=>{status.textContent=T("Toque para reproduzir; formato ou reprodução bloqueados.")})}else session.audio.pause();sync();return}
      stopInlineAudio();closeMediaViewer();if(!scope.allowed())throw Error(T("Acesso ao áudio revogado."));const a=el('audio');a.preload='metadata';a.hidden=true;root.append(a);const controller=new AbortController();const s={key,scope,root,audio:a,controller,closed:false,url:'',decoder:null,peaks:null,cleanup(){if(s.closed)return;s.closed=true;controller.abort();a.pause();a.removeAttribute('src');a.load();a.remove();if(s.url)URL.revokeObjectURL(s.url);try{s.decoder?.close()?.catch(()=>{})}catch{};if(activeInlineAudio===s)activeInlineAudio=null;session=null;play.disabled=false;play.textContent='▶';play.setAttribute('aria-label',T("Reproduzir áudio"));rate.disabled=true;rate.textContent='1×';seek.disabled=true;seek.value='0';time.textContent='0:00 / —';status.textContent=T("Áudio · toque para carregar");draw()}};session=s;activeInlineAudio=s;play.disabled=true;status.textContent=T("Verificando áudio…");
      try{const blob=await verifiedMedia(f,scope,controller.signal);if(s.closed||!scope.allowed()||!root.isConnected)return;s.url=URL.createObjectURL(blob);a.src=s.url;for(const event of ['loadedmetadata','timeupdate','play','pause','ended','seeked'])a.addEventListener(event,sync);a.addEventListener('loadedmetadata',()=>void realWave(blob,s),{once:true});a.addEventListener('error',()=>{if(s.closed)return;s.cleanup();status.textContent=T("Formato não suportado neste dispositivo.")});rate.disabled=false;status.textContent=T("Áudio local verificado");play.disabled=false;await a.play().catch(()=>{if(!s.closed)status.textContent=T("Toque para reproduzir")});sync()}catch(e){if(!s.closed){s.cleanup();status.textContent=e.name==='AbortError'?T("Reprodução cancelada."):e.message}}}
    draw();return root
  }
  function mediaExpandButton(onChange){const control=btn(T("Ampliar"),()=>{const d=$('dialog'),on=d.classList.toggle('media-expanded');control.textContent=on?T("Reduzir"):T("Ampliar");control.setAttribute('aria-expanded',String(on));onChange?.(on)},'outlined');control.setAttribute('aria-expanded','false');return control}
  async function openPrivateMedia(f){const kind=mediaKind(f);if(!mediaEligible(f))throw Error(T("Este leitor abre imagens até 40 MiB, áudios até 30 MiB e vídeos até 100 MiB. Use Baixar original para arquivos maiores ou formatos não suportados."));if(kind==='audio'){stopInlineAudio();const player=inlineAudio(f,'viewer:'+f.id);dialog(f.filename,[player,btn(T("Baixar original"),guarded(()=>downloadFile(f)),'outlined')],null,{kicker:T("ACERVO / ÁUDIO LOCAL"),mediaReader:true});$('dialog').addEventListener('close',()=>{if(activeInlineAudio?.root===player)stopInlineAudio()},{once:true});return}
    stopInlineAudio();closeMediaViewer();const scope=mediaScope(f),controller=new AbortController(),status=el('p','notice media-status',T("Verificando o original…")),viewport=box('media-viewport media-zoom-viewport'),controls=box('media-controls'),item=el(kind==='image'?'img':'video','media-original'),stage=box('media-image-stage',item),shell=box('media-zoom-shell',viewport),label=el('small','muted media-scale',T("Ajustar"));let closed=false,url='',zoom=1,angle=0,fit=true,observer=null,keyHandler=null;const pointers=new Map();let gesture=null;
    viewport.append(stage);viewport.tabIndex=0;viewport.setAttribute('aria-label',kind==='image'?T("Imagem · pinça ou Ctrl +/− para zoom"):T("Vídeo · pinça ou Ctrl +/− para zoom"));const clamp=(n,min,max)=>Math.max(min,Math.min(max,n)),size=()=>({w:kind==='image'?item.naturalWidth:item.videoWidth,h:kind==='image'?item.naturalHeight:item.videoHeight});
    function fitted(){const {w,h}=size();if(!w||!h)return 1;const swap=angle%180!==0,raw=Math.min(Math.max(24,viewport.clientWidth-14)/(swap?h:w),Math.max(24,viewport.clientHeight-14)/(swap?w:h));return clamp(kind==='image'?Math.min(1,raw):raw,.025,16)}
    function limit(){const {w,h}=size();return Math.min(Math.max(4,fitted()*4),50000/Math.max(1,w,h))}
    function place(){const {w,h}=size();if(!w||!h||closed)return;if(fit)zoom=fitted();const swap=angle%180!==0;stage.style.width=Math.max(1,Math.round((swap?h:w)*zoom))+'px';stage.style.height=Math.max(1,Math.round((swap?w:h)*zoom))+'px';item.style.width=Math.max(1,Math.round(w*zoom))+'px';item.style.height=Math.max(1,Math.round(h*zoom))+'px';item.style.transform='translate(-50%,-50%) rotate('+angle+'deg)';viewport.dataset.zoom=String(zoom);viewport.dataset.fit=String(fit);viewport.classList.toggle('media-can-pan',stage.offsetWidth>viewport.clientWidth||stage.offsetHeight>viewport.clientHeight);label.textContent=Math.round(zoom*100)+'% · '+w+' × '+h}
    const center=()=>{const r=viewport.getBoundingClientRect();return {x:r.left+r.width/2,y:r.top+r.height/2}},anchorAt=p=>{const r=stage.getBoundingClientRect();return {x:clamp((p.x-r.left)/Math.max(1,r.width),0,1),y:clamp((p.y-r.top)/Math.max(1,r.height),0,1)}};
    function zoomTo(value,p=center(),anchor=anchorAt(p)){if(!size().w||closed)return;fit=false;zoom=clamp(value,.025,Math.max(.025,limit()));place();const r=stage.getBoundingClientRect();viewport.scrollLeft+=r.left+anchor.x*r.width-p.x;viewport.scrollTop+=r.top+anchor.y*r.height-p.y}
    const change=(mult,p=center())=>zoomTo(zoom*mult,p);function fitView(){fit=true;place();viewport.scrollLeft=viewport.scrollTop=0}
    const s={scope,cleanup(){if(closed)return;closed=true;controller.abort();observer?.disconnect();if(keyHandler)document.removeEventListener('keydown',keyHandler,true);gesture=null;for(const id of [...pointers.keys()])try{if(viewport.hasPointerCapture(id))viewport.releasePointerCapture(id)}catch{}pointers.clear();if(document.fullscreenElement===shell)try{document.exitFullscreen().catch(()=>{})}catch{}if(kind==='video'){item.pause();item.removeAttribute('src');item.load()}else item.removeAttribute('src');if(url)URL.revokeObjectURL(url);$('dialog').removeEventListener('close',s.cleanup);if(mediaViewer===s)mediaViewer=null}};
    const download=btn(T("Baixar original"),guarded(()=>{if(!scope.allowed())throw Error(T("Acesso revogado."));return downloadFile(f)}),'outlined');let togglePlay=null;
    controls.append(btn('−',()=>change(.8),'outlined',T("Diminuir zoom")),btn('＋',()=>change(1.25),'outlined',T("Aumentar zoom")),btn(T("Ajustar"),fitView,'outlined'),btn('100%',()=>zoomTo(1),'outlined'),label);
    if(kind==='image'){item.alt=f.filename;item.draggable=false;controls.append(btn(T("↻ Girar"),()=>{angle=(angle+90)%360;place()},'outlined',T("Girar imagem 90 graus")),download,mediaExpandButton(()=>{if(fit)requestAnimationFrame(place)}));item.onload=()=>{if(closed)return;if(item.naturalWidth*item.naturalHeight>40000000){s.cleanup();status.textContent=T("Imagem muito grande para exibir neste dispositivo.");return}fitView();status.textContent=T("Imagem local verificada.")};item.onerror=()=>{if(!closed)status.textContent=T("Formato de imagem não suportado neste dispositivo.")}}
    else{item.controls=false;item.playsInline=true;item.preload='metadata';item.disablePictureInPicture=true;item.setAttribute('controlsList','nodownload noremoteplayback');viewport.classList.add('video-viewport');const rate=select([['.75','0,75×'],['1','1×'],['1.25','1,25×'],['1.5','1,5×'],['2','2×']],'1');rate.setAttribute('aria-label',T("Velocidade do vídeo"));rate.onchange=()=>item.playbackRate=Number(rate.value);const seek=input('range','0');seek.min=0;seek.max=1000;seek.step=1;seek.disabled=true;seek.setAttribute('aria-label',T("Posição do vídeo"));const volume=input('range','100');volume.min=0;volume.max=100;volume.step=1;volume.setAttribute('aria-label',T("Volume do vídeo"));const time=el('span','muted media-video-time','0:00 / —'),play=btn('▶',()=>void togglePlay(),'outlined media-video-play',T("Reproduzir vídeo")),mute=btn(T("Som"),()=>{item.muted=!item.muted;sync()},'outlined',T("Silenciar vídeo"));play.disabled=true;
      togglePlay=async()=>{if(closed||!item.src)return;if(item.paused){try{await item.play()}catch{status.textContent=T("Toque em reproduzir para iniciar o vídeo.")}}else item.pause();sync()};function sync(){const ready=Number.isFinite(item.duration)&&item.duration>0;seek.disabled=!ready;if(!seek.matches(':active'))seek.value=ready?String(Math.round(1000*item.currentTime/item.duration)):'0';time.textContent=mediaClock(item.currentTime)+' / '+(ready?mediaClock(item.duration):'—');play.textContent=item.paused?'▶':'Ⅱ';play.setAttribute('aria-label',item.paused?T("Reproduzir vídeo"):T("Pausar vídeo"));mute.textContent=item.muted||item.volume===0?T("Mudo"):T("Som");mute.setAttribute('aria-label',item.muted?T("Ativar som"):T("Silenciar vídeo"));volume.value=String(Math.round(item.volume*100))}
      seek.oninput=()=>{if(Number.isFinite(item.duration)&&item.duration>0){item.currentTime=Number(seek.value)*item.duration/1000;sync()}};volume.oninput=()=>{item.volume=Number(volume.value)/100;if(item.volume>0)item.muted=false;sync()};for(const event of ['play','pause','timeupdate','seeked','ended','volumechange'])item.addEventListener(event,sync);const playback=box('media-video-transport',play,seek,time,box('media-volume-tools',mute,volume));shell.append(playback);controls.append(rate,download,mediaExpandButton(()=>{if(fit)requestAnimationFrame(place)}));if(!window.MirandeskAndroid&&shell.requestFullscreen)controls.append(btn(T("Tela cheia"),guarded(()=>shell.requestFullscreen()),'outlined'));item.onloadedmetadata=()=>{if(closed)return;play.disabled=false;fitView();sync();status.textContent=T("Vídeo local verificado · ")+mediaClock(item.duration)+' · '+item.videoWidth+' × '+item.videoHeight};item.onerror=()=>{if(!closed)status.textContent=T("Formato de vídeo não suportado neste dispositivo. Baixe o original.")}}
    const pFrom=e=>({x:e.clientX,y:e.clientY}),mid=(a,b)=>({x:(a.x+b.x)/2,y:(a.y+b.y)/2}),dist=(a,b)=>Math.max(1,Math.hypot(a.x-b.x,a.y-b.y));
    function beginPan(p,tap){gesture={kind:'pan',start:p,left:viewport.scrollLeft,top:viewport.scrollTop,moved:false,tap};viewport.classList.toggle('media-panning',viewport.classList.contains('media-can-pan'))}
    function beginPinch(){const [a,b]=[...pointers.values()],p=mid(a,b);gesture={kind:'pinch',startZoom:zoom,startDistance:dist(a,b),anchor:anchorAt(p)};viewport.classList.add('media-panning')}
    viewport.addEventListener('pointerdown',e=>{if(closed||!size().w||(e.pointerType!=='touch'&&e.button!==0)||pointers.has(e.pointerId))return;if(pointers.size&&e.pointerType!=='touch')return;e.preventDefault();try{viewport.focus({preventScroll:true})}catch{}const p=pFrom(e);pointers.set(e.pointerId,p);try{viewport.setPointerCapture(e.pointerId)}catch{}if(pointers.size===1)beginPan(p,kind==='video');else if(pointers.size===2)beginPinch()});
    viewport.addEventListener('pointermove',e=>{if(!pointers.has(e.pointerId)||!gesture||closed)return;if(e.cancelable)e.preventDefault();const p=pFrom(e);pointers.set(e.pointerId,p);if(gesture.kind==='pinch'&&pointers.size>=2){const [a,b]=[...pointers.values()],center=mid(a,b);zoomTo(gesture.startZoom*dist(a,b)/gesture.startDistance,center,gesture.anchor)}else if(gesture.kind==='pan'){const dx=p.x-gesture.start.x,dy=p.y-gesture.start.y;if(Math.hypot(dx,dy)>4)gesture.moved=true;viewport.scrollLeft=gesture.left-dx;viewport.scrollTop=gesture.top-dy}});
    function end(e){if(!pointers.has(e.pointerId))return;pointers.delete(e.pointerId);try{if(viewport.hasPointerCapture(e.pointerId))viewport.releasePointerCapture(e.pointerId)}catch{}if(pointers.size>=2){beginPinch();return}if(pointers.size===1){beginPan([...pointers.values()][0],false);return}const last=gesture;gesture=null;viewport.classList.remove('media-panning');if(e.type==='pointerup'&&last?.kind==='pan'&&last.tap&&!last.moved&&togglePlay)void togglePlay()}
    for(const event of ['pointerup','pointercancel','lostpointercapture'])viewport.addEventListener(event,end);
    viewport.addEventListener('wheel',e=>{if(e.ctrlKey||e.metaKey){e.preventDefault();change(e.deltaY<0?1.15:.87,pFrom(e))}},{passive:false});
    keyHandler=e=>{if(closed||mediaViewer!==s||!$('dialog').open||!(e.ctrlKey||e.metaKey)||e.altKey||!['+','=','-','_','Add','Subtract','0'].includes(e.key))return;e.preventDefault();e.stopPropagation();if(e.key==='0')fitView();else change(['+','=','Add'].includes(e.key)?1.25:.8)};document.addEventListener('keydown',keyHandler,true);
    observer=typeof ResizeObserver==='function'?new ResizeObserver(()=>{if(fit&&!closed)place()}):null;observer?.observe(viewport);
    dialog(f.filename,[controls,shell,status],null,{kicker:kind==='image'?T("ACERVO / IMAGEM LOCAL"):T("ACERVO / VÍDEO LOCAL"),mediaReader:true});mediaViewer=s;$('dialog').addEventListener('close',s.cleanup,{once:true});
    try{const blob=await verifiedMedia(f,scope,controller.signal);if(closed||!scope.allowed())return;url=URL.createObjectURL(blob);item.src=url}catch(e){if(!closed)status.textContent=e.name==='AbortError'?T("Visualização cancelada."):e.message}
  }
  function chatAudioAttachment(f){const m=mediaMime(f);return m.startsWith('audio/')||((!m||m==='application/octet-stream')&&/\.(wav|mp3|m4a|webm|ogg|opus|aac|flac|amr|aif|aiff|caf|wma|mka)$/i.test(String(f?.filename||'')))} function chatMediaLabel(f){return chatAudioAttachment(f)?T("Áudio"):({image:T("Imagem"),video:T("Vídeo")}[mediaKind(f)]||f.filename)} function appendChatMedia(msg,f,key){const kind=mediaKind(f),main=box('chat-attachment-main'),actions=box('chat-attachment-actions');if(chatImage(f)){const im=el('img','chat-thumb');im.alt=T("Imagem");im.loading='lazy';const preview=btn('',guarded(()=>openPrivateMedia(f)),'chat-photo',T("Abrir imagem"));preview.append(im);main.append(preview);observeThumb(im,f)}else if(kind==='video'||isPdf(f)){const pdf=isPdf(f),mark=pdf?T("▤ PDF"):T("▶ VÍDEO"),art=box('chat-media-art',el('span','file-type-mark',mark));const preview=btn('',guarded(()=>pdf?openPrivatePdf(f):openPrivateMedia(f)),'chat-photo chat-media-photo',pdf?T("Abrir PDF ")+f.filename:T("Reproduzir vídeo"));if(thumbEligible(f)){const im=el('img','chat-media-thumb');im.alt='';im.loading='lazy';art.append(im);observeThumb(im,f)}art.append(el('span','media-preview-badge',mark));preview.append(art,box('chat-media-caption',el('strong','',f.filename),el('small','muted',fmtSize(f.bytes))));main.append(preview)}else if(kind==='audio'&&mediaEligible(f))main.append(inlineAudio(f,key));else if(chatAudioAttachment(f)){main.append(box('attachment',el('span','',T("Áudio")),el('em','',fmtSize(f.bytes))))}else if(kind){main.append(btn(chatMediaLabel(f),guarded(()=>openPrivateMedia(f)),'attachment'))}else{const primary=btn('',guarded(()=>openFileFromManager(f)),'attachment',isPdf(f)?T("Abrir PDF ")+f.filename:T("Abrir ")+f.filename);primary.append(el('span','',(isPdf(f)?'▤ ':'')+f.filename),el('em','',fmtSize(f.bytes)));main.append(primary)}const download=btn('↓',guarded(()=>downloadFile(f)),'icon chat-attachment-download',T("Baixar original"));download.title=T("Baixar original");actions.append(download);msg.append(box('chat-attachment-group',main,actions))}

  // Scoped file viewer. The PDF library and worker are served by this same
  // packaged app; only the selected, authenticated original is downloaded.
  let pdfReaderCleanup=null,pdfReaderGuard=null;
  function closePdfReader(closeDialog=false){const clean=pdfReaderCleanup;if(clean)clean();if(closeDialog&&$('dialog').open&&$('dialog').classList.contains('pdf-dialog'))$('dialog').close()}
  const isPdf=f=>f?.mime==='application/pdf'||/\.pdf$/i.test(f?.filename||'');
  async function openPrivatePdf(f){
    if(!f||f.deletedAt||!isPdf(f))throw Error(T("PDF indisponível."));
    if(!Number.isSafeInteger(Number(f.bytes))||f.bytes<1||f.bytes>40*1024*1024)throw Error(T("Este leitor abre PDFs de até 40 MiB. Use Baixar original para documentos maiores."));
    if(!/^[a-f0-9]{64}$/i.test(f.sha256||''))throw Error(T("O arquivo não possui uma identificação de integridade válida."));
    closePdfReader();const sp=S.space,token=S.token,id=f.id,controller=new AbortController();
    const permitted=()=>{const current=find('files',id);return S.space===sp&&S.token===token&&!!current&&!current.deletedAt&&current.sha256===f.sha256};
    let closed=false,job=null,doc=null,pageNumber=1,zoom=1,busy=true,queuedPage=null,railMode='',railEpoch=0,thumbObserver=null,thumbJobs=new Set(),thumbChain=Promise.resolve();
    let preferredSpread='auto',spread=1,fitMode='width',aspect=1.414,rowHeight=200,cellW=150,cellH=180,layoutEpoch=0,renderChain=Promise.resolve(),resizeObserver=null,scrollFrame=0,thumbOffset=0,pinch=null,pendingZoom=null;
    const mounted=new Map(),mainPages=new Set();const permittedPage=p=>mainPages.has(p);
    const topPad=box('pdf-spacer'),rows=box('pdf-rows'),bottomPad=box('pdf-spacer'),viewport=box('pdf-viewport',topPad,rows,bottomPad),rail=box('pdf-rail'),layout=box('pdf-layout',rail,viewport),status=el('p','notice pdf-status',T("Verificando o original…"));
    rail.hidden=true;viewport.tabIndex=0;viewport.setAttribute('aria-label',T("Documento PDF · rolagem contínua"));
    const prev=btn('‹',()=>go(pageNumber-1),'outlined',T("Página anterior")),next=btn('›',()=>go(pageNumber+1),'outlined',T("Página seguinte"));
    const less=btn('−',()=>{zoomTo(zoom-.2)},'outlined',T("Diminuir zoom")),more=btn('＋',()=>{zoomTo(zoom+.2)},'outlined',T("Aumentar zoom"));
    const fit=btn(T("Ajustar à largura"),()=>{fitMode='width';zoom=1;relayout(pageNumber)},'outlined',T("Ajustar à largura")),fitHeight=btn(T("Ajustar à altura"),()=>{fitMode='height';zoom=1;relayout(pageNumber)},'outlined',T("Ajustar à altura"));
    const spreadControl=select([['auto',T("Páginas: automático")],['1',T("Uma página")],['2',T("Duas páginas")]],'auto');spreadControl.className='pdf-spread';spreadControl.setAttribute('aria-label',T("Modo de páginas"));spreadControl.onchange=()=>{preferredSpread=spreadControl.value;relayout(pageNumber)};
    const pageLabel=el('span','chip pdf-page-number',T("Página —")),jump=input('number','1');jump.min=1;jump.step=1;jump.className='pdf-jump';jump.setAttribute('aria-label',T("Número da página"));
    const jumpBtn=btn(T("Ir"),()=>go(Number(jump.value)),'outlined',T("Ir à página"));jump.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();jumpBtn.click()}};
    const thumbnailBtn=btn(T("Miniaturas"),()=>showRail('thumbs'),'outlined'),outlineBtn=btn(T("Sumário"),()=>showRail('outline'),'outlined'),searchBtn=btn(T("Pesquisar"),()=>showRail('search'),'outlined');
    const controls=box('pdf-controls',prev,pageLabel,next,jump,jumpBtn,less,more,fit,fitHeight,spreadControl,thumbnailBtn,outlineBtn,searchBtn,mediaExpandButton(),btn(T("↓ Baixar original"),guarded(()=>{if(!permitted())throw Error(T("Acesso revogado."));return downloadFile(f)}),'outlined'));
    const ready=()=>!closed&&!!doc&&permitted();
    function buttons(){prev.disabled=busy||!doc||pageNumber<=1;next.disabled=busy||!doc||pageNumber>=doc.numPages;less.disabled=busy||!doc||zoom<=.65;more.disabled=busy||!doc||zoom>=2.2;fit.disabled=fitHeight.disabled=spreadControl.disabled=busy||!doc;jump.disabled=jumpBtn.disabled=busy||!doc;thumbnailBtn.disabled=outlineBtn.disabled=searchBtn.disabled=!doc;fit.classList.toggle('active',fitMode==='width');fitHeight.classList.toggle('active',fitMode==='height');fit.setAttribute('aria-pressed',String(fitMode==='width'));fitHeight.setAttribute('aria-pressed',String(fitMode==='height'));pageLabel.textContent=doc?T("Página ")+pageNumber+T(" de ")+doc.numPages+' · '+Math.round(zoom*100)+'%':T("Página —");if(doc){jump.max=doc.numPages;if(document.activeElement!==jump)jump.value=pageNumber}}
    function highlightPage(){buttons();rail.querySelectorAll('.pdf-thumb-button').forEach(b=>b.classList.toggle('active',Number(b.dataset.page)===pageNumber));if(railMode==='thumbs'&&(pageNumber<=thumbOffset||pageNumber>thumbOffset+24))drawThumbs(Math.floor((pageNumber-1)/24)*24)}
    function go(n){if(!doc||!Number.isInteger(n)||n<1||n>doc.numPages)return;if(busy){queuedPage=n;return}pageNumber=n;jump.value=n;viewport.scrollTop=Math.floor((n-1)/spread)*rowHeight;updateWindow();highlightPage()}
    function clearRail(){railEpoch++;thumbObserver?.disconnect();thumbObserver=null;for(const t of thumbJobs)try{t.cancel()}catch{}thumbJobs.clear();rail.replaceChildren()}
    function dropRow(record){record.alive=false;for(const t of record.tasks)try{t.cancel()}catch{};for(const c of record.node.querySelectorAll('canvas')){c.width=1;c.height=1}record.node.remove()}
    function clearRows(){layoutEpoch++;for(const row of mounted.values())dropRow(row);mounted.clear();rows.replaceChildren();topPad.style.height=bottomPad.style.height='0px'}
    function cleanup(){if(closed)return;closed=true;controller.abort();resetPinch();$('dialog').removeEventListener('keydown',pdfKeys,true);clearRail();resizeObserver?.disconnect();if(scrollFrame)cancelAnimationFrame(scrollFrame);clearRows();try{Promise.resolve(job?.destroy()).catch(()=>{})}catch{};doc=null;mainPages.clear();$('dialog').removeEventListener('close',cleanup);if(pdfReaderCleanup===cleanup){pdfReaderCleanup=null;pdfReaderGuard=null}}
    function renderSlot(record,slot,canvas,n){renderChain=renderChain.then(async()=>{if(!record.alive||record.epoch!==layoutEpoch||!ready())return;let page=null,task=null;try{page=await doc.getPage(n);if(!record.alive||record.epoch!==layoutEpoch||!ready())return;mainPages.add(page);const raw=page.getViewport({scale:1});const visualScale=Math.max(.025,Math.min(cellW/Math.max(1,raw.width),cellH/Math.max(1,raw.height)));const view=page.getViewport({scale:Math.min(visualScale,2600/Math.max(raw.width,raw.height),Math.sqrt(1_600_000/Math.max(1,raw.width*raw.height)))});canvas.width=Math.max(1,Math.floor(view.width));canvas.height=Math.max(1,Math.floor(view.height));canvas.style.width=Math.max(1,Math.floor(raw.width*visualScale))+'px';canvas.style.height=Math.max(1,Math.floor(raw.height*visualScale))+'px';task=page.render({canvasContext:canvas.getContext('2d',{alpha:false}),viewport:view});record.tasks.add(task);await task.promise;if(record.alive&&ready()){canvas.classList.add('pdf-page-ready');slot.classList.remove('pdf-loading');status.textContent=T("Documento local verificado.")}}catch(e){if(record.alive&&ready()){slot.classList.remove('pdf-loading');slot.classList.add('pdf-page-error');slot.append(el('small','muted tiny',T("Página não disponível.")));status.textContent=T("Não foi possível desenhar uma página. Tente baixar o PDF original.")}}finally{if(task)record.tasks.delete(task);if(page){mainPages.delete(page);try{page.cleanup()}catch{}}}}).catch(()=>{})}
    function makeRow(index){const node=box('pdf-spread-row');node.style.height=rowHeight+'px';node.dataset.row=index;const record={node,epoch:layoutEpoch,alive:true,tasks:new Set()};for(let col=0;col<spread;col++){const n=index*spread+col+1;if(n>doc.numPages)break;const canvas=el('canvas','pdf-page'),slot=box('pdf-page-slot pdf-loading',canvas,el('small','pdf-page-caption',T("Página ")+n));slot.style.width=cellW+'px';slot.style.height=cellH+22+'px';canvas.width=1;canvas.height=1;canvas.dataset.page=n;canvas.setAttribute('aria-label',T("Página ")+n+T(" do documento PDF"));node.append(slot);renderSlot(record,slot,canvas,n)}return record}
    function updateWindow(){if(!ready()||busy)return;const total=Math.ceil(doc.numPages/spread),start=Math.max(0,Math.min(total-1,Math.floor(viewport.scrollTop/rowHeight)-1)),end=Math.min(total-1,Math.floor((viewport.scrollTop+viewport.clientHeight)/rowHeight)+1);for(const [i,record] of mounted)if(i<start||i>end){dropRow(record);mounted.delete(i)}for(let i=start;i<=end;i++){let record=mounted.get(i);if(!record){record=makeRow(i);mounted.set(i,record)}if(rows.children[i-start]!==record.node)rows.insertBefore(record.node,rows.children[i-start]||null)}topPad.style.height=(start*rowHeight)+'px';bottomPad.style.height=((total-end-1)*rowHeight)+'px';viewport.dataset.renderedRows=String(mounted.size)}
    function relayout(anchor=pageNumber,point=null){if(!ready())return;const width=Math.max(100,viewport.clientWidth-18),height=Math.max(100,viewport.clientHeight-18);spread=preferredSpread==='auto'?(width>=500?2:1):Number(preferredSpread);let baseW=Math.max(75,(width-(spread-1)*10)/spread);if(fitMode==='height')baseW=Math.min(baseW,height/aspect);cellW=Math.max(65,Math.floor(baseW*zoom));cellH=Math.max(80,Math.floor(cellW*aspect));rowHeight=cellH+34;viewport.dataset.spread=String(spread);viewport.dataset.fit=fitMode;rows.style.minWidth=(cellW*spread+(spread-1)*10)+'px';clearRows();busy=false;const total=Math.ceil(doc.numPages/spread);bottomPad.style.height=(total*rowHeight)+'px';pageNumber=Math.max(1,Math.min(doc.numPages,anchor));if(point){const row=Math.floor((pageNumber-1)/spread),width=cellW*spread+(spread-1)*10,gap=Math.max(0,(rows.clientWidth-width)/2);viewport.scrollTop=row*rowHeight+point.fraction*rowHeight+point.padY-point.y;viewport.scrollLeft=point.u*width+gap+point.padX-point.x}else viewport.scrollTop=Math.floor((pageNumber-1)/spread)*rowHeight;updateWindow();highlightPage()}
    // Convert a screen position to a document row and fraction, and preserve it through zoom reflow.
    // This is deliberately independent of mounted canvases: they can be recycled at any zoom level.
    function zoomAnchor(x=viewport.clientWidth/2,y=viewport.clientHeight/2){const css=getComputedStyle(viewport),padX=parseFloat(css.paddingLeft)||0,padY=parseFloat(css.paddingTop)||0,width=cellW*spread+(spread-1)*10,gap=Math.max(0,(rows.clientWidth-width)/2),logical=Math.max(0,viewport.scrollTop+y-padY),row=Math.min(Math.ceil(doc.numPages/spread)-1,Math.floor(logical/rowHeight));return {page:Math.min(doc.numPages,row*spread+1),fraction:Math.min(1,Math.max(0,logical/rowHeight-row)),u:Math.min(1,Math.max(0,(viewport.scrollLeft+x-padX-gap)/Math.max(1,width))),x,y,padX,padY}}
    function zoomTo(value,point){if(!ready()||busy)return;const next=Math.min(2.2,Math.max(.65,value));if(!Number.isFinite(next)||Math.abs(next-zoom)<.001)return;const pos=point||zoomAnchor();zoom=next;relayout(pos.page,pos)}
    function pdfKeys(e){if(!ready()||!$('dialog').open||!$('dialog').classList.contains('pdf-dialog')||!(e.ctrlKey||e.metaKey)||e.altKey)return;const add=e.key==='+'||e.key==='='||e.code==='NumpadAdd',sub=e.key==='-'||e.key==='_'||e.code==='NumpadSubtract';if(add||sub){e.preventDefault();e.stopPropagation();zoomTo(zoom+(add?.2:-.2))}}
    function touchPair(touches){const a=touches[0],b=touches[1],r=viewport.getBoundingClientRect();return {dist:Math.max(1,Math.hypot(a.clientX-b.clientX,a.clientY-b.clientY)),x:(a.clientX+b.clientX)/2-r.left-viewport.clientLeft,y:(a.clientY+b.clientY)/2-r.top-viewport.clientTop}}
    // Keep the touched canvases alive throughout pinch. Preview by transforming only the mounted rows,
    // then reflow once at release (cancelling discarded renders via the existing virtualizer).
    function resetPinch(){rows.style.transform='';rows.style.transformOrigin='';pinch=pendingZoom=null}
    function startPinch(p){const v=viewport.getBoundingClientRect(),r=rows.getBoundingClientRect();pinch={scale:zoom,dist:p.dist,x:p.x,y:p.y,anchor:zoomAnchor(p.x,p.y)};rows.style.transformOrigin=(p.x+v.left+viewport.clientLeft-r.left)+'px '+(p.y+v.top+viewport.clientTop-r.top)+'px'}
    viewport.addEventListener('touchstart',e=>{if(e.touches.length!==2||!ready()||busy)return;startPinch(touchPair(e.touches));if(e.cancelable)e.preventDefault()},{passive:false});
    viewport.addEventListener('touchmove',e=>{if(e.touches.length!==2||!ready()||busy)return;if(e.cancelable)e.preventDefault();const p=touchPair(e.touches);if(!pinch){startPinch(p);return}const value=Math.min(2.2,Math.max(.65,pinch.scale*p.dist/pinch.dist));pendingZoom={value,point:{...pinch.anchor,x:p.x,y:p.y}};rows.style.transform='translate('+(p.x-pinch.x)+'px,'+(p.y-pinch.y)+'px) scale('+(value/pinch.scale)+')'},{passive:false});
    viewport.addEventListener('touchend',e=>{if(e.touches.length>=2||!pinch)return;const pending=pendingZoom;resetPinch();if(pending&&ready())zoomTo(pending.value,pending.point)},{passive:true});
    viewport.addEventListener('touchcancel',()=>{if(pinch)resetPinch()},{passive:true});
    viewport.addEventListener('wheel',e=>{if(!ready()||!(e.ctrlKey||e.metaKey))return;e.preventDefault();const r=viewport.getBoundingClientRect(),anchor=zoomAnchor(e.clientX-r.left-viewport.clientLeft,e.clientY-r.top-viewport.clientTop);zoomTo(zoom*Math.exp(-Math.max(-100,Math.min(100,e.deltaY))*.003),anchor)},{passive:false});
    viewport.addEventListener('scroll',()=>{if(scrollFrame||closed||pinch)return;scrollFrame=requestAnimationFrame(()=>{scrollFrame=0;if(!ready()||pinch)return;updateWindow();const total=Math.ceil(doc.numPages/spread),atEnd=viewport.scrollTop>0&&viewport.scrollTop+viewport.clientHeight>=viewport.scrollHeight-3,row=atEnd?total-1:Math.max(0,Math.min(total-1,Math.floor((viewport.scrollTop+Math.min(35,rowHeight*.15))/rowHeight)));if(row!==Math.floor((pageNumber-1)/spread)){pageNumber=row*spread+1;highlightPage()}})},{passive:true});
    function showRail(mode){
      if(!doc||closed)return;const was=railMode;clearRail();railMode=was===mode?'':mode;rail.hidden=!railMode;layout.classList.toggle('has-rail',!!railMode);layout.dataset.rail=railMode;
      for(const [k,b] of [['thumbs',thumbnailBtn],['outline',outlineBtn],['search',searchBtn]]){b.classList.toggle('active',k===railMode);b.setAttribute('aria-expanded',String(k===railMode))}
      if(railMode==='thumbs')drawThumbs(Math.floor((pageNumber-1)/24)*24);else if(railMode==='outline')void drawOutline();else if(railMode==='search')drawSearch();
      if(!busy)relayout(pageNumber)
    }
    function drawThumbs(offset){
      thumbOffset=offset;clearRail();const epoch=railEpoch,ok=()=>!closed&&permitted()&&railMode==='thumbs'&&railEpoch===epoch;
      const end=Math.min(doc.numPages,offset+24),thumbs=box('pdf-thumbs');
      rail.append(box('pdf-rail-controls',btn('‹',()=>drawThumbs(Math.max(0,offset-24)),'outlined',T("Miniaturas anteriores")),el('small','',String(offset+1)+'–'+end),btn('›',()=>drawThumbs(Math.min(Math.floor((doc.numPages-1)/24)*24,offset+24)),'outlined',T("Próximas miniaturas"))),thumbs);
      thumbObserver=new IntersectionObserver(entries=>{for(const entry of entries)if(entry.isIntersecting){const c=entry.target;thumbObserver?.unobserve(c);thumbChain=thumbChain.then(async()=>{
        if(!ok()||!c.isConnected)return;let page=null,task=null;
        try{page=await doc.getPage(Number(c.dataset.page));if(!ok())return;const raw=page.getViewport({scale:1}),view=page.getViewport({scale:Math.min(120/raw.width,160/raw.height,1)});c.width=Math.max(1,Math.floor(view.width));c.height=Math.max(1,Math.floor(view.height));task=page.render({canvasContext:c.getContext('2d',{alpha:false}),viewport:view});thumbJobs.add(task);await task.promise;if(ok())c.classList.add('pdf-thumb-ready')}
        catch{}finally{if(task)thumbJobs.delete(task);if(page&&!permittedPage(page))try{page.cleanup()}catch{}}
      }).catch(()=>{})}},{root:rail,rootMargin:'100px'});
      for(let i=offset+1;i<=end;i++){const c=el('canvas','pdf-thumb-canvas');c.width=1;c.height=1;c.dataset.page=i;const button=btn('',()=>go(i),'pdf-thumb-button'+(i===pageNumber?' active':''),T("Miniatura da página ")+i);button.dataset.page=i;button.append(c,el('small','',String(i)));thumbs.append(button);thumbObserver.observe(c)}
    }
    async function drawOutline(){
      const epoch=railEpoch;rail.append(el('p','muted tiny',T("Carregando sumário…")));try{const items=await doc.getOutline();if(closed||railEpoch!==epoch||!permitted())return;rail.replaceChildren();
        if(!items?.length){rail.append(el('p','muted tiny',T("Este PDF não tem sumário incorporado.")));return}
        let count=0;const rows=box('pdf-outline');
        const walk=(source,depth)=>{for(const item of source||[]){if(count++>=350)return;const b=btn((depth?'↳ ':'')+String(item.title||T("Seção")),guarded(async()=>{if(!item.dest||closed)return;let dest=typeof item.dest==='string'?await doc.getDestination(item.dest):item.dest;if(Array.isArray(dest)&&dest.length){let i=Number.isInteger(dest[0])?dest[0]:await doc.getPageIndex(dest[0]);go(i+1)}}),'outlined');b.disabled=!item.dest;b.title=item.dest?T("Ir à seção interna"):T("Destino externo não aberto pelo leitor offline");rows.append(b);if(depth<12)walk(item.items,depth+1)}};
        walk(items,0);rail.append(rows);if(count>=350)rail.append(el('small','muted',T("Sumário exibido até 350 entradas.")))
      }catch{if(!closed&&railEpoch===epoch)rail.replaceChildren(el('p','muted tiny',T("Não foi possível ler o sumário.")))}
    }
    function drawSearch(){
      const query=input('search','',T("Pesquisar texto no PDF"));query.setAttribute('aria-label',T("Texto para pesquisar no PDF"));query.maxLength=160;
      const results=box('pdf-search-results'),label=el('p','muted tiny',T("Somente texto incorporado; páginas digitalizadas sem OCR não são pesquisáveis."));let generation=0;
      const run=async()=>{const term=query.value.trim().toLocaleLowerCase();if(!term)return;const sequence=++generation,epoch=railEpoch;results.replaceChildren();let found=0;
        const ok=()=>!closed&&railMode==='search'&&railEpoch===epoch&&sequence===generation&&permitted();
        try{for(let i=1;i<=doc.numPages&&found<200;i++){if(!ok())return;label.textContent=T("Pesquisando ")+i+T(" de ")+doc.numPages+'…';let p=await doc.getPage(i);let t='';try{const content=await p.getTextContent();t=content.items.map(x=>String(x.str||'')).join(' ')}finally{if(!permittedPage(p))try{p.cleanup()}catch{}}
          if(!ok())return;let at=t.toLocaleLowerCase().indexOf(term);if(at>=0){found++;const excerpt=t.slice(Math.max(0,at-38),at+term.length+55);results.append(btn(T("Página ")+i+' · '+excerpt,()=>go(i),'outlined',T("Resultado na página ")+i));if(found>=200)break}}
          if(ok())label.textContent=found?(found+T(" página(s) encontradas.")+(found>=200?T(" Exibição limitada aos primeiros 200 resultados."):'')):T("Nenhum resultado na camada de texto.")
        }catch{if(ok())label.textContent=T("Pesquisa interrompida. Tente novamente.")}}
      const action=btn(T("Buscar"),()=>void run(),'outlined',T("Buscar texto no PDF")),stop=btn(T("Parar"),()=>{generation++;label.textContent=T("Pesquisa interrompida.")},'subtle');query.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();void run()}};
      rail.append(query,box('pdf-rail-controls',action,stop),label,results)
    }
    buttons();dialog(f.filename,[controls,layout,status],null,{kicker:T("ACERVO / LEITOR PDF LOCAL"),pdfReader:true});pdfReaderCleanup=cleanup;pdfReaderGuard=permitted;$('dialog').addEventListener('close',cleanup,{once:true});$('dialog').addEventListener('keydown',pdfKeys,true);
    try{
      const response=await request('download',{space:sp,raw:true,signal:controller.signal,query:{id}});const blob=await response.blob();
      if(closed||!permitted())return;if(blob.size!==Number(f.bytes)||await hashFile(blob,undefined,controller.signal)!==f.sha256.toLowerCase())throw Error(T("O tamanho ou SHA-256 do arquivo não confere."));
      if(closed||!permitted())return;status.textContent=T("Abrindo o PDF…");const pdfjs=await import('./pdf.min.mjs');if(closed||!permitted())return;
      pdfjs.GlobalWorkerOptions.workerSrc=new URL('pdf.worker.min.mjs',location.href).href;
      job=pdfjs.getDocument({data:new Uint8Array(await blob.arrayBuffer()),disableFontFace:true,isEvalSupported:false,useSystemFonts:false,disableAutoFetch:true,disableRange:true,disableStream:true,enableXfa:false});if(closed||!permitted()){await job.destroy();return}
      doc=await job.promise;if(closed||!permitted())return;const first=await doc.getPage(1);if(closed||!permitted())return;const raw=first.getViewport({scale:1});aspect=Math.max(.3,Math.min(4,raw.height/Math.max(1,raw.width)));try{first.cleanup()}catch{};busy=false;showRail('thumbs');if(typeof ResizeObserver==='function'){let lastWidth=viewport.clientWidth,lastHeight=viewport.clientHeight;resizeObserver=new ResizeObserver(()=>{if(!ready())return;const w=viewport.clientWidth,h=viewport.clientHeight;if(w!==lastWidth||h!==lastHeight){lastWidth=w;lastHeight=h;relayout(pageNumber)}});resizeObserver.observe(viewport)}const pending=queuedPage;queuedPage=null;if(pending!==null)go(pending)
    }catch(e){if(!closed){status.textContent=e?.name==='PasswordException'?T("Este PDF está protegido por senha. Use Baixar original."):(e.message||T("Não foi possível abrir o PDF."));busy=false;buttons()}}
  }
  function openFileFromManager(f){if(isPdf(f))return openPrivatePdf(f);if(mediaKind(f))return openPrivateMedia(f);notify(T("Não há um visualizador interno para este formato. Use Baixar original se precisar exportá-lo."))}
  function fileTypeMark(f){const m=String(f?.mime||'');if(isPdf(f))return 'PDF';if(m.startsWith('image/'))return 'IMG';if(m.startsWith('audio/'))return T("ÁUDIO");if(m.startsWith('video/'))return T("VÍDEO");const ext=String(f?.filename||'').split('.').at(-1);return /^[a-z0-9]{1,7}$/i.test(ext||'')?ext.toUpperCase():T("ARQ")}
  function fileProvenance(f){const name=String(f.uploadedByName||'').trim();return box('file-provenance',name?personBadge({id:f.uploadedBy,name,avatar:f.uploadedByAvatar||'initials'},T("Enviado por "),true):el('span','muted tiny',T("Remetente não identificado")),el('small','muted',fmtDate(f.createdAt)))}
  function fileGridEntry(f,actions,folder=false){
    const name=folder?f.name:f.filename,preview=box('file-preview',el('span','file-type-mark',folder?T("▱ PASTA"):fileTypeMark(f)));
    if(!folder&&!S.fileTrash&&thumbEligible(f)){let im=el('img','file-thumb');im.alt=T("Miniatura ")+name;im.loading='lazy';preview.append(im);observeThumb(im,f)}if(!folder&&(isPdf(f)||mediaKind(f)==='video'))preview.append(el('span','media-preview-badge',isPdf(f)?T("▤ PDF"):T("▶ VÍDEO")));
    const item=box('file-tile',btn('',folder?()=>{if(!S.fileTrash){S.fileFolder=f.id;S.fileQuery='';render()}}:guarded(()=>openFileFromManager(f)),'file-tile-open',(folder?T("Abrir pasta "):isPdf(f)?T("Ler PDF "):T("Abrir arquivo "))+name),actions);
    const open=item.firstElementChild;open.disabled=S.fileTrash;open.append(preview,el('strong','file-tile-name',name),el('small','muted',fmtSize(folder?folderSize(f.id):f.bytes)+(folder?' · '+fmtDate(f.createdAt):'')));if(!folder)open.append(fileProvenance(f));return item
  }
  function renderFiles(p){if(S.fileFolder&&!find('folders',S.fileFolder)||find('folders',S.fileFolder)?.deletedAt)S.fileFolder='';let st=S.storage||{},files=active('files'),folders=active('folders');p.append(heading(T("Arquivos."),T("Originais privados, espaço alocado e controle sobre o que fica."),T("ACERVO / GERENCIADOR"),[writeBtn(T("＋ Pasta"),()=>folderDlg(),'outlined'),writeBtn(T("↑ Enviar arquivos"),()=>promptFiles(fs=>uploadFiles(fs,S.fileFolder)))]));let sc=box('card storage-card',box('storage-nums',box('',el('div','eyebrow',T("EM USO NO APLICATIVO")),el('strong','amount',fmtSize(st.usedBytes))),st.quotaBytes==null?null:box('',el('div','eyebrow',T("ESPAÇO LIVRE ALOCADO")),el('strong','amount',fmtSize(st.freeBytes)))));if(st.quotaBytes!=null){let fill=box('meter-fill');fill.style.width=Math.min(100,(st.usedBytes/st.quotaBytes*100)||0)+'%';sc.append(box('meter',fill),box('storage-nums',el('span','dim tiny',T("Cota alocada: ")+fmtSize(st.quotaBytes)+T(" · alerta ")+fmtSize(st.warningBytes)),owner()?btn(T("Alterar cota"),quotaDialog,'subtle'):null));if(st.warning)sc.append(el('p','notice',T("Atenção: espaço livre abaixo do alerta. Faça a revisão manual.")))}else sc.append(el('p','dim tiny',T("Seu código acessa somente o espaço selecionado.")));if(Number.isFinite(st.physicalFreeBytes))sc.append(box('disk-status',el('div','eyebrow',T("ESPAÇO LIVRE NO DISCO DO COMPUTADOR")),el('strong','amount',fmtSize(st.physicalFreeBytes)),st.physicalWarning?el('p','notice',T("Atenção: disco abaixo de 15 GiB livres.")):null));p.append(sc);let biggest=folders.map(f=>({f,size:folderSize(f.id)})).sort((a,b)=>b.size-a.size).slice(0,3);if(biggest.length&&!S.fileTrash){p.append(box('toolbar',el('span','small-label',T("MAIORES PASTAS")),...biggest.map(x=>btn(x.f.name+' · '+fmtSize(x.size),()=>{S.fileFolder=x.f.id;S.fileQuery='';render()},'pill'))))}
    p.append(subTabs([['browse',T("Arquivos")],['trash',T("Lixeira")]],S.fileTrash?'trash':'browse',v=>{S.fileTrash=v==='trash';render()}));let q=input('search',S.fileQuery,T("Buscar por nome…")),sort=select([['date',T("Mais recentes")],['size',T("Maior tamanho")],['name',T("Nome A–Z")]],S.fileSort),list=box('filetable');let viewMode=S.fileViewMode||'list';try{viewMode=localStorage.getItem('orbis_file_view_v1')==='grid'?'grid':'list'}catch{}const listMode=btn(T("Lista"),()=>setMode('list'),'outlined',T("Visualizar em lista")),gridMode=btn(T("Grade"),()=>setMode('grid'),'outlined',T("Visualizar em grade"));function setMode(v){viewMode=v;S.fileViewMode=v;try{localStorage.setItem('orbis_file_view_v1',v)}catch{}paint()}q.oninput=()=>{S.fileQuery=q.value;paint()};sort.onchange=()=>{S.fileSort=sort.value;paint()};let crumb=box('folder-crumb',btn(T("Raiz"),()=>{S.fileFolder='';render()}),...folderPath(S.fileFolder).map(f=>btn(f.name,()=>{S.fileFolder=f.id;render()})));if(!S.fileTrash)p.append(crumb);p.append(box('toolbar',q,sort,box('file-view-toggle',listMode,gridMode)),list);if(!S.fileTrash){p.ondragover=e=>{if(e.dataTransfer.types.includes('Files')&&canWrite())e.preventDefault()};p.ondrop=guarded(async e=>{if(e.dataTransfer.files.length){e.preventDefault();await uploadFiles([...e.dataTransfer.files],S.fileFolder)}})}
    function paint(){let search=S.fileQuery.toLowerCase();let fs=S.fileTrash?(S.data.files||[]).filter(f=>f.deletedAt):files.filter(f=>search|| (f.folderId||'')===S.fileFolder),ds=S.fileTrash?(S.data.folders||[]).filter(f=>f.deletedAt):folders.filter(f=>search||(f.parentId||'')===S.fileFolder);fs=fs.filter(f=>(f.filename||'').toLowerCase().includes(search));ds=ds.filter(f=>f.name.toLowerCase().includes(search));let cmp=(a,b)=>S.fileSort==='size'?Number(b.bytes||0)-Number(a.bytes||0):S.fileSort==='name'?(a.filename||a.name).localeCompare(b.filename||b.name):(b.createdAt||'').localeCompare(a.createdAt||'');fs.sort(cmp);ds.sort((a,b)=>S.fileSort==='size'?folderSize(b.id)-folderSize(a.id):cmp(a,b));const grid=viewMode==='grid';list.className=grid?'file-grid':'filetable';listMode.classList.toggle('active',!grid);gridMode.classList.toggle('active',grid);listMode.setAttribute('aria-pressed',String(!grid));gridMode.setAttribute('aria-pressed',String(grid));list.replaceChildren(...(grid?[]:[box('file-row header',el('span','',T("NOME")),el('span','',T("TAMANHO")),el('span','date-column',T("DATA")),el('span','',T("AÇÃO")))]));pruneThumbs();
      for(let f of ds){let act=S.fileTrash?box('file-actions',writeBtn(T("Restaurar"),guarded(async()=>{await mutate('folder',{id:f.id},'restore');render()}),'outlined')):box('file-actions',writeBtn('✎',()=>folderDlg(f),'icon',T("Renomear")),writeBtn('×',guarded(async()=>{if(childrenOf(f.id).length||files.some(a=>a.folderId===f.id)){notify(T("Esvazie ou mova o conteúdo desta pasta antes de excluí-la."));return}if(confirm(T("Mover pasta vazia à lixeira?"))){await mutate('folder',{id:f.id},'delete');render()}}),'icon',T("Mover à lixeira")));list.append(grid?fileGridEntry(f,act,true):box('file-row',btn('▱ '+f.name,()=>{if(!S.fileTrash){S.fileFolder=f.id;S.fileQuery='';render()}},'file-name'),el('span','file-meta',fmtSize(folderSize(f.id))),el('span','date-column file-meta',fmtDate(f.createdAt)),act))}
      for(let f of fs){let acts=S.fileTrash?box('file-actions',writeBtn('↶',guarded(()=>fileAction('file_restore',f)),'icon',T("Restaurar ")+f.filename),writeBtn('×',guarded(async()=>{if(confirm(T("Excluir permanentemente ")+f.filename+' ('+fmtSize(f.bytes)+T(")? Esta ação não pode ser desfeita.")))await fileAction('file_purge',f,{confirm:true})}),'icon danger',T("Excluir permanentemente"))):box('file-actions',btn('↓',guarded(()=>downloadFile(f)),'icon',T("Baixar ")+f.filename),writeBtn('↪',()=>moveFile(f),'icon',T("Mover arquivo")),writeBtn('×',guarded(async()=>{if(confirm(T("Mover ")+f.filename+T(" para a lixeira?")))await fileAction('file_trash',f)}),'icon',T("Mover à lixeira")));if(!S.fileTrash&&isPdf(f))acts.prepend(btn(T("Ler"),guarded(()=>openPrivatePdf(f)),'outlined',T("Ler PDF ")+f.filename));let name=btn('▤ '+f.filename,guarded(()=>openFileFromManager(f)),'file-name');name.disabled=S.fileTrash;list.append(grid?fileGridEntry(f,acts):box('file-row',box('file-name-cell',name,fileProvenance(f)),el('span','file-meta',fmtSize(f.bytes)),el('span','date-column file-meta',fmtDate(f.createdAt)),acts))}
      if(!fs.length&&!ds.length)list.append(empty(S.fileTrash?T("Lixeira vazia."):T("Nenhum arquivo nesta pasta."),S.fileTrash?T("Os arquivos excluídos permanecem aqui até a exclusão definitiva."):T("Envie arquivos ou arraste-os para esta área."),S.fileTrash?null:writeBtn(T("Enviar arquivos"),()=>promptFiles(fs=>uploadFiles(fs,S.fileFolder)),'outlined')))}
    paint();
  }
  const chatChannels=()=>Array.isArray(S.data?.chatChannels)&&S.data.chatChannels.length?S.data.chatChannels:[{id:'general',title:T("Geral"),memberIds:[],restricted:false}];
  function switchChatRoom(id){
    if(id===S.chatChannel||!chatChannels().some(c=>c.id===id))return;
    if(S.upload||recording){notify(T("Conclua ou cancele o envio/gravação antes de trocar de sala."));return}
    if((S.chatDraft.trim()||S.chatFiles.length)&&!confirm(T("Descartar o rascunho e a seleção de anexos desta conversa? Os arquivos enviados continuam no Gerenciador.")))return;
    S.chatDraft='';S.chatFiles=[];S.chatChannel=id;render();
  }
  function chatChannelManager(){
    if(!owner()||!canWrite())return;
    let original=chatChannels().map(c=>({...c,memberIds:[...(c.memberIds||[])]})),draft=original.map(c=>({...c,memberIds:c.memberIds.filter(id=>S.members.some(m=>m.id===id&&m.active!==false))}));
    const list=box('stack'),newTitle=input('text','',T("Ex.: Diretoria, Design"));newTitle.maxLength=160;newTitle.setAttribute('aria-label',T("Nome da nova sala"));
    function draw(){
      list.replaceChildren(...draft.map(c=>{
        let title=input('text',c.title);title.maxLength=160;title.setAttribute('aria-label',T("Nome da sala ")+c.title);title.oninput=()=>c.title=title.value;
        const general=c.id==='general',roster=box('chat-members-list');
        for(const m of S.members.filter(m=>m.role!=='owner'&&m.active!==false)){
          let check=input('checkbox');check.checked=c.memberIds.includes(m.id);check.setAttribute('aria-label',T("Acesso de ")+m.name);check.onchange=()=>{c.memberIds=check.checked?[...new Set([...c.memberIds,m.id])]:c.memberIds.filter(v=>v!==m.id)};
          roster.append(el('label','chat-member-choice'));roster.lastChild.append(check,personBadge(m),el('small','muted tiny',[m.position,m.company].filter(Boolean).join(' · ')))
        }
        let remove=btn(T("Remover sala vazia"),()=>{if((S.data.messages||[]).some(m=>(m.channelId||'general')===c.id)||(S.data.files||[]).some(f=>f.channelId===c.id)){notify(T("A sala possui mensagens ou arquivos e não pode ser removida."));return}if(confirm(T("Remover esta sala vazia?"))){draft=draft.filter(x=>x.id!==c.id);draw()}},'danger');remove.hidden=general;
        return box('card chat-room-config',field(T("Nome da sala"),title),el('p','muted tiny',general?T("Todos os membros podem acessar."):T("Somente os membros marcados e o administrador.")),general?null:roster,remove)
      }));
    }
    draw();dialog(T("Gerenciar salas de chat"),[el('p','notice',T("A sala Geral é acessível a todos. Salas adicionais são privadas; somente o administrador escolhe os participantes.")),list,box('card',field(T("Nova sala restrita"),newTitle),btn(T("Adicionar sala"),()=>{let title=newTitle.value.trim();if(!title)return notify(T("Informe o nome da sala."));if(draft.length>=60)return notify(T("Limite de 60 salas."));draft.push({id:normalId(),title,memberIds:[],restricted:true});newTitle.value='';draw()},'outlined'))],async()=>{
      let channels=draft.map(c=>({...c,title:c.title.trim()}));if(channels.some(c=>!c.title))throw Error(T("Preencha o nome de cada sala."));await request('chat_channels',{method:'POST',body:{channels,expectedChannels:original}});await reload();render();notify(T("Salas atualizadas."))
    },{submit:T("Salvar salas"),kicker:T("ORBIS / CHAT DE EQUIPE")});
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
    if(S.upload||recording||S.chatFiles.length){notify(T("Conclua ou remova os anexos e gravações no chat completo antes de monitorar salas."));return}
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
    p.append(heading(T("Monitor de salas."),T("Acompanhe até três salas deste espaço; cada uma mantém seu próprio rascunho. Abra o chat completo para anexar arquivos, gravar áudio ou gerenciar salas."),T("COMUNICAÇÃO / MONITORAMENTO"),[btn(T("Voltar ao chat"),()=>openMonitorRoom(monitorRooms[0]||'general'),'outlined')]));
    const grid=box('chat-monitor-grid'+(count===2?' two':'')),sp=S.space;
    for(const [index,id] of monitorRooms.entries()){
      const room=channels.find(c=>c.id===id);if(!room)continue;
      const picker=select(channels.filter(c=>c.id===id||!monitorRooms.includes(c.id)).map(c=>[c.id,(c.restricted?'🔒 ':'# ')+displayRoomTitle(c)]),id);
      picker.setAttribute('aria-label',T("Sala do monitor ")+(index+1));picker.onchange=()=>{if(!monitorAuthorized().has(picker.value)||monitorRooms.includes(picker.value))return;monitorRooms[index]=picker.value;render()};
      const history=box('messages monitor-history');history.dataset.room=id;history.setAttribute('aria-label',T("Histórico ")+displayRoomTitle(room));
      const items=active('messages').filter(m=>(m.channelId||'general')===id).sort((a,b)=>(a.createdAt||'').localeCompare(b.createdAt||''));
      if(items.length>200)history.append(el('p','muted tiny',T("Últimas 200 mensagens. Consulte as anteriores no chat completo.")));
      for(const m of items.slice(-200)){
        const a={id:m.authorId,name:m.authorName||member(m.authorId)?.name||T("Membro"),avatar:m.authorAvatar||member(m.authorId)?.avatar};
        const bubble=box('bubble',box('bubble-head',personBadge(a,m.authorId===S.session?.profile?.id?T("Você · "):''),el('span','',new Date(m.createdAt).toLocaleString(window.OrbisI18n.tag,{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}))),el('div','',m.text||''));
        for(const fileId of m.fileIds||[]){let f=find('files',fileId);if(f&&!f.deletedAt&&(f.channelId||'general')===id)appendChatMedia(bubble,f,'monitor:'+id+':'+m.id+':'+f.id)}
        history.append(bubble)
      }
      if(!items.length)history.append(empty(T("Nenhuma mensagem."),T("As mensagens autorizadas serão exibidas aqui.")));
      const ta=textarea(monitorDrafts.get(id)||'',T("Mensagem em ")+displayRoomTitle(room)+'…');ta.id='monitor-chat-'+index;ta.dataset.room=id;ta.setAttribute('aria-label',T("Mensagem em ")+displayRoomTitle(room));ta.maxLength=65536;ta.disabled=!canWrite();
      ta.oninput=()=>{if(sp===S.space&&monitorAuthorized().has(id)){monitorDrafts.set(id,ta.value);if(monitorPending.get(id)?.text!==ta.value.trim())monitorPending.delete(id)}};
      const send=writeBtn(monitorSending.has(id)?T("Enviando…"):T("Enviar ↗"),guarded(()=>sendMonitorText(id,ta.value)),'primary',T("Enviar para ")+displayRoomTitle(room));send.disabled=!canWrite()||monitorSending.has(id);
      ta.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key==='Enter'){e.preventDefault();send.click()}};
      const pane=box('chat-monitor-pane',box('monitor-heading',picker,btn(T("Abrir chat completo"),()=>openMonitorRoom(id),'subtle')),history,box('monitor-compose',ta,send));pane.dataset.room=id;grid.append(pane);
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
    p.append(heading(T("Chat."),T("Converse com os membros deste espaço: texto, áudios e arquivos originais."),T("COMUNICAÇÃO / CAIXA DE ENTRADA"),[writeBtn(T("＋ Anexos"),attachNew,'outlined'),channels.length>1?btn(T("Monitorar salas"),showChatMonitor,'outlined'):null,owner()&&canWrite()?btn(T("Gerenciar salas"),chatChannelManager,'outlined'):null].filter(Boolean)));p.append(box('chat-room-list',...channels.map(c=>btn((c.restricted?'🔒 ':'# ')+displayRoomTitle(c),()=>switchChatRoom(c.id),'pill'+(cid===c.id?' active':'')))),el('p','chat-room-summary muted tiny',room.restricted?T("Sala restrita · ")+displayRoomTitle(room):T("Conversa geral · ")+displayRoomTitle(room)));let messages=box('messages'),items=active('messages').filter(m=>(m.channelId||'general')===cid).slice().sort((a,b)=>(a.createdAt||'').localeCompare(b.createdAt||''));let prev=$('messages-chat');messages.id='messages-chat';for(let m of items){const author={id:m.authorId,name:m.authorName||member(m.authorId)?.name||(m.authorId?T("Membro"):T("Autor não registrado")),avatar:m.authorAvatar||member(m.authorId)?.avatar};const ownMsg=m.authorId===S.session.profile?.id;const msg=box('bubble'+(ownMsg?'':' teammate'),box('bubble-head',box('chat-author',personBadge(author,ownMsg?T("Você · "):''),el('small','muted tiny',[member(author.id)?.position,member(author.id)?.company].filter(Boolean).join(' · '))),el('span','',new Date(m.createdAt).toLocaleString(window.OrbisI18n.tag,{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}))),el('div','',m.text||''));for(let fileId of m.fileIds||[]){let f=find('files',fileId);if(!f||f.deletedAt){msg.append(el('small','dim',T("Anexo movido à lixeira.")));continue}appendChatMedia(msg,f,m.id+':'+f.id)}if(canWrite()&&(owner()||ownMsg))msg.append(btn('×',guarded(async()=>{if(confirm(T("Mover mensagem à lixeira? Os arquivos permanecem no Gerenciador.")))await mutate('message',{id:m.id},'delete')}),'subtle',T("Remover mensagem")));messages.append(msg)}
    if(!items.length)messages.append(empty(T("Conversa deste espaço."),T("Envie uma mensagem ou arquivo para os membros autorizados.")));let ta=textarea(S.chatDraft,T("Escreva uma mensagem…"));ta.id='chat-compose';ta.oninput=()=>S.chatDraft=ta.value;ta.disabled=!canWrite();let attach=box('attachments',...S.chatFiles.map(id=>find('files',id)).filter(f=>f&&(!f.channelId||f.channelId===cid)).map(f=>box('pill',document.createTextNode(chatMediaLabel(f)+' '),btn('×',()=>{S.chatFiles=S.chatFiles.filter(x=>x!==f.id);render()},'subtle',T("Remover anexo")))));let send=writeBtn(T("Enviar ↗"),guarded(async()=>{let text=ta.value.trim(),ids=S.chatFiles.slice();if(!text&&!ids.length)return;await mutate('message',{id:normalId(),text,fileIds:ids,channelId:cid});if(sp===S.space&&cid===S.chatChannel){S.chatDraft='';S.chatFiles=[];render()}}));ta.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key==='Enter'){e.preventDefault();send.click()}};recordEl=writeBtn(T("● Segure para gravar"),null,'outlined record-hold');bindRecording(recordEl);p.append(box('chat-layout',messages,attach,box('compose',ta,writeBtn(T("＋ Arquivo"),attachNew,'outlined'),recordEl,send)));requestAnimationFrame(()=>{if(messages.isConnected)messages.scrollTop=messages.scrollHeight})}
  // Local, verified, lazy attachment previews. No media is loaded simply by
  // constructing a card; PDF/video sources have smaller auto-preview limits.
  const THUMB_LIMIT={image:40*1024*1024,pdf:8*1024*1024,video:12*1024*1024};
  const THUMB_HEAVY_BYTES=48*1024*1024,THUMB_HEAVY_FILES=12,THUMB_CACHE_COUNT=64,THUMB_CACHE_BYTES=8*1024*1024;
  const thumbCache=new Map(),thumbJobs=new Map(),thumbQueue=[],thumbTargets=new Set(),thumbFailures=new Set();
  let thumbActive=0,thumbCacheBytes=0,thumbEpoch=0,thumbBudget={start:0,bytes:0,count:0};
  function chatImage(f){return /^image\/(jpeg|png|webp|gif|bmp|avif)$/i.test(f.mime||'')&&Number(f.bytes)<=THUMB_LIMIT.image}
  function thumbKind(f){return isPdf(f)?'pdf':mediaKind(f)==='video'?'video':chatImage(f)?'image':''}
  function thumbEligible(f){const k=thumbKind(f),n=Number(f.bytes);return !!k&&Number.isSafeInteger(n)&&n>0&&n<=THUMB_LIMIT[k]&&/^[a-f0-9]{64}$/i.test(f.sha256||'')}
  const thumbKey=(f,scope)=>draftHash(scope.token)+':'+scope.space+':'+f.id+':'+f.sha256+':'+f.updatedAt;
  function dropThumbCache(key){const v=thumbCache.get(key);if(!v)return;thumbCache.delete(key);thumbCacheBytes-=v.bytes;URL.revokeObjectURL(v.url)}
  function clearThumbTarget(im){im.removeAttribute('src');im.classList.remove('thumb-ready');thumbObserver.unobserve(im);thumbTargets.delete(im)}
  function clearThumbs(){thumbEpoch++;for(const im of thumbTargets)clearThumbTarget(im);for(const v of thumbJobs.values())v.controller.abort();thumbJobs.clear();thumbQueue.length=0;for(const key of [...thumbCache.keys()])dropThumbCache(key);thumbFailures.clear();thumbBudget={start:0,bytes:0,count:0}}
  function pruneThumbs(){for(const im of thumbTargets){const info=im._thumb;if(!im.isConnected||!info?.scope.allowed()){clearThumbTarget(im)}}for(const [k,v] of thumbCache)if(!v.scope.allowed())dropThumbCache(k);for(const v of thumbJobs.values())if(!v.scope.allowed())v.controller.abort()}
  function thumbVisible(job){return [...job.targets].some(im=>im.isConnected&&im._thumb?.near&&im._thumb.scope.allowed())}
  function thumbApply(im,entry){const i=im._thumb;if(im.isConnected&&i?.scope.allowed()&&entry.scope.allowed()){im.src=entry.url;im.classList.add('thumb-ready')}}
  function scheduleThumb(im){const i=im._thumb;if(!i||!im.isConnected||!i.scope.allowed()||!i.near)return;const key=i.key;if(thumbCache.has(key)){const entry=thumbCache.get(key);thumbCache.delete(key);thumbCache.set(key,entry);thumbApply(im,entry);return}if(thumbFailures.has(key))return;const pending=thumbJobs.get(key);if(pending){pending.targets.add(im);return}if(thumbQueue.length>=32)return;const job={key,f:i.f,kind:thumbKind(i.f),scope:i.scope,targets:new Set([im]),controller:new AbortController(),epoch:thumbEpoch};thumbJobs.set(key,job);thumbQueue.push(job);pumpThumbs()}
  const thumbObserver=new IntersectionObserver(entries=>{for(const e of entries){const im=e.target,i=im._thumb;if(!i||!im.isConnected){clearThumbTarget(im);continue}i.near=e.isIntersecting;if(i.near)scheduleThumb(im)}},{rootMargin:'100px'});
  function observeThumb(im,f){if(!thumbEligible(f))return;const scope=mediaScope(f);im._thumb={f,scope,key:thumbKey(f,scope),near:false};thumbTargets.add(im);thumbObserver.observe(im)}
  function heavyThumbBudget(job){if(job.kind==='image')return true;const now=Date.now();if(now-thumbBudget.start>=60000)thumbBudget={start:now,bytes:0,count:0};const bytes=Number(job.f.bytes);if(thumbBudget.bytes+bytes>THUMB_HEAVY_BYTES||thumbBudget.count>=THUMB_HEAVY_FILES)return false;thumbBudget.bytes+=bytes;thumbBudget.count++;return true}
  function thumbAllowed(job){return job.epoch===thumbEpoch&&!job.controller.signal.aborted&&job.scope.allowed()}
  async function verifiedThumbBlob(job){const f=job.f,signal=job.controller.signal;if(!thumbAllowed(job)||!thumbEligible(f))throw Error(T("Prévia indisponível."));const response=await request('download',{raw:true,space:job.scope.space,query:{id:f.id},signal});const length=response.headers.get('Content-Length');if(length&&Number(length)!==Number(f.bytes))throw Error(T("Tamanho divergente."));const reader=response.body?.getReader();if(!reader)throw Error(T("Prévia indisponível."));const chunks=[],h=new StreamSHA256();let count=0;try{for(;;){const {done,value}=await reader.read();if(done)break;count+=value.byteLength;if(count>Number(f.bytes)||!thumbAllowed(job))throw Error(T("Arquivo ou sessão alterados."));h.update(value);chunks.push(value)}}catch(e){await reader.cancel().catch(()=>{});throw e}if(count!==Number(f.bytes)||h.hex()!==f.sha256.toLowerCase()||!thumbAllowed(job))throw Error(T("Original alterado ou acesso revogado."));return new Blob(chunks,{type:job.kind==='pdf'?'application/pdf':mediaMime(f)})}
  function thumbCanvas(w,h){if(!Number.isFinite(w)||!Number.isFinite(h)||w<1||h<1)throw Error(T("Dimensões inválidas."));const scale=Math.min(1,360/Math.max(w,h)),c=document.createElement('canvas');c.width=Math.max(1,Math.round(w*scale));c.height=Math.max(1,Math.round(h*scale));return c}
  function thumbAsJpeg(canvas){return new Promise((resolve,reject)=>canvas.toBlob(b=>b?resolve(b):reject(Error(T("Prévia indisponível."))),'image/jpeg',.82))}
  async function rasterThumb(blob,job){let bitmap,url;try{if(window.createImageBitmap)bitmap=await createImageBitmap(blob);else{url=URL.createObjectURL(blob);bitmap=new Image();bitmap.src=url;await bitmap.decode()}if(!thumbAllowed(job)||bitmap.width*bitmap.height>32_000_000)throw Error(T("Imagem acima do limite da prévia."));const c=thumbCanvas(bitmap.width,bitmap.height);c.getContext('2d').drawImage(bitmap,0,0,c.width,c.height);return await thumbAsJpeg(c)}finally{bitmap?.close?.();if(url)URL.revokeObjectURL(url)}}
  function mediaEvent(target,event,signal){return new Promise((resolve,reject)=>{if(signal.aborted)return reject(new DOMException(T("Prévia cancelada"),'AbortError'));const clean=()=>{target.removeEventListener(event,ok);target.removeEventListener('error',fail);signal.removeEventListener('abort',abort)};const ok=()=>{clean();resolve()},fail=()=>{clean();reject(Error(T("Codec indisponível.")))},abort=()=>{clean();reject(new DOMException(T("Prévia cancelada"),'AbortError'))};target.addEventListener(event,ok,{once:true});target.addEventListener('error',fail,{once:true});signal.addEventListener('abort',abort,{once:true})})}
  async function videoThumb(blob,job){const v=document.createElement('video'),signal=job.controller.signal,url=URL.createObjectURL(blob);v.preload='auto';v.muted=true;v.playsInline=true;v.disableRemotePlayback=true;try{const loaded=mediaEvent(v,'loadeddata',signal);v.src=url;await loaded;if(!thumbAllowed(job)||!v.videoWidth||!v.videoHeight||v.videoWidth*v.videoHeight>12_000_000)throw Error(T("Dimensões do vídeo acima do limite."));if(Number.isFinite(v.duration)&&v.duration>.5){const sought=mediaEvent(v,'seeked',signal);v.currentTime=Math.min(1,v.duration*.15);await sought}if(!thumbAllowed(job))throw Error(T("Prévia cancelada."));const c=thumbCanvas(v.videoWidth,v.videoHeight);c.getContext('2d').drawImage(v,0,0,c.width,c.height);return await thumbAsJpeg(c)}finally{v.pause();v.removeAttribute('src');v.load();URL.revokeObjectURL(url)}}
  async function pdfThumb(blob,job){let loading,page,render;const signal=job.controller.signal;const abort=()=>{try{render?.cancel()}catch{};loading?.destroy()?.catch(()=>{})};signal.addEventListener('abort',abort,{once:true});try{const pdfjs=await import('./pdf.min.mjs');if(!thumbAllowed(job))throw Error(T("Prévia cancelada."));pdfjs.GlobalWorkerOptions.workerSrc=new URL('pdf.worker.min.mjs',location.href).href;loading=pdfjs.getDocument({data:new Uint8Array(await blob.arrayBuffer()),disableFontFace:true,isEvalSupported:false,useSystemFonts:false,disableAutoFetch:true,disableRange:true,disableStream:true,enableXfa:false,maxImageSize:12_000_000,canvasMaxAreaInBytes:24*1024*1024});loading.onPassword=()=>{loading.destroy().catch(()=>{})};if(!thumbAllowed(job)){await loading.destroy();throw Error(T("Prévia cancelada."))};const doc=await loading.promise;page=await doc.getPage(1);if(!thumbAllowed(job))throw Error(T("Prévia cancelada."));const raw=page.getViewport({scale:1});if(!Number.isFinite(raw.width)||!Number.isFinite(raw.height)||raw.width<1||raw.height<1)throw Error(T("Página inválida."));const view=page.getViewport({scale:Math.min(1,360/Math.max(raw.width,raw.height))});const c=thumbCanvas(view.width,view.height);render=page.render({canvasContext:c.getContext('2d'),viewport:view,background:'rgb(255,255,255)'});await render.promise;return await thumbAsJpeg(c)}finally{signal.removeEventListener('abort',abort);try{page?.cleanup()}catch{};try{await loading?.destroy()}catch{}}}
  async function runThumb(job){if(!thumbAllowed(job)||!thumbVisible(job)||!heavyThumbBudget(job))return;const timer=setTimeout(()=>job.controller.abort(),15000);try{const source=await verifiedThumbBlob(job);const mini=await (job.kind==='pdf'?pdfThumb(source,job):job.kind==='video'?videoThumb(source,job):rasterThumb(source,job));if(!thumbAllowed(job))return;if(mini.size>THUMB_CACHE_BYTES)return;const entry={url:URL.createObjectURL(mini),bytes:mini.size,scope:job.scope};thumbCache.set(job.key,entry);thumbCacheBytes+=entry.bytes;while(thumbCache.size>THUMB_CACHE_COUNT||thumbCacheBytes>THUMB_CACHE_BYTES)dropThumbCache(thumbCache.keys().next().value);for(const im of job.targets)thumbApply(im,entry)}catch(e){if(thumbAllowed(job)){thumbFailures.add(job.key);while(thumbFailures.size>64)thumbFailures.delete(thumbFailures.values().next().value)}}finally{clearTimeout(timer)}}
  function pumpThumbs(){while(thumbActive<2&&thumbQueue.length){const job=thumbQueue.shift();thumbActive++;runThumb(job).finally(()=>{if(thumbJobs.get(job.key)===job)thumbJobs.delete(job.key);thumbActive--;pumpThumbs()})}}
  function recordLabel(r){if(recordEl?.isConnected){recordEl.classList.toggle('recording',!!r);let seconds=r?.started?Math.floor((performance.now()-r.started)/1000):0;recordEl.textContent=r?(r.released?T("Enviando áudio…"):r.started?'● '+Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0')+T(" · solte para enviar"):T("Abrindo microfone…")):T("● Segure para gravar")}}
  function bindRecording(b){
    b.onpointerdown=e=>{if(e.button!==0||b.disabled)return;e.preventDefault();b.setPointerCapture(e.pointerId);startRecording(e.clientX,e.pointerId)};
    b.onpointermove=e=>{if(recording?.pointer===e.pointerId&&e.clientX<recording.x-90)stopRecorder(T("Gravação cancelada."))};
    b.onpointerup=e=>{if(recording?.pointer===e.pointerId)releaseRecorder()};
    b.onpointercancel=b.onlostpointercapture=e=>{if(recording?.pointer===e.pointerId&&!recording.released)stopRecorder()};
    b.onkeydown=e=>{if((e.key===' '||e.key==='Enter')&&!e.repeat){e.preventDefault();startRecording(0,-1)}else if(e.key==='Escape')stopRecorder(T("Gravação cancelada."))};
    b.onkeyup=e=>{if((e.key===' '||e.key==='Enter')&&recording?.pointer===-1){e.preventDefault();releaseRecorder()}};
    b.oncontextmenu=e=>e.preventDefault();
  }
  function cleanRecording(r){clearInterval(r.timer);clearTimeout(r.limit);r.stream?.getTracks().forEach(t=>t.stop());if(recording===r){recording=null;recordLabel(null)}}
  function stopRecorder(message=''){let r=recording;if(!r)return;r.cancelled=true;if(r.native)window.MirandeskAndroid?.cancelVoice?.(r.id);else if(r.rec?.state==='recording')r.rec.stop();cleanRecording(r);if(message)notify(message)}
  async function sendVoice(r,file){if(r.cancelled||!file.size||r.sp!==S.space||r.token!==S.token||r.channelId!==S.chatChannel)return cleanRecording(r);try{let saved=await uploadFiles([file],'',undefined,r.channelId);if(saved.length&&r.sp===S.space&&r.token===S.token&&r.channelId===S.chatChannel){await mutate('message',{id:r.id,text:'',fileIds:[saved[0].id],channelId:r.channelId});notify(T("Áudio enviado."))}}catch(e){notify(e.message||T("Não foi possível enviar o áudio."))}finally{cleanRecording(r);render()}}
  function releaseRecorder(){let r=recording;if(!r||r.released)return;r.released=true;if(!r.started||performance.now()-r.started<200){stopRecorder(T("Segure um pouco mais para gravar."));return}recordLabel(r);if(r.native){if(!window.MirandeskAndroid.finishVoice(r.id))stopRecorder(T("Não foi possível finalizar a gravação."))}else if(r.rec?.state==='recording')r.rec.stop();else stopRecorder()}
  async function startRecording(x,pointer){if(recording||!canWrite()||S.upload)return;let r={id:normalId(),sp:S.space,token:S.token,channelId:S.chatChannel,x,pointer,native:!!window.MirandeskAndroid?.startVoice,released:false};recording=r;recordLabel(r);try{if(r.native){if(!window.MirandeskAndroid.startVoice(r.id))throw Error(T("Não foi possível acessar o microfone."));return}if(!navigator.mediaDevices?.getUserMedia||!window.MediaRecorder)throw Error(T("Gravação não suportada neste navegador."));let stream=await navigator.mediaDevices.getUserMedia({audio:true});if(recording!==r||r.cancelled){stream.getTracks().forEach(t=>t.stop());return}r.stream=stream;let chunks=[],rec=r.rec=new MediaRecorder(stream);rec.ondataavailable=e=>{if(e.data.size)chunks.push(e.data)};rec.onerror=()=>stopRecorder(T("Não foi possível gravar. Verifique o microfone."));rec.onstop=()=>{r.stream.getTracks().forEach(t=>t.stop());if(r.cancelled)return;let mime=(rec.mimeType||'audio/webm').split(';')[0],ext=mime.includes('mp4')?'m4a':mime.includes('ogg')?'ogg':'webm';sendVoice(r,new File(chunks,voiceName(ext),{type:mime}))};rec.start();recordStarted(r)}catch(e){if(recording===r){cleanRecording(r);notify(e.name==='NotAllowedError'?T("Permita o microfone e segure novamente."):e.name==='NotReadableError'?T("Microfone indisponível. Feche outros apps que estejam gravando."):e.message)}}}
  function voiceName(ext){return T("Áudio ")+new Date().toISOString().replace(/[:.]/g,'-')+'.'+ext}
  function recordStarted(r){r.started=performance.now();r.timer=setInterval(()=>recordLabel(r),250);r.limit=setTimeout(()=>stopRecorder(T("Limite de 5 minutos atingido.")),300000);recordLabel(r)}
  window.mirandeskVoice=async(id,status,value)=>{let r=recording;if(!r||r.id!==id||!r.native)return;if(status==='started'){recordStarted(r);return}if(status==='error'){cleanRecording(r);notify(value);return}if(status==='ready'&&r.released){try{let parts=[];for(let i=0;i<Number(value);i+=65536){let str=window.MirandeskAndroid.readVoice(id,i);if(!str)throw Error(T("Áudio incompleto."));parts.push(Uint8Array.from(atob(str),c=>c.charCodeAt(0)));await new Promise(res=>setTimeout(res,0));if(recording!==r||r.cancelled)throw Error(T("Gravação cancelada."))}window.MirandeskAndroid.cancelVoice(id);let file=new File(parts,voiceName('m4a'),{type:'audio/mp4'});if(file.size!==Number(value))throw Error(T("Áudio incompleto."));await sendVoice(r,file)}catch(e){window.MirandeskAndroid.cancelVoice(id);cleanRecording(r);notify(e.message)}}};
  // PureRef-inspired free canvas: persisted positions/sizes; pointer drag and image paste.
  function boardDialog(board={}){let title=input('text',board.title||'',T("Nome do quadro"));title.required=true;dialog(board.id?T("Editar quadro"):T("Novo quadro"),[field(T("Título"),title),board.id?writeBtn(T("Mover quadro à lixeira"),guarded(async()=>{if(confirm(T("Mover o quadro à lixeira? Os arquivos originais permanecem no gerenciador."))){await mutate('board',{id:board.id},'delete');S.boardId='';$('dialog').close();render()}}),'danger'):null].filter(Boolean),async()=>{let id=board.id||normalId();await mutate('board',{id,title:title.value.trim()||T("Quadro sem título")});S.boardId=id;S.selectedItem='';S.boardPan={x:40,y:40,k:1};render()})}
  async function addBoardFiles(files,boardId,px,py){files=files.filter(f=>f.type.startsWith('image/'));if(!files.length){notify(T("Escolha imagens para esta referência."));return}let i=0;await uploadFiles(files,'',async f=>{if(S.boardId!==boardId)return;let dimensions=await imageDimensions(f).catch(()=>({w:250,h:250}));let w=Math.max(90,Math.min(340,dimensions.w)),h=Math.max(60,Math.min(600,Math.round(w*dimensions.h/dimensions.w)));await mutate('boardItem',{id:normalId(),boardId,fileId:f.id,kind:'image',text:'',x:Math.round(px+i*24),y:Math.round(py+i*24),w,h,z:nextZ(boardId)+i++})});render()}
  async function imageDimensions(f){let url=await getObjectURL(f,true);return new Promise((resolve,reject)=>{let im=new Image();im.onload=()=>resolve({w:im.naturalWidth,h:im.naturalHeight});im.onerror=reject;im.src=url})}
  // Reference-board gestures are separate from graph and dock gestures.
  // A single pointer moves/resizes an item unless Space/middle-button/pan mode
  // is active; two touch pointers always navigate the world, never persist an item.
  let boardKeys=null;
  document.addEventListener('keydown',e=>{if(!boardKeys?.valid()||S.view!=='boards'||$('dialog').open||e.target?.closest?.('input,textarea,select,[contenteditable=true]'))return;
    if(e.code==='Space'&&!e.ctrlKey&&!e.metaKey&&!e.altKey){if(e.target?.closest?.('button')&&!boardKeys.hovered())return;e.preventDefault();boardKeys.space(true);return}
    if((e.ctrlKey||e.metaKey)&&!e.altKey&&['+','=','-','_','Add','Subtract'].includes(e.key)){e.preventDefault();boardKeys.zoom(['+','=','Add'].includes(e.key)?1.25:.8)}});
  document.addEventListener('keyup',e=>{if(e.code==='Space')boardKeys?.space(false)});window.addEventListener('blur',()=>{boardKeys?.space(false);boardKeys?.cancel()});document.addEventListener('visibilitychange',()=>{if(document.hidden){boardKeys?.space(false);boardKeys?.cancel()}});
  function bindReferenceGestures(viewport,pan,records,apply,selectItem,commit,onPointer,zoomText){
    const clamp=(v,min,max)=>Math.max(min,Math.min(max,v));let gesture=null,spaceHeld=false,panMode=false,hover=false,lastTap=null;const pointers=new Map();
    const valid=()=>viewport.isConnected;const paint=()=>{apply();zoomText.textContent=Math.round(pan.k*100)+'%';viewport.style.setProperty('--board-handle-scale',String(1/pan.k));for(const record of records.values())record.node.classList.toggle('canvas-handles-zoom-in',Math.min(record.pos.w,record.pos.h)*pan.k<32)};
    const point=e=>{const r=viewport.getBoundingClientRect();return {x:e.clientX-r.left,y:e.clientY-r.top}},middle=(a,b)=>({x:(a.x+b.x)/2,y:(a.y+b.y)/2}),distance=(a,b)=>Math.max(1,Math.hypot(a.x-b.x,a.y-b.y));
    const updatePanClass=()=>{viewport.classList.toggle('canvas-panning-mode',spaceHeld||panMode);viewport.classList.toggle('canvas-panning',gesture?.kind==='pan'||gesture?.kind==='pinch')};
    const setSpace=on=>{spaceHeld=on;updatePanClass()};const zoomAt=(mult,p={x:viewport.clientWidth/2,y:viewport.clientHeight/2})=>{const old=pan.k,k=clamp(old*mult,.15,4);pan.x=p.x-(p.x-pan.x)*k/old;pan.y=p.y-(p.y-pan.y)*k/old;pan.k=k;paint()};
    const restore=()=>{if(gesture?.kind==='item'){Object.assign(gesture.record.pos,gesture.old);gesture.record.place()}};
    function cancel(){restore();gesture=null;const ids=[...pointers.keys()];pointers.clear();window.__dragCanvas=false;for(const id of ids)try{if(viewport.hasPointerCapture(id))viewport.releasePointerCapture(id)}catch{};updatePanClass()}
    function makePan(p){gesture={kind:'pan',start:p,old:{x:pan.x,y:pan.y}};updatePanClass()}
    function makePinch(){restore();const [a,b]=[...pointers.values()];const center=middle(a,b);gesture={kind:'pinch',baseK:pan.k,dist:distance(a,b),world:{x:(center.x-pan.x)/pan.k,y:(center.y-pan.y)/pan.k}};updatePanClass()}
    function moveItem(e,p){const g=gesture,dx=(p.x-g.start.x)/pan.k,dy=(p.y-g.start.y)/pan.k,o=g.old,pos=g.record.pos,c=g.corner;
      if(!c){pos.x=clamp(o.x+dx,-1000000,1000000);pos.y=clamp(o.y+dy,-1000000,1000000)}else{const west=c.includes('w'),north=c.includes('n');let w=clamp(o.w+(west?-dx:dx),70,100000),h=clamp(o.h+(north?-dy:dy),50,100000);if(e.shiftKey){const k=clamp(Math.abs(dx/o.w)>=Math.abs(dy/o.h)?w/o.w:h/o.h,Math.max(70/o.w,50/o.h),Math.min(100000/o.w,100000/o.h));w=o.w*k;h=o.h*k}pos.w=w;pos.h=h;pos.x=clamp(west?o.x+o.w-w:o.x,-1000000,1000000);pos.y=clamp(north?o.y+o.h-h:o.y,-1000000,1000000)}g.record.place();g.record.node.classList.toggle('canvas-handles-zoom-in',Math.min(pos.w,pos.h)*pan.k<32)
    }
    function start(e){if(!valid()||(e.pointerType!=='touch'&&e.button!==0&&e.button!==1)||pointers.has(e.pointerId))return;if(pointers.size&&e.pointerType!=='touch')return;e.preventDefault();try{viewport.focus({preventScroll:true})}catch{};const p=point(e);pointers.set(e.pointerId,p);window.__dragCanvas=true;try{viewport.setPointerCapture(e.pointerId)}catch{};
      if(pointers.size===2){makePinch();return}if(pointers.size>2)return;
      const itemNode=e.target.closest('.canvas-item'),record=itemNode?records.get(itemNode.dataset.id):null,corner=e.target.closest('.canvas-handle')?.dataset.corner||'';
      if(spaceHeld||panMode||e.button===1||!record){if(!record&&!spaceHeld&&!panMode)selectItem('');makePan(p)}else{selectItem(record.item.id);if(canWrite())gesture={kind:'item',record,corner:/^(nw|ne|sw|se)$/.test(corner)?corner:'',start:p,old:{...record.pos},id:e.pointerId};else gesture={kind:'read'};updatePanClass()}}
    function move(e){const p=point(e);onPointer({x:(p.x-pan.x)/pan.k,y:(p.y-pan.y)/pan.k});if(!pointers.has(e.pointerId)||!gesture)return;if(e.cancelable)e.preventDefault();pointers.set(e.pointerId,p);
      if(gesture.kind==='pinch'&&pointers.size>=2){const [a,b]=[...pointers.values()],center=middle(a,b),k=clamp(gesture.baseK*distance(a,b)/gesture.dist,.15,4);pan.k=k;pan.x=center.x-gesture.world.x*k;pan.y=center.y-gesture.world.y*k;paint()}
      else if(gesture.kind==='pan'){pan.x=gesture.old.x+p.x-gesture.start.x;pan.y=gesture.old.y+p.y-gesture.start.y;paint()}else if(gesture.kind==='item'&&gesture.id===e.pointerId)moveItem(e,p)}
    function finish(e){if(!pointers.has(e.pointerId))return;const canceled=e.type!=='pointerup';pointers.delete(e.pointerId);try{if(viewport.hasPointerCapture(e.pointerId))viewport.releasePointerCapture(e.pointerId)}catch{}
      if(pointers.size>=2){makePinch();return}if(pointers.size===1){makePan([...pointers.values()][0]);return}
      const last=gesture;gesture=null;window.__dragCanvas=false;updatePanClass();if(last?.kind!=='item')return;if(canceled||!valid()){Object.assign(last.record.pos,last.old);last.record.place();return}const changed=Object.keys(last.old).some(k=>Math.abs(last.record.pos[k]-last.old[k])>1);if(changed){lastTap=null;void commit(last.record,last.old)}else if(!last.corner&&e.pointerType==='mouse'&&last.record.edit){const now=Date.now();if(lastTap?.id===last.record.item.id&&now-lastTap.at<350){lastTap=null;last.record.edit()}else lastTap={id:last.record.item.id,at:now}}}
    viewport.addEventListener('pointerdown',start);viewport.addEventListener('pointermove',move);for(const name of ['pointerup','pointercancel','lostpointercapture'])viewport.addEventListener(name,finish);viewport.addEventListener('pointerenter',()=>hover=true);viewport.addEventListener('pointerleave',()=>hover=false);
    viewport.addEventListener('wheel',e=>{e.preventDefault();zoomAt(Math.exp(-e.deltaY*.0015),point(e))},{passive:false});
    const panToggle=btn(T("✋ Mover tela"),()=>{panMode=!panMode;panToggle.classList.toggle('active',panMode);panToggle.setAttribute('aria-pressed',String(panMode));updatePanClass()},'outlined',T("Mover canvas sem mover itens"));panToggle.setAttribute('aria-pressed','false');
    boardKeys={valid,hovered:()=>hover,space:setSpace,zoom:zoomAt,cancel};paint();return {zoom:zoomAt,panToggle,reset:()=>{Object.assign(pan,{x:40,y:40,k:1});paint()}}
  }
  function renderBoards(p,epoch){let boards=active('boards');if(!boards.some(b=>b.id===S.boardId))S.boardId=boards[0]?.id||'';let board=find('boards',S.boardId);p.append(heading(T("Referências."),T("Crie quadros livres. Arraste ou cole imagens, adicione notas e organize sua composição."),T("CRIAÇÃO / CANVAS"),[writeBtn(T("＋ Novo quadro"),()=>boardDialog())]));let side=box('split-list',...boards.map(b=>{let t=btn(b.title,()=>{S.boardId=b.id;S.selectedItem='';S.boardPan={x:40,y:40,k:1};render()},'listing'+(b.id===S.boardId?' active':''));return t}));if(!board){p.append(box('reference-layout',side,empty(T("Crie um quadro."),T("Monte o design de cidades, mapas e moodboards num canvas livre."),writeBtn(T("＋ Novo quadro"),()=>boardDialog()))));return}
    let viewport=box('canvas-viewport'),world=box('canvas-world'),pan=S.boardPan;let pointer={x:40,y:40};const sp=S.space,token=S.token,records=new Map();viewport.append(world,el('div','board-hint',T("Arraste item para mover · Espaço/ mão para mover tela · Ctrl +/− ou roda/pinça para zoom · Ctrl+V para colar")));let items=active('boardItems').filter(i=>i.boardId===board.id).sort((a,b)=>(a.z||0)-(b.z||0));if(!items.some(i=>i.id===S.selectedItem))S.selectedItem='';const apply=()=>world.style.transform='translate('+pan.x+'px,'+pan.y+'px) scale('+pan.k+')';const selected=()=>find('boardItems',S.selectedItem);let del=writeBtn(T("Remover item"),guarded(async()=>{let i=selected();if(i&&confirm(T("Remover o item do quadro? O original permanece em Arquivos."))){await mutate('boardItem',{id:i.id},'delete');S.selectedItem='';render()}}),'outlined');let front=writeBtn(T("Trazer à frente"),guarded(async()=>{let i=selected();if(i){await mutate('boardItem',{...i,z:nextZ(S.boardId)});render()}}),'outlined');let edit=writeBtn(T("Editar texto"),()=>{let i=selected();if(i?.kind==='text')textBoardDialog(board,i)},'outlined');function updateSelection(){world.querySelectorAll('.canvas-item').forEach(n=>n.classList.toggle('selected',n.dataset.id===S.selectedItem));del.disabled=!canWrite()||!selected();front.disabled=del.disabled;edit.disabled=del.disabled||selected()?.kind!=='text';for(const option of moreActions.options){const action=secondaryActions.get(option.value);if(action)option.disabled=action.disabled}moreActions.disabled=[...secondaryActions.values()].every(button=>button.disabled)}
    for(let item of items){let node=box('canvas-item'),content=box('canvas-content');node.dataset.id=item.id;let pos={x:Number(item.x)||0,y:Number(item.y)||0,w:Number(item.w)||200,h:Number(item.h)||160};const place=()=>{node.style.left=pos.x+'px';node.style.top=pos.y+'px';node.style.width=pos.w+'px';node.style.height=pos.h+'px'};place();if(item.kind==='text')content.append(el('div','canvas-note',item.text||''));else{let f=find('files',item.fileId);if(f&&!f.deletedAt&&f.mime.startsWith('image/')&&f.bytes<40*1024*1024){let image=el('img');image.alt=f.filename;node.append(content);content.append(image);getObjectURL(f,true).then(url=>{if(image.isConnected&&S.space===sp&&S.token===token)image.src=url}).catch(()=>{if(node.isConnected)content.append(el('span','notice tiny',T("Imagem indisponível")))})}else content.append(el('span','notice tiny',T("Arquivo indisponível")))}if(!content.parentElement)node.append(content);
      if(canWrite())for(const [corner,label] of [['nw',T("superior esquerdo")],['ne',T("superior direito")],['sw',T("inferior esquerdo")],['se',T("inferior direito")]]){const handle=box('canvas-handle canvas-corner-'+corner);handle.dataset.corner=corner;handle.title=T("Redimensionar pelo canto ")+label;handle.setAttribute('aria-hidden','true');node.append(handle)};const editItem=item.kind==='text'?()=>{if(canWrite()&&!viewport.classList.contains('canvas-panning-mode'))textBoardDialog(board,item)}:null;records.set(item.id,{node,pos,place,item,edit:editItem});world.append(node)}
    const zoomText=el('span','chip',Math.round(pan.k*100)+'%');const commit=guarded(async(record,old)=>{if(S.space!==sp||S.token!==token||S.boardId!==board.id||!canWrite()||!find('boards',board.id))return;const current=find('boardItems',record.item.id);if(!current||current.deletedAt||current.boardId!==board.id)return;const geometry=['x','y','w','h'];if(geometry.some(k=>Number(current[k])!==Number(record.item[k]))){notify(T("Este item foi alterado em outro dispositivo. Reabra o quadro."));render();return}try{await mutate('boardItem',{...current,x:Math.round(record.pos.x),y:Math.round(record.pos.y),w:Math.round(record.pos.w),h:Math.round(record.pos.h)})}catch(e){Object.assign(record.pos,old);record.place();throw e}if(S.space===sp&&S.boardId===board.id)render()});
    viewport.tabIndex=0;viewport.setAttribute('aria-label',T("Quadro de referências"));const controls=bindReferenceGestures(viewport,pan,records,apply,id=>{S.selectedItem=id;updateSelection()},commit,p=>pointer=p,zoomText);viewport.ondragover=e=>{if(canWrite())e.preventDefault()};viewport.ondrop=guarded(async e=>{if(!canWrite())return;e.preventDefault();e.stopPropagation();let r=viewport.getBoundingClientRect();await addBoardFiles([...e.dataTransfer.files],board.id,(e.clientX-r.left-pan.x)/pan.k,(e.clientY-r.top-pan.y)/pan.k)});viewport.onkeydown=guarded(async e=>{if((e.key==='Delete'||e.key==='Backspace')&&selected()&&!e.target.closest('input,textarea')){e.preventDefault();del.click()}});const editBoard=writeBtn('✎ '+board.title,()=>boardDialog(board),'outlined'),fromLibrary=writeBtn(T("Do acervo"),()=>chooseReference(board,pointer),'outlined');const secondaryActions=new Map([['board',editBoard],['library',fromLibrary],['front',front],['edit',edit],['remove',del]]);for(const action of secondaryActions.values())action.classList.add('board-secondary');const moreActions=select([['',T("Mais ações…")],['board',T("Editar quadro")],['library',T("Do acervo")],['front',T("Trazer à frente")],['edit',T("Editar texto")],['remove',T("Remover item")]],'');moreActions.className='board-more';moreActions.setAttribute('aria-label',T("Mais ações de referência"));moreActions.onchange=()=>{const action=secondaryActions.get(moreActions.value);moreActions.value='';if(action&&!action.disabled)action.click()};let toolbar=box('toolbar board-toolbar',editBoard,writeBtn(T("＋ Imagens"),()=>promptFiles(fs=>addBoardFiles(fs,board.id,pointer.x,pointer.y),true)),writeBtn(T("＋ Texto"),()=>textBoardDialog(board,{},pointer),'outlined'),fromLibrary,btn('−',()=>controls.zoom(.8),'outlined',T("Diminuir zoom")),zoomText,btn('＋',()=>controls.zoom(1.25),'outlined',T("Aumentar zoom")),btn('Reset',controls.reset,'outlined'),controls.panToggle,front,edit,del,moreActions);updateSelection();apply();p.append(toolbar,box('reference-layout',side,viewport));if(!items.length)world.append(el('div','board-hint',T("Adicione imagens ou texto.")));
    window.__boardPaste=files=>addBoardFiles(files,board.id,pointer.x,pointer.y);
  }
  document.addEventListener('paste',guarded(async e=>{if(S.view!=='boards'||$('dialog').open||!canWrite()||e.target.closest('input,textarea'))return;let fs=[...e.clipboardData.items].filter(x=>x.kind==='file'&&x.type.startsWith('image/')).map(x=>x.getAsFile()).filter(Boolean);if(fs.length){e.preventDefault();await window.__boardPaste?.(fs)}}));
  function textBoardDialog(board,item={},pos={x:30,y:30}){let content=textarea(item.text||'',T("Anotação visual"));content.required=true;dialog(item.id?T("Editar anotação"):T("Adicionar texto"),[field(T("Texto"),content)],async()=>{await mutate('boardItem',{id:item.id||normalId(),boardId:board.id,fileId:'',kind:'text',text:content.value,x:item.x??Math.round(pos.x),y:item.y??Math.round(pos.y),w:item.w||220,h:item.h||130,z:item.z??nextZ(board.id)});render()})}
  function chooseReference(board,pos){let files=active('files').filter(f=>f.mime.startsWith('image/'));if(!files.length){notify(T("Nenhuma imagem no acervo."));return}let f=select(files.map(a=>[a.id,a.filename]));dialog(T("Escolher imagem"),[field(T("Arquivo"),f)],async()=>{let item=find('files',f.value),d=await imageDimensions(item).catch(()=>({w:200,h:200}));let w=Math.min(340,Math.max(80,d.w)),h=Math.max(60,Math.min(600,Math.round(w*d.h/d.w)));await mutate('boardItem',{id:normalId(),boardId:board.id,fileId:item.id,kind:'image',text:'',x:Math.round(pos.x),y:Math.round(pos.y),w,h,z:nextZ(S.boardId)});render()})}
  // Optional assistant: only expressly selected material is sent. No task mutation by model.
  const utf8Length=s=>new TextEncoder().encode(s).length;
  function boundedText(s,max,multiline=true){s=String(s).replace(multiline?/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g:/[\x00-\x1f\x7f]/g,'');if(utf8Length(s)<=max)return s;let out='',n=0;for(const ch of s){let k=utf8Length(ch);if(n+k>max)break;out+=ch;n+=k}return out}
  async function fileExcerpt(f){let ext=(f.filename||'').split('.').at(-1).toLowerCase();if(f.bytes>80*1024*1024)throw Error(T("Arquivo demasiado grande para extração em memória. Selecione um trecho menor."));if(ext==='pdf'||f.mime==='application/pdf'){let res=await request('download',{raw:true,query:{id:f.id}});let bytes=new Uint8Array(await res.arrayBuffer());let pdfjs=await import('./pdf.min.mjs');pdfjs.GlobalWorkerOptions.workerSrc=new URL('pdf.worker.min.mjs',location.href).href;let job=pdfjs.getDocument({data:bytes,disableFontFace:true,isEvalSupported:false,useSystemFonts:false});let doc=await job.promise;let txt='',pages=Math.min(doc.numPages,24);try{for(let i=1;i<=pages&&txt.length<18000;i++){let page=await doc.getPage(i),data=await page.getTextContent();txt+=T("[Página ")+i+']\n'+data.items.map(v=>v.str||'').join(' ')+'\n';page.cleanup()}if(!txt.replace(/\[Página \d+\]/g,'').trim())throw Error(T("PDF sem camada de texto. Imagens digitalizadas exigem OCR."));return txt.slice(0,18000)+(pages<doc.numPages?T("\n[Trecho limitado a ")+pages+T(" páginas.]"):'')}finally{await job.destroy()}}
    if(f.mime.startsWith('text/')||['txt','md','csv','json','xml','yaml','yml','js','css','log'].includes(ext)){let res=await request('download',{raw:true,query:{id:f.id}});let rd=res.body.getReader(),decoder=new TextDecoder(),txt='';try{while(txt.length<18000){let x=await rd.read();if(x.done){txt+=decoder.decode();break}txt+=decoder.decode(x.value,{stream:true})}}finally{await rd.cancel().catch(()=>{})}return txt.slice(0,18000)}throw Error(T("Tipo sem extração textual automática. Cole um trecho manualmente."))}
  function renderAI(p){p.append(heading(T("Assistente."),T("Um chat opcional para trabalhar com o contexto que você escolher."),T("IA / CONTROLE PRIVADO")));const onlineEnabled=owner()&&!!S.session.ai?.onlineAvailable;if((S.aiMode==='online'&&!onlineEnabled)||!owner()){S.aiMode='off';S.aiKey='';S.aiModel=''}let mode=select([['off',T("Desligada")],['local',T("Local · Ollama")],['online',onlineEnabled?T("Online · OpenAI API"):T("Online · não configurada")]],S.aiMode);if(!onlineEnabled)mode.querySelector('option[value=online]').disabled=true;if(!owner())mode.querySelector('option[value=local]').disabled=true;mode.onchange=()=>{S.aiMode=mode.value;S.aiKey='';S.aiModel='';updateChrome();render()};let cfg=box('ai-config',field(T("Modo de IA"),mode),el('p','privacy',T("As funções de notas, tarefas, calendário, chat e arquivos não dependem da IA. Nenhuma ação será executada automaticamente.")));let history=active('aiMessages').sort((a,b)=>(a.createdAt||'').localeCompare(b.createdAt||''));if(S.aiMode==='off'){cfg.append(el('p','notice',owner()?T("IA desligada. Selecione um modo quando quiser usá-la."):T("A IA só pode ser usada pelo administrador deste espaço. Você pode consultar o histórico compartilhado.")));p.append(cfg);if(history.length)p.append(el('h2','',T("Histórico deste espaço")),box('messages',...history.map(aiBubble)));return}
    let model=input('text',S.aiModel||'',S.aiMode==='local'?T("Nome do modelo no Ollama (ex.: llama3.2)"):T("Modelo disponível na sua conta da API"));model.required=true;model.oninput=()=>S.aiModel=model.value;cfg.append(field(T("Modelo"),model));if(S.aiMode==='local'){cfg.append(el('p','privacy',T("A ponte no computador recebe somente solicitações autorizadas e as envia ao Ollama local. ")+(S.session.ai?.localAvailable?T("Ponte configurada."):T("Configure e abra a ponte antes do envio."))));if(owner())cfg.append(btn(T("Criar chave da ponte"),bridgeDialog,'outlined'))}else{let api=input('password',S.aiKey,T("Chave da sua API OpenAI"));api.autocomplete='off';api.oninput=()=>S.aiKey=api.value;cfg.append(field(T("Chave API (somente nesta sessão)"),api),el('p','privacy',T("A IA online envia apenas a mensagem e o contexto selecionado à API OpenAI. Pode haver cobrança pela API. Seu código de acesso e a chave não são armazenados nas mensagens.")))}
    let ctx=box('context-selects');for(let [type,label,records] of [['notes',T("Notas"),active('notes')],['tasks',T("Tarefas"),active('tasks')],['files',T("Arquivos"),active('files')]]){let choices=box('context-list');for(let item of records){let ck=input('checkbox');ck.checked=S.aiContext[type].has(item.id);ck.onchange=()=>ck.checked?S.aiContext[type].add(item.id):S.aiContext[type].delete(item.id);choices.append(append(el('label'),ck,el('span','',item.title||item.filename)))}if(!records.length)choices.append(el('span','dim tiny',T("Nenhum registro.")));ctx.append(box('',el('div','small-label',label),choices))}cfg.append(el('div','small-label',T("CONTEXTO AUTORIZADO / OPCIONAL")),ctx);
    let manual=textarea(S.aiManual||'',T("Trecho manual de um documento, imagem ou anotação (opcional)"));manual.oninput=()=>S.aiManual=manual.value;cfg.append(field(T("Trecho adicional autorizado"),manual),el('p','privacy',T("Arquivos TXT/Markdown e PDFs com texto podem fornecer trechos limitados. PDF digitalizado requer OCR; imagens e áudio não são interpretados automaticamente.")));
    let chat=box('messages',...history.map(aiBubble)),prompt=textarea(S.aiDraft,T("Pergunte à IA…"));prompt.oninput=()=>S.aiDraft=prompt.value;prompt.disabled=!canWrite();let progress=el('p','ai-status',S.aiJob?T("Solicitação em andamento…"):'');let send=writeBtn(T("Enviar para IA ↗"),guarded(async()=>{if(S.aiJob)return;let msg=prompt.value.trim(),mod=model.value.trim();if(!msg||!mod){notify(T("Informe o modelo e a mensagem."));return}if(S.aiMode==='online'&&!S.aiKey.trim()){notify(T("Informe sua chave da API."));return}
      let notes=[...S.aiContext.notes].filter(id=>active('notes').some(n=>n.id===id)),tasks=[...S.aiContext.tasks].filter(id=>active('tasks').some(n=>n.id===id)),files=[...S.aiContext.files].filter(id=>active('files').some(n=>n.id===id)),excerpts=[];if([notes,tasks,files].some(v=>v.length>30))throw Error(T("Selecione no máximo 30 itens de cada tipo."));const modeNow=S.aiMode,sp=S.space;
      if(modeNow==='online'&&!confirm(T("Enviar esta mensagem, ")+notes.length+T(" nota(s), ")+tasks.length+T(" tarefa(s) e trechos de ")+files.length+T(" arquivo(s) selecionado(s) para a API OpenAI? Pode haver cobrança na sua conta da API.")))return;
      send.disabled=true;progress.textContent=T("Preparando contexto selecionado…");try{for(let id of files){const f=find('files',id);try{let txt=await fileExcerpt(f);excerpts.push({fileId:id,label:boundedText(f.filename,240,false),text:boundedText(txt,30000)})}catch(e){notify(f.filename+': '+e.message);throw Error(T("Não foi possível extrair um dos arquivos. Desmarque-o ou forneça um trecho manual."))}}const delim=T("\n\n---\nTRECHO MANUAL AUTORIZADO PELO USUÁRIO:\n");if(utf8Length(msg)>32000)throw Error(T("A mensagem deve ter até 32.000 bytes de texto."));let manualText=manual.value.trim();if(manualText){let remaining=Math.min(18000,32000-utf8Length(msg)-utf8Length(delim));if(remaining<=0||utf8Length(manualText)>remaining)throw Error(T("Reduza o trecho manual para ")+Math.max(0,remaining)+T(" bytes de texto."));msg+=delim+boundedText(manualText,remaining)};if(S.space!==sp||S.aiMode!==modeNow)throw Error(T("Modo ou espaço alterado; envio cancelado."));let body={mode:modeNow,model:mod,prompt:msg,noteIds:notes,taskIds:tasks,fileIds:files,excerpts,...(modeNow==='online'?{consent:true,apiKey:S.aiKey.trim()}:{} )};S.aiDraft='';prompt.value='';progress.textContent=modeNow==='local'?T("Enviando à ponte local…"):T("Aguardando a API…");let r=await request('ai_submit',{method:'POST',space:sp,body});if(r.status==='done'){await reload();render();notify(T("Resposta recebida."))}else if(r.jobId){S.aiJob={id:r.jobId,space:sp};pollAI();render()}else throw Error(T("A IA não retornou uma resposta."))}finally{send.disabled=false}
    }));if(S.aiJob)send.disabled=true;
    p.append(cfg,box('chat-layout',chat,progress,box('compose',prompt,send)));requestAnimationFrame(()=>chat.scrollTop=chat.scrollHeight)}
  function aiBubble(m){let b=box('bubble '+(m.role==='assistant'?'assistant':''),box('bubble-head',el('span','',m.role==='assistant'?T("ASSISTENTE"):T("VOCÊ")),el('span','',fmtDate(m.createdAt))),el('div','',m.text||''));if(m.role==='assistant')b.append(btn(T("Copiar resposta"),guarded(async()=>{await navigator.clipboard.writeText(m.text||'');notify(T("Resposta copiada."))}),'subtle'));return b}
  async function pollAI(){let job=S.aiJob;if(!job)return;try{let r=await request('ai_status',{space:job.space,query:{jobId:job.id}});if(S.aiJob!==job)return;if(['done','error'].includes(r.status)){S.aiJob=null;await reload();render();notify(r.status==='done'?T("Resposta recebida."):(r.error||T("Falha na solicitação de IA.")));return}}catch(e){if(S.aiJob!==job)return;if(e.status===401||e.status===404){S.aiJob=null;notify(e.message);return}}if(S.aiJob===job)setTimeout(pollAI,2500)}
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
