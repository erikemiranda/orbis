package com.orbisdesk.workspace;
import android.app.*;
import android.os.*;
import android.graphics.Color;
import android.net.Uri;
import android.net.http.SslError;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.ByteArrayInputStream;
import java.util.Collections;

/** Separate process and WebView data directory. No workspace JavaScript bridge. */
public final class QuickBrowserActivity extends Activity {
 private String uiLocale="en";
 private String tr(String value){return NativeStrings.text(uiLocale,value);}

 private static boolean initialized;private WebView web;private EditText address;private TextView status;
 static final String URL="quick-browser-url";
 private int dp(int v){return (int)(v*getResources().getDisplayMetrics().density+.5f);}
 private Button button(LinearLayout row,String text,Runnable run){Button b=new Button(this);b.setAllCaps(false);b.setText(text);b.setTextSize(13);row.addView(b,new LinearLayout.LayoutParams(0,dp(44),1));b.setOnClickListener(v->run.run());return b;}
 @Override public void onCreate(Bundle state){
  super.onCreate(state);
  String language=getIntent().getStringExtra(AppLocale.EXTRA);uiLocale=NativeStrings.valid(language)?language:AppLocale.get(this);
  if(Build.VERSION.SDK_INT<28){finish();return;}
  if(!initialized){WebView.setDataDirectorySuffix("quick_browser");initialized=true;}
  setTitle(tr("Navegador rápido"));
  LinearLayout root=new LinearLayout(this);root.setBackgroundColor(0xff202428);root.setOrientation(LinearLayout.VERTICAL);
  LinearLayout row=new LinearLayout(this);row.setOrientation(LinearLayout.HORIZONTAL);
  button(row,"‹",()->{if(web.canGoBack())web.goBack();});button(row,"›",()->{if(web.canGoForward())web.goForward();});button(row,"↻",()->{if(QuickBrowserPolicy.allowed(web.getUrl()))web.reload();});button(row,tr("Fechar"),this::finish);root.addView(row,new LinearLayout.LayoutParams(-1,-2));
  LinearLayout bar=new LinearLayout(this);bar.setPadding(dp(8),0,dp(8),0);bar.setOrientation(LinearLayout.HORIZONTAL);address=new EditText(this);address.setSingleLine(true);address.setTextColor(Color.WHITE);address.setHintTextColor(0xffaeb7c0);address.setTextSize(14);address.setHint("https://example.com");address.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI);address.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_GO|android.view.inputmethod.EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING);address.setSaveEnabled(false);bar.addView(address,new LinearLayout.LayoutParams(0,dp(48),1));Button go=new Button(this);go.setText(tr("Ir"));go.setAllCaps(false);go.setOnClickListener(v->navigate());bar.addView(go,new LinearLayout.LayoutParams(-2,dp(48)));root.addView(bar);
  status=new TextView(this);status.setTextColor(0xffaeb7c0);status.setTextSize(12);status.setPadding(dp(10),dp(4),dp(10),dp(4));status.setText(tr("Navegação HTTPS isolada · nenhum acesso ao workspace."));root.addView(status,new LinearLayout.LayoutParams(-1,-2));
  web=new WebView(this);web.setBackgroundColor(Color.WHITE);root.addView(web,new LinearLayout.LayoutParams(-1,0,1));setContentView(root);
  WebSettings s=web.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(false);s.setGeolocationEnabled(false);s.setJavaScriptCanOpenWindowsAutomatically(false);s.setSupportMultipleWindows(false);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);s.setSafeBrowsingEnabled(true);s.setSaveFormData(false);s.setMediaPlaybackRequiresUserGesture(true);
  CookieManager.getInstance().setAcceptThirdPartyCookies(web,false);
  web.setDownloadListener((u,a,c,m,n)->status.setText(tr("Downloads desativados neste navegador rápido.")));
  web.setWebChromeClient(new WebChromeClient(){
   @Override public void onPermissionRequest(PermissionRequest r){r.deny();}
   @Override public void onGeolocationPermissionsShowPrompt(String origin,GeolocationPermissions.Callback callback){callback.invoke(origin,false,false);}
   @Override public boolean onShowFileChooser(WebView w,ValueCallback<Uri[]> callback,FileChooserParams p){callback.onReceiveValue(null);status.setText(tr("Envio de arquivo desativado."));return true;}
  });
  web.setWebViewClient(new WebViewClient(){
   @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest request){boolean ok=QuickBrowserPolicy.allowed(request.getUrl().toString());if(!ok&&request.isForMainFrame())status.setText(tr("Link bloqueado: use um endereço HTTPS público."));return !ok;}
   @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest request){String u=request.getUrl().toString();if(QuickBrowserPolicy.allowed(u)||(!request.isForMainFrame()&&(u.startsWith("data:")||u.startsWith("blob:"))))return null;return new WebResourceResponse("text/plain","UTF-8",403,"Blocked",Collections.emptyMap(),new ByteArrayInputStream(new byte[0]));}
   @Override public void onPageStarted(WebView v,String url,android.graphics.Bitmap favicon){if(!QuickBrowserPolicy.allowed(url)){v.stopLoading();return;}address.setText(url);status.setText(tr("Carregando…"));}
   @Override public void onPageFinished(WebView v,String url){if(QuickBrowserPolicy.allowed(url)){address.setText(url);status.setText(tr("HTTPS · navegação isolada do workspace"));}}
   @Override public void onReceivedSslError(WebView v,SslErrorHandler h,SslError e){h.cancel();status.setText(tr("Certificado HTTPS inválido. Conexão cancelada."));}
   @Override public void onReceivedError(WebView v,WebResourceRequest r,WebResourceError e){if(r.isForMainFrame())status.setText(tr("Não foi possível abrir esta página."));}
  });
  address.setOnEditorActionListener((v,i,e)->{if(i==android.view.inputmethod.EditorInfo.IME_ACTION_GO){navigate();return true;}return false;});
  String initial=getIntent().getStringExtra(URL);if(QuickBrowserPolicy.allowed(initial)){address.setText(initial);navigate();}else address.requestFocus();
 }
 private void navigate(){String url=QuickBrowserPolicy.normalize(address.getText().toString());if(url==null){status.setText(tr("Informe um endereço HTTPS público válido."));return;}((android.view.inputmethod.InputMethodManager)getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(address.getWindowToken(),0);web.loadUrl(url);}
 @Override public void onBackPressed(){if(web!=null&&web.canGoBack())web.goBack();else super.onBackPressed();}
 @Override public void onDestroy(){if(web!=null){web.stopLoading();web.clearHistory();web.clearCache(true);web.destroy();web=null;CookieManager.getInstance().removeAllCookies(null);WebStorage.getInstance().deleteAllData();}super.onDestroy();}
}
