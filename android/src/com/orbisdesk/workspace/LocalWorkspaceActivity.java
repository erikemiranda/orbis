package com.orbisdesk.workspace;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.Insets;
import android.net.Uri;
import android.net.http.SslError;
import android.os.*;
import android.provider.DocumentsContract;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.*;
import org.json.*;

/** Bundled local UI. No network endpoint, no remote session/token bridge, no remote page navigation. */
public final class LocalWorkspaceActivity extends Activity {
 private String tr(String value){return AppLocale.text(this,value);}

 static final String ACTION="local-action", CONNECT="connect", UPDATE="update";
 private static final String ORIGIN="https://orbis-local.invalid", HOME=ORIGIN+"/index.html";
 private static final Set<String> ASSETS=new HashSet<>(Arrays.asList("index.html","app.js","i18n.js","local-engine.js","style.css","android-layout.css","sha256.js","qrcode.js","monogram.svg","monogram.png","JetBrainsMono-Regular.woff2","IBMPlexSans-Variable.ttf","pdf.min.mjs","pdf.worker.min.mjs"));
 private static final int PICK=81,EXPORT=82,MIC=83;
 private WebView web;private LocalWorkspaceStore store;private volatile boolean trusted,destroyed,visible;private ValueCallback<Uri[]> chooser;private PermissionRequest microphone;
 private final ExecutorService disk=Executors.newSingleThreadExecutor();private Export pending;private boolean exportBusy;
 private void toast(String s){Toast.makeText(this,s,Toast.LENGTH_LONG).show();}
 private boolean access(){return trusted&&!destroyed;}
 private boolean page(String url){return HOME.equals(url)|| (url!=null&&url.startsWith(HOME+"?")&&!url.contains("#"));}
 private String mime(String file){if(file.endsWith(".js")||file.endsWith(".mjs"))return "text/javascript";if(file.endsWith(".css"))return "text/css";if(file.endsWith(".html"))return "text/html";if(file.endsWith(".png"))return "image/png";if(file.endsWith(".svg"))return "image/svg+xml";if(file.endsWith(".ttf"))return "font/ttf";return "font/woff2";}
 private WebResourceResponse blocked(){return new WebResourceResponse("text/plain","UTF-8",403,"Blocked",Collections.singletonMap("Cache-Control","no-store"),new ByteArrayInputStream(new byte[0]));}
 @Override public void onCreate(Bundle saved){
  super.onCreate(saved);store=new LocalWorkspaceStore(this);
  // The workspace uses its own non-routable origin. It never attaches MainActivity's bridge.
  // Match the connected Activity: Android 15+ enforces edge-to-edge.
  // Keep status/navigation bars, cutouts and the keyboard outside the WebView.
  getWindow().setStatusBarColor(MainActivity.BLACK);getWindow().setNavigationBarColor(MainActivity.BLACK);
  if(Build.VERSION.SDK_INT>=30)getWindow().setDecorFitsSystemWindows(false);
  else getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
  FrameLayout root=new FrameLayout(this);root.setBackgroundColor(MainActivity.BLACK);
  root.setOnApplyWindowInsetsListener((v,i)->{
   if(Build.VERSION.SDK_INT>=30){
    Insets sys=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());Insets ime=i.getInsets(WindowInsets.Type.ime());
    v.setPadding(sys.left,sys.top,sys.right,Math.max(sys.bottom,ime.bottom));
   }else v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());
   return i;
  });
  web=new WebView(this);web.setBackgroundColor(MainActivity.BLACK);web.setOverScrollMode(View.OVER_SCROLL_NEVER);root.addView(web,new FrameLayout.LayoutParams(-1,-1));setContentView(root);root.requestApplyInsets();
  WebSettings ws=web.getSettings();ws.setUseWideViewPort(true);ws.setLoadWithOverviewMode(false);ws.setJavaScriptEnabled(true);ws.setDomStorageEnabled(false);ws.setAllowFileAccess(false);ws.setAllowContentAccess(false);ws.setAllowFileAccessFromFileURLs(false);ws.setAllowUniversalAccessFromFileURLs(false);ws.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);ws.setGeolocationEnabled(false);ws.setSupportMultipleWindows(false);ws.setJavaScriptCanOpenWindowsAutomatically(false);ws.setMediaPlaybackRequiresUserGesture(true);ws.setSafeBrowsingEnabled(true);ws.setSupportZoom(false);
  // Interception and a strict CSP deny external HTTP(S). Non-routable host remains a fail-closed default.
  CookieManager.getInstance().setAcceptThirdPartyCookies(web,false);WebView.setWebContentsDebuggingEnabled(false);
  web.addJavascriptInterface(new Bridge(),"OrbisLocalNative");
  web.setWebViewClient(new WebViewClient(){
   @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return !r.isForMainFrame()||!page(r.getUrl().toString());}
   @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest req){
    Uri u=req.getUrl();String path=u.getPath();
    if(!req.isForMainFrame()&&("data".equals(u.getScheme())||req.getUrl().toString().startsWith("blob:"+ORIGIN+"/")))return null;
    if(!"GET".equals(req.getMethod())||!"https".equals(u.getScheme())||!"orbis-local.invalid".equals(u.getHost())||u.getPort()!=-1||u.getUserInfo()!=null||path==null||!path.startsWith("/"))return blocked();
    String file=path.substring(1);if(!ASSETS.contains(file)||req.isForMainFrame()&&!file.equals("index.html"))return blocked();
    try{Map<String,String> hdr=new HashMap<>();hdr.put("Cache-Control","no-store");hdr.put("X-Content-Type-Options","nosniff");hdr.put("Referrer-Policy","no-referrer");hdr.put("Content-Security-Policy","default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; media-src blob:; connect-src 'none'; font-src 'self'; object-src 'none'; frame-src 'none'; base-uri 'none'; form-action 'none'; worker-src 'self' blob:");return new WebResourceResponse(mime(file),file.endsWith(".woff2")||file.endsWith(".ttf")||file.endsWith(".png")?null:"UTF-8",200,"OK",hdr,getAssets().open("local-ui/"+file));}catch(IOException e){return blocked();}
   }
   @Override public void onPageStarted(WebView v,String url,Bitmap icon){trusted=page(url);if(!trusted)v.stopLoading();}
   @Override public void onReceivedSslError(WebView v,SslErrorHandler h,SslError e){trusted=false;h.cancel();}
   @Override public void onReceivedError(WebView v,WebResourceRequest r,WebResourceError e){if(r.isForMainFrame()){trusted=false;toast(tr("Não foi possível abrir o workspace local."));}}
   @Override public boolean onRenderProcessGone(WebView v,RenderProcessGoneDetail detail){trusted=false;v.destroy();web=null;new AlertDialog.Builder(LocalWorkspaceActivity.this).setTitle("Orbis").setMessage(tr("O componente de tela do Android foi encerrado. Seus dados salvos continuam protegidos.")).setPositiveButton(tr("Reabrir"),(d,x)->recreate()).setNegativeButton(tr("Fechar"),(d,x)->finish()).setCancelable(false).show();return true;}
  });
  web.setWebChromeClient(new WebChromeClient(){
   @Override public boolean onShowFileChooser(WebView v,ValueCallback<Uri[]> callback,FileChooserParams params){if(!access()||!visible||chooser!=null){callback.onReceiveValue(null);return true;}chooser=callback;try{Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE,params.getMode()==FileChooserParams.MODE_OPEN_MULTIPLE);ArrayList<String> accepted=new ArrayList<>();String[] types=params.getAcceptTypes();if(types!=null)for(String entry:types)if(entry!=null)for(String m:entry.split(",")){m=m.trim();if(m.contains("/")&&!m.equals("*/*")&&!m.startsWith("."))accepted.add(m);}if(!accepted.isEmpty())i.putExtra(Intent.EXTRA_MIME_TYPES,accepted.toArray(new String[0]));startActivityForResult(i,PICK);}catch(Exception e){chooser=null;callback.onReceiveValue(null);toast(tr("Seletor de arquivos indisponível."));}return true;}
   @Override public void onPermissionRequest(PermissionRequest r){if(!access()||!visible||!ORIGIN.equals(r.getOrigin().toString().replaceAll("/$",""))||!Arrays.equals(r.getResources(),new String[]{PermissionRequest.RESOURCE_AUDIO_CAPTURE})){r.deny();return;}if(checkSelfPermission(Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED)r.grant(r.getResources());else{if(microphone!=null)microphone.deny();microphone=r;requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO},MIC);}}
   @Override public void onPermissionRequestCanceled(PermissionRequest r){if(microphone==r)microphone=null;}
   @Override public void onGeolocationPermissionsShowPrompt(String o,GeolocationPermissions.Callback c){c.invoke(o,false,false);}
  });
  web.setDownloadListener((u,a,c,m,n)->toast(tr("Use o botão Baixar para exportar o arquivo original.")));
  web.loadUrl(HOME);
 }
 @Override public void onResume(){super.onResume();visible=true;if(web!=null)web.onResume();}
 @Override public void onPause(){visible=false;if(web!=null)web.onPause();super.onPause();}
 @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] grants){super.onRequestPermissionsResult(request,permissions,grants);if(request==MIC&&microphone!=null){PermissionRequest r=microphone;microphone=null;if(access()&&!isFinishing()&&grants.length==1&&grants[0]==PackageManager.PERMISSION_GRANTED)r.grant(r.getResources());else r.deny();}}
 private void exit(String action){if(!access()||!visible)return;Intent i=new Intent();i.putExtra(ACTION,action);setResult(RESULT_OK,i);finish();}
 @Override public void onBackPressed(){if(web==null){finish();return;}web.evaluateJavascript("(function(){if(window.mirandeskBack&&window.mirandeskBack())return true;var d=document.querySelector('dialog[open]');if(d){if(document.getElementById('dialog-close').hidden)return false;d.close();return true;}return false;})()",s->{if(!"true".equals(s))finish();});}
 @Override public void onDestroy(){destroyed=true;trusted=false;if(chooser!=null){chooser.onReceiveValue(null);chooser=null;}if(web!=null){web.removeJavascriptInterface("OrbisLocalNative");web.stopLoading();web.destroy();web=null;}disk.shutdown();super.onDestroy();}
 private static class Export {final String id,name,mime,sha;final long bytes;final int chunks;Export(String id,String name,String mime,long bytes,int chunks,String sha){this.id=id;this.name=name;this.mime=mime;this.bytes=bytes;this.chunks=chunks;this.sha=sha;}}
 private static String hex(byte[] b){StringBuilder s=new StringBuilder(64);for(byte v:b)s.append(String.format(java.util.Locale.ROOT,"%02x",v&255));return s.toString();}
 private void verify(Export e,OutputStream out)throws Exception{MessageDigest h=MessageDigest.getInstance("SHA-256");long n=0;for(int i=0;i<e.chunks;i++){byte[] part=store.readChunk(e.id,i);n+=part.length;h.update(part);if(out!=null)out.write(part);}if(n!=e.bytes||!hex(h.digest()).equals(e.sha))throw new IOException(tr("Arquivo incompleto."));}
 @Override protected void onActivityResult(int req,int result,Intent data){super.onActivityResult(req,result,data);
  if(req==PICK){ValueCallback<Uri[]> cb=chooser;chooser=null;if(cb==null)return;ArrayList<Uri> selected=new ArrayList<>();if(result==RESULT_OK&&data!=null){ClipData clips=data.getClipData();if(clips!=null){for(int i=0;i<clips.getItemCount();i++){Uri u=clips.getItemAt(i).getUri();if(selectedDocument(u))selected.add(u);}}else if(selectedDocument(data.getData()))selected.add(data.getData());}cb.onReceiveValue(selected.isEmpty()?null:selected.toArray(new Uri[0]));}
  if(req==EXPORT){Export e=pending;pending=null;if(e==null||result!=RESULT_OK||data==null||data.getData()==null||!"content".equals(data.getData().getScheme()))return;Uri uri=data.getData();exportBusy=true;disk.execute(()->{boolean ok=false;try{verify(e,null);try(OutputStream out=getContentResolver().openOutputStream(uri,"wt")){if(out==null)throw new IOException(tr("Destinatário indisponível."));verify(e,out);}ok=true;}catch(Exception ignored){}final boolean success=ok;runOnUiThread(()->{exportBusy=false;toast(success?tr("Arquivo original verificado e salvo."):tr("Falha ao exportar o original. O arquivo de origem foi mantido."));});});}
 }
 private boolean selectedDocument(Uri uri){return uri!=null&&"content".equals(uri.getScheme())&&uri.getAuthority()!=null&&!uri.getAuthority().startsWith(getPackageName())&&DocumentsContract.isDocumentUri(this,uri)&&checkUriPermission(uri,android.os.Process.myPid(),android.os.Process.myUid(),Intent.FLAG_GRANT_READ_URI_PERMISSION)==PackageManager.PERMISSION_GRANTED;}
 private class Bridge {
  @JavascriptInterface public String getAppLocale(){return access()?AppLocale.saved(LocalWorkspaceActivity.this):"";}
  @JavascriptInterface public boolean setAppLocale(String locale){if(!access()||!visible||!AppLocale.set(LocalWorkspaceActivity.this,locale))return false;runOnUiThread(()->AppLocale.refreshWidgets(LocalWorkspaceActivity.this));return true;}

  @JavascriptInterface public String readCatalog(){if(!access())return "!";try{return store.readCatalog();}catch(Exception e){return "!";}}
  @JavascriptInterface public String readLegacy(){if(!access())return "!";try{return PersonalStore.load(LocalWorkspaceActivity.this).db.toString();}catch(Exception e){return "!";}}
  @JavascriptInterface public boolean commitCatalog(long expected,String json){if(!access())return false;try{return store.commit(expected,json);}catch(Exception e){return false;}}
  @JavascriptInterface public boolean updateLegacyProfile(String data){if(!access())return false;try{JSONObject p=new JSONObject(data);PersonalModel legacy=PersonalStore.load(LocalWorkspaceActivity.this);legacy.setProfile(p.getString("name"),p.optString("position"),p.optString("company"),p.optString("avatar"),p.optString("avatarImage"));legacy.profile().put("id",p.getString("id"));PersonalStore.save(LocalWorkspaceActivity.this,legacy);return true;}catch(Exception e){return false;}}
  @JavascriptInterface public String readChunk(String id,int index){if(!access())return "!";try{return android.util.Base64.encodeToString(store.readChunk(id,index),android.util.Base64.NO_WRAP);}catch(Exception e){return "!";}}
  @JavascriptInterface public boolean writeChunk(String id,int index,String encoded){if(!access()||encoded==null||encoded.length()>350000)return false;try{store.writeChunk(id,index,android.util.Base64.decode(encoded,android.util.Base64.DEFAULT));return true;}catch(Exception e){return false;}}
  @JavascriptInterface public void deleteChunks(String id){if(access())try{store.deleteChunks(id);}catch(Exception ignored){}}
  @JavascriptInterface public boolean exportFile(String id,String name,String mime,long bytes,int chunks,String sha){
   if(!access()||!visible||!LocalWorkspaceStore.validId(id)||name==null||name.length()>240||name.matches(".*[\\\\/].*")||mime==null||!mime.matches("[A-Za-z0-9.+_-]+/[A-Za-z0-9.+_-]+")||bytes<0||bytes>100L*1024*1024||chunks<1||chunks>LocalWorkspaceStore.MAX_CHUNKS||sha==null||!sha.matches("[a-f0-9]{64}"))return false;
   runOnUiThread(()->{if(!access()||!visible||pending!=null||exportBusy)return;pending=new Export(id,name,mime,bytes,chunks,sha);Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(mime).putExtra(Intent.EXTRA_TITLE,name);try{startActivityForResult(i,EXPORT);}catch(Exception e){pending=null;toast(tr("Seletor de destino indisponível."));}});return true;
  }
  @JavascriptInterface public boolean openBrowser(String url){if(!access()||!visible||Build.VERSION.SDK_INT<28||url==null||(!url.isEmpty()&&QuickBrowserPolicy.normalize(url)==null))return false;runOnUiThread(()->{if(access()&&visible){Intent i=new Intent(LocalWorkspaceActivity.this,QuickBrowserActivity.class);i.putExtra(QuickBrowserActivity.URL,url);i.putExtra(AppLocale.EXTRA,AppLocale.get(LocalWorkspaceActivity.this));startActivity(i);}});return true;}
  @JavascriptInterface public void connectComputer(){if(access()&&visible)runOnUiThread(()->{try{JSONObject personal=new JSONObject(store.readCatalog()).getJSONObject("profile");if(personal.optString("name").trim().isEmpty()){toast(tr("Crie seu perfil antes de conectar ao computador."));return;}if(!updateLegacyProfile(personal.toString())){toast(tr("Não foi possível preparar seu perfil. Seus dados locais foram mantidos."));return;}exit(CONNECT);}catch(Exception e){toast(tr("Não foi possível abrir o perfil local."));}});}
  @JavascriptInterface public void checkUpdate(){if(access()&&visible)runOnUiThread(()->exit(UPDATE));}
  @JavascriptInterface public void closeLocal(){if(access()&&visible)runOnUiThread(()->finish());}
 }
}
