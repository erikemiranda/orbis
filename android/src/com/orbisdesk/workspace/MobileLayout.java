package com.orbisdesk.workspace;
/** Bundled layout, available only to the verified paired origin as a CSS subresource. */
final class MobileLayout {
 static final String PATH="/__orbis_android_layout_v1.css";
 static final String ID="orbis-android-layout";
 static boolean matches(String url,Pairing pair){return pair!=null&&(pair.origin+PATH).equals(url)&&pair.matchesOrigin(url);}
 static boolean serves(String url,String method,boolean mainFrame,Pairing pair){return !mainFrame&&"GET".equals(method)&&matches(url,pair)&&pair==OriginPolicy.pairing();}
 static String personalButtonScript(Pairing pair){
  if(pair==null)return "";return "(function(){if(location.origin!=='"+pair.origin+"'||!['/','/index.html'].includes(location.pathname)||document.getElementById('orbis-personal-home'))return;var c=document.querySelector('.sidebar-bottom');if(!c)return;var b=document.createElement('button');b.id='orbis-personal-home';b.type='button';b.className='subtle';b.textContent='← Meu espaço pessoal';b.onclick=function(){window.MirandeskAndroid.openPersonalWorkspace()};c.prepend(b);})();";
 }
 static String drawerButtonScript(Pairing pair){
  if(pair==null)return "";
  return "(function(){if(location.origin!=='"+pair.origin+"'||!['/','/index.html'].includes(location.pathname)||document.getElementById('android-drawer-close'))return;var c=document.getElementById('workspace-brand-sidebar'),m=document.getElementById('menu');if(!c||!m)return;var b=document.createElement('button');b.id='android-drawer-close';b.type='button';b.className='icon android-drawer-close';b.textContent='×';b.setAttribute('aria-label','Recolher navegação');b.title='Recolher navegação';b.addEventListener('click',function(){m.click()});c.appendChild(b);})();";
 }
 static String script(Pairing pair){
  if(pair==null)return "";
  return "(function(){if(location.origin!=='"+pair.origin+"'||!['/','/index.html'].includes(location.pathname)||!document.head||document.getElementById('"+ID+"'))return;var l=document.createElement('link');l.id='"+ID+"';l.rel='stylesheet';l.href='"+PATH+"';document.head.appendChild(l);})();";
 }
}
