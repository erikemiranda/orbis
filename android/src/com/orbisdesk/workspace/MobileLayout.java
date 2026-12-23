package com.orbisdesk.workspace;
/** Bundled layout, available only to the verified paired origin as a CSS subresource. */
final class MobileLayout {
 static final String PATH="/__orbis_android_layout_v1.css";
 static final String ID="orbis-android-layout";
 static boolean matches(String url,Pairing pair){return pair!=null&&(pair.origin+PATH).equals(url)&&pair.matchesOrigin(url);}
 static boolean serves(String url,String method,boolean mainFrame,Pairing pair){return !mainFrame&&"GET".equals(method)&&matches(url,pair)&&pair==OriginPolicy.pairing();}
 static String script(Pairing pair){
  if(pair==null)return "";
  return "(function(){if(location.origin!=='"+pair.origin+"'||!['/','/index.html'].includes(location.pathname)||!document.head||document.getElementById('"+ID+"'))return;var l=document.createElement('link');l.id='"+ID+"';l.rel='stylesheet';l.href='"+PATH+"';document.head.appendChild(l);})();";
 }
}
