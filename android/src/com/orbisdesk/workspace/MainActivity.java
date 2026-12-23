package com.orbisdesk.workspace;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.*;
import android.net.Uri;
import android.media.MediaRecorder;
import android.net.http.SslError;
import android.os.*;
import android.provider.*;
import android.webkit.*;
import android.view.*;
import android.widget.*;
import org.json.JSONObject;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;

public final class MainActivity extends Activity {
 private String tr(String value){return AppLocale.text(this,value);}

 static final int FILE_PICK=31,RECORD_PERMISSION=32,CREATE_DOCUMENT=33,INSTALL_PERMISSION=34,VOICE_PERMISSION=35,QR_PERMISSION=36,QR_SCAN=37,AVATAR_PICK=38,LOCAL_WORKSPACE=39;
 static final int BLACK=0xff24282d,WHITE=0xffe8eef0,MUTED=0xffb6bec6,ACCENT=0xff8fe3ca;
 private final Handler ui=new Handler(Looper.getMainLooper());
 private final ExecutorService worker=Executors.newSingleThreadExecutor();
 private final ExecutorService updates=Executors.newSingleThreadExecutor();
 private final ExecutorService releaseWorker=Executors.newSingleThreadExecutor();
 private WebView web;private FrameLayout root;private ScrollView overlayScroll;private LinearLayout overlay;private TextView overlayTitle,overlayDetail,publicUpdateStatus;private Button retry,changeComputer,pairConnect,offlineButton,pairScan,publicUpdateButton,languageButton;private EditText pairCode;private ProgressBar splashProgress;
 private volatile boolean trusted,visible,destroyed,personalMode;
 private boolean localWorkspaceOpen;
 private View personalView;private Button personalHome;private java.util.function.Consumer<String> avatarCallback;private long connectionEpoch;
 private volatile Pairing verifiedPair;private boolean connecting;private long lastScopeRefresh;
 private AlertDialog offlineDialog,offlineNoteDialog;
 private final BroadcastReceiver revokedReceiver=new BroadcastReceiver(){@Override public void onReceive(Context context,Intent intent){if(!personalMode&&Secrets.pairing(MainActivity.this)==null&&(verifiedPair!=null||!activeSession.isEmpty()||offlineDialog!=null&&offlineDialog.isShowing())){unpair();toast(tr("Seu acesso foi revogado. Solicite um novo convite."));}}};
 private volatile String activeSession="";
 private ValueCallback<Uri[]> chooser;
 private PermissionRequest pendingPermission;
 private ProgressDialog progress;
 private LinearLayout updateProgressCard;private TextView updateProgressTitle,updateProgressDetail;private ProgressBar updateProgressBar;private boolean pendingUpdateInstall;
 private Job currentJob;
 private PendingExport pendingExport;private boolean deferExport;
 private Uri pendingCompletedUri;private Api.Metadata pendingCompletedMeta;private String pendingCompletedMessage;
 private PublicRelease pendingUpdate,verifiedUpdate;
 private Future<?> releaseCheck;private long releaseEpoch=-1;private boolean manualReleaseCheck;
 private String lastPublicStatus="Orbis "+Updates.VERSION;
 private final ForegroundUpdateGate updateGate=new ForegroundUpdateGate();
 private AlertDialog updateOffer;
 private long lastProgressAt;
 private final Object voiceLock=new Object();
 private MediaRecorder voiceRecorder;
 private File voiceFile;
 private String voiceId="";
 private boolean voiceReady;
 private long voiceStarted;
 private void voiceEvent(String id,String status,String value){
  if(trusted&&web!=null&&!destroyed)web.evaluateJavascript("window.mirandeskVoice && window.mirandeskVoice("+JSONObject.quote(id)+","+JSONObject.quote(status)+","+JSONObject.quote(value)+")",null);
 }
 private void clearVoice(boolean report){
  synchronized(voiceLock){String id=voiceId;if(voiceRecorder!=null){try{voiceRecorder.reset();}catch(Exception ignored){}try{voiceRecorder.release();}catch(Exception ignored){}voiceRecorder=null;}if(voiceFile!=null){voiceFile.delete();voiceFile=null;}voiceId="";voiceReady=false;voiceStarted=0;if(report&&!id.isEmpty())voiceEvent(id,"error",tr("Gravação cancelada."));}
 }
 private void startVoiceNative(String id){
  if(!trusted||!visible||destroyed||activeSession.isEmpty()||!SessionAccess.canWrite(verifiedPair))return;
  synchronized(voiceLock){
   clearVoice(false);
   if(checkSelfPermission(Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED){voiceEvent(id,"error",tr("Permita o microfone e segure novamente."));requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO},VOICE_PERMISSION);return;}
   voiceId=id;
   try{
    voiceFile=File.createTempFile("voice-",".m4a",getCacheDir());
    voiceRecorder=new MediaRecorder();
    voiceRecorder.setAudioSource(MediaRecorder.AudioSource.MIC);
    voiceRecorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
    voiceRecorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);
    voiceRecorder.setAudioSamplingRate(44100);voiceRecorder.setAudioEncodingBitRate(96000);voiceRecorder.setAudioChannels(1);
    voiceRecorder.setOutputFile(voiceFile.getAbsolutePath());
    voiceRecorder.setMaxDuration(300000);voiceRecorder.setMaxFileSize(8*1024*1024);
    voiceRecorder.setOnErrorListener((r,w,e)->{if(r==voiceRecorder){clearVoice(false);voiceEvent(id,"error",tr("Microfone indisponível. Verifique a permissão e outros apps."));}});
    voiceRecorder.setOnInfoListener((r,w,e)->{if(r==voiceRecorder&&(w==MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED||w==MediaRecorder.MEDIA_RECORDER_INFO_MAX_FILESIZE_REACHED)){clearVoice(false);voiceEvent(id,"error",tr("Limite de gravação atingido."));}});
    voiceRecorder.prepare();voiceRecorder.start();voiceStarted=SystemClock.elapsedRealtime();voiceEvent(id,"started","");
   }catch(Exception e){clearVoice(false);voiceEvent(id,"error",tr("Não foi possível iniciar o microfone. Verifique a permissão e outros apps que estejam gravando."));}
  }
 }
 private void finishVoiceNative(String id){
  synchronized(voiceLock){if(!id.equals(voiceId)||voiceRecorder==null)return;
   try{if(SystemClock.elapsedRealtime()-voiceStarted<200)throw new IOException("short");voiceRecorder.stop();voiceRecorder.release();voiceRecorder=null;long len=voiceFile.length();if(len<=0||len>8*1024*1024)throw new IOException("size");voiceReady=true;voiceEvent(id,"ready",Long.toString(len));}
   catch(Exception e){clearVoice(false);voiceEvent(id,"error",tr("Gravação muito curta ou interrompida. Tente novamente."));}
  }
 }

 static final class Job {volatile boolean cancelled;volatile Future<?> future;UpdateDownloadStats updateStats;Runnable updateTick;}
 static final class PendingExport {final File temp;final Api.Metadata meta;PendingExport(File t,Api.Metadata m){temp=t;meta=m;}}
 @Override public void onCreate(Bundle saved){
  super.onCreate(saved);localWorkspaceOpen=saved!=null&&saved.getBoolean("localWorkspaceOpen");IntentFilter revokeFilter=new IntentFilter(TaskWidget.ACCESS_REVOKED);if(Build.VERSION.SDK_INT>=33)registerReceiver(revokedReceiver,revokeFilter,Context.RECEIVER_NOT_EXPORTED);else registerReceiver(revokedReceiver,revokeFilter);getWindow().setStatusBarColor(BLACK);getWindow().setNavigationBarColor(BLACK);
  if(Build.VERSION.SDK_INT>=30)getWindow().setDecorFitsSystemWindows(false);
  else getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
  cleanupOwnedPending();File[] stale=getCacheDir().listFiles((dir,name)->name.startsWith("voice-")&&name.endsWith(".m4a"));if(stale!=null)for(File f:stale)f.delete();createView();Pairing paired=Secrets.pairing(this);boolean forceShared=TaskWidget.OPEN.equals(getIntent().getAction())&&paired!=null;if(!forceShared)showPersonal();else verifyAndOpen(paired,false);
 }
 private String widgetUrl(Intent i){return i!=null&&TaskWidget.OPEN.equals(i.getAction())?WidgetTask.deepLink(i.getStringExtra(TaskWidget.KIND),i.getStringExtra(TaskWidget.SPACE),i.getStringExtra(TaskWidget.TASK),i.getBooleanExtra(TaskWidget.NEW,false)):OriginPolicy.base();}
 @Override public void onNewIntent(Intent i){super.onNewIntent(i);setIntent(i);if(web!=null&&TaskWidget.OPEN.equals(i.getAction())){if(personalMode&&Secrets.pairing(this)!=null)openPaired();else if(verifiedPair!=null&&verifiedPair==OriginPolicy.pairing())web.loadUrl(widgetUrl(i));}}
 @Override public void onSaveInstanceState(Bundle out){super.onSaveInstanceState(out);out.putBoolean("localWorkspaceOpen",localWorkspaceOpen);if(web!=null)web.saveState(out);}
 @Override public void onConfigurationChanged(Configuration c){super.onConfigurationChanged(c);if(root!=null)root.requestApplyInsets();}
 @Override public void onStart(){super.onStart();updateGate.start();pendingUpdate=null;}
 @Override public void onStop(){updateGate.stop();if(releaseCheck!=null)releaseCheck.cancel(true);releaseEpoch=-1;releaseCheck=null;TaskWidget.schedule(this);super.onStop();}
 @Override public void onResume(){super.onResume();visible=true;refreshLanguageLabels();if(web!=null)web.onResume();if(!personalMode)checkPublicUpdate(false);
  String token=activeSession;if(token.isEmpty())token=Secrets.get(this);if(!personalMode&&verifiedPair!=null&&Secrets.pairing(this)==null){unpair();toast(tr("Seu acesso foi revogado. Gere um novo convite no computador."));return;}if(!personalMode&&verifiedPair!=null&&OriginPolicy.session(token))recheckForeground(verifiedPair);if(!personalMode){maybeOfferUpdate(false);TaskWidget.requestForeground(this);}
  if(pendingUpdateInstall&&verifiedUpdate!=null){pendingUpdateInstall=false;installUpdate();}
  if(deferExport&&pendingExport!=null){PendingExport exp=pendingExport;pendingExport=null;deferExport=false;chooseDocument(exp);}
  if(pendingCompletedUri!=null){Uri uri=pendingCompletedUri;Api.Metadata m=pendingCompletedMeta;String message=pendingCompletedMessage;pendingCompletedUri=null;pendingCompletedMeta=null;pendingCompletedMessage=null;downloadComplete(uri,m,message);}

 }
 @Override public void onPause(){clearVoice(true);visible=false;if(web!=null)web.onPause();super.onPause();}
 @Override public void onDestroy(){
  clearVoice(false);destroyed=true;trusted=false;activeSession="";try{unregisterReceiver(revokedReceiver);}catch(Exception ignored){}closeOfflineDialogs();
  if(chooser!=null){chooser.onReceiveValue(null);chooser=null;}
  if(pendingPermission!=null){pendingPermission.deny();pendingPermission=null;}
  if(currentJob!=null)cancel(currentJob,false);
  if(pendingExport!=null){pendingExport.temp.delete();pendingExport=null;}
  worker.shutdownNow();updates.shutdownNow();releaseWorker.shutdownNow();
  if(progress!=null){progress.dismiss();progress=null;}if(updateOffer!=null)updateOffer.dismiss();
  if(web!=null){web.removeJavascriptInterface("MirandeskAndroid");web.stopLoading();web.destroy();web=null;}
  ui.removeCallbacksAndMessages(null);super.onDestroy();
 }
 private int d(float n){return (int)(getResources().getDisplayMetrics().density*n+.5f);}
 private TextView text(String s,float size,int color,boolean bold){TextView t=new TextView(this);t.setText(s);t.setTextSize(size);t.setTextColor(color);t.setGravity(Gravity.CENTER);t.setTypeface(Typeface.create("sans-serif",bold?Typeface.BOLD:Typeface.NORMAL));return t;}
 private void createView(){
  root=new FrameLayout(this);root.setBackgroundColor(BLACK);root.setOnApplyWindowInsetsListener((v,i)->{
   if(Build.VERSION.SDK_INT>=30){Insets sys=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());Insets ime=i.getInsets(WindowInsets.Type.ime());v.setPadding(sys.left,sys.top,sys.right,Math.max(sys.bottom,ime.bottom));}
   else v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());
   return i;
  });
  web=new WebView(this);web.setBackgroundColor(BLACK);web.setOverScrollMode(View.OVER_SCROLL_NEVER);web.setScrollBarStyle(View.SCROLLBARS_INSIDE_OVERLAY);
  root.addView(web,new FrameLayout.LayoutParams(-1,-1));
  overlay=new LinearLayout(this);overlay.setOrientation(LinearLayout.VERTICAL);overlay.setGravity(Gravity.CENTER);overlay.setBackgroundColor(BLACK);overlay.setPadding(d(28),d(20),d(28),d(20));
  ImageView icon=new ImageView(this);try(InputStream in=getAssets().open("monogram.png")){icon.setImageBitmap(BitmapFactory.decodeStream(in));}catch(Exception ignored){}icon.setScaleType(ImageView.ScaleType.FIT_CENTER);icon.setContentDescription("Orbis");overlay.addView(icon,new LinearLayout.LayoutParams(d(90),d(90)));
  overlayTitle=text("ORBIS",19,WHITE,true);overlayTitle.setLetterSpacing(.18f);LinearLayout.LayoutParams title=new LinearLayout.LayoutParams(-1,-2);title.topMargin=d(16);overlay.addView(overlayTitle,title);
  overlayDetail=text(tr("Abrindo seu espaço de trabalho…"),13,MUTED,false);LinearLayout.LayoutParams dp=new LinearLayout.LayoutParams(-1,-2);dp.topMargin=d(10);overlay.addView(overlayDetail,dp);
  splashProgress=new ProgressBar(this);LinearLayout.LayoutParams pp=new LinearLayout.LayoutParams(d(22),d(22));pp.topMargin=d(18);overlay.addView(splashProgress,pp);
  retry=new Button(this);retry.setText(tr("Tentar novamente"));retry.setAllCaps(false);retry.setVisibility(View.GONE);retry.setOnClickListener(v->{Pairing p=Secrets.pairing(this);if(p==null)showPairing("");else verifyAndOpen(p,false);});LinearLayout.LayoutParams rp=new LinearLayout.LayoutParams(-2,d(48));rp.topMargin=d(16);overlay.addView(retry,rp);
  pairCode=new EditText(this);pairCode.setSingleLine(true);pairCode.setTextSize(14);pairCode.setTextColor(WHITE);pairCode.setHintTextColor(MUTED);pairCode.setHint(tr("Cole o código orbis1|…"));pairCode.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);pairCode.setImeOptions(android.view.inputmethod.EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING|android.view.inputmethod.EditorInfo.IME_ACTION_GO);pairCode.setSaveEnabled(false);pairCode.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO);pairCode.setVisibility(View.GONE);LinearLayout.LayoutParams cp=new LinearLayout.LayoutParams(-1,d(54));cp.topMargin=d(16);overlay.addView(pairCode,cp);
  pairConnect=new Button(this);pairConnect.setText(tr("Conectar computador"));pairConnect.setAllCaps(false);pairConnect.setTextColor(ACCENT);pairConnect.setVisibility(View.GONE);pairConnect.setOnClickListener(v->submitPair());overlay.addView(pairConnect,new LinearLayout.LayoutParams(-2,d(48)));
  pairScan=new Button(this);pairScan.setText(tr("Escanear QR Code"));pairScan.setAllCaps(false);pairScan.setTextColor(ACCENT);pairScan.setVisibility(View.GONE);pairScan.setOnClickListener(v->scanQr());overlay.addView(pairScan,new LinearLayout.LayoutParams(-2,d(48)));
  pairCode.setOnEditorActionListener((v,a,event)->{if(a==android.view.inputmethod.EditorInfo.IME_ACTION_GO){submitPair();return true;}return false;});
  changeComputer=new Button(this);changeComputer.setText(tr("Trocar computador ou perfil"));changeComputer.setAllCaps(false);changeComputer.setVisibility(View.GONE);changeComputer.setOnClickListener(v->confirmChange());overlay.addView(changeComputer,new LinearLayout.LayoutParams(-2,d(48)));
  offlineButton=new Button(this);offlineButton.setText(tr("Consultar última sincronização"));offlineButton.setAllCaps(false);offlineButton.setVisibility(View.GONE);offlineButton.setOnClickListener(v->openOffline());overlay.addView(offlineButton,new LinearLayout.LayoutParams(-2,d(48)));
  publicUpdateStatus=text(lastPublicStatus,12,MUTED,false);overlay.addView(publicUpdateStatus,new LinearLayout.LayoutParams(-1,-2));
  personalHome=new Button(this);personalHome.setText(tr("← Meu espaço pessoal"));personalHome.setAllCaps(false);personalHome.setTextColor(ACCENT);personalHome.setOnClickListener(v->showPersonal());overlay.addView(personalHome,new LinearLayout.LayoutParams(-2,d(48)));
  publicUpdateButton=new Button(this);publicUpdateButton.setText(tr("Checar atualização"));publicUpdateButton.setTextColor(ACCENT);publicUpdateButton.setAllCaps(false);publicUpdateButton.setOnClickListener(v->checkPublicUpdate(true));overlay.addView(publicUpdateButton,new LinearLayout.LayoutParams(-2,d(48)));
  languageButton=new Button(this);languageButton.setAllCaps(false);languageButton.setText(tr("Idioma")+" · "+AppLocale.displayName(this));languageButton.setOnClickListener(v->{if(!connecting)AppLocale.choose(this,()->{refreshLanguageLabels();if(pairCode!=null&&pairCode.getVisibility()==View.VISIBLE)showPairing("");AppLocale.refreshWidgets(this);});});overlay.addView(languageButton,new LinearLayout.LayoutParams(-2,d(48)));

  overlayScroll=new ScrollView(this);overlayScroll.setFillViewport(true);overlayScroll.setBackgroundColor(BLACK);overlayScroll.addView(overlay,new ScrollView.LayoutParams(-1,-2));root.addView(overlayScroll,new FrameLayout.LayoutParams(-1,-1));
  WebSettings s=web.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(false);
  s.setAllowFileAccessFromFileURLs(false);s.setAllowUniversalAccessFromFileURLs(false);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);s.setSafeBrowsingEnabled(true);
  s.setJavaScriptCanOpenWindowsAutomatically(false);s.setSupportMultipleWindows(false);s.setGeolocationEnabled(false);s.setMediaPlaybackRequiresUserGesture(true);s.setDefaultTextEncodingName("UTF-8");
  s.setUseWideViewPort(true);s.setLoadWithOverviewMode(false);s.setSupportZoom(false);s.setBuiltInZoomControls(false);s.setDisplayZoomControls(false);
  CookieManager cookies=CookieManager.getInstance();cookies.setAcceptCookie(true);cookies.setAcceptThirdPartyCookies(web,false);
  WebView.setWebContentsDebuggingEnabled(false);
  web.addJavascriptInterface(new Bridge(),"MirandeskAndroid");web.setWebViewClient(new Client());web.setWebChromeClient(new Chrome());
  web.setDownloadListener((url,userAgent,contentDisposition,mimeType,contentLength)->{
   // Never send an arbitrary URL or an authenticated URL to another application.
   if(trusted)toast(tr("Use o botão Baixar no Orbis para salvar o arquivo privado."));
  });
  setContentView(root);root.requestApplyInsets();
 }
 private void refreshLanguageLabels(){if(retry==null)return;retry.setText(tr("Tentar novamente"));pairCode.setHint(tr("Cole o código orbis1|…"));pairConnect.setText(tr("Conectar computador"));pairScan.setText(tr("Escanear QR Code"));changeComputer.setText(tr("Trocar computador ou perfil"));offlineButton.setText(tr("Consultar última sincronização"));personalHome.setText(tr("← Meu espaço pessoal"));publicUpdateButton.setText(tr("Checar atualização"));if(languageButton!=null)languageButton.setText(tr("Idioma")+" · "+AppLocale.displayName(this));}
 private void showLoading(){if(!personalMode&&overlay!=null){overlayScroll.setVisibility(View.VISIBLE);overlay.setVisibility(View.VISIBLE);overlayTitle.setText("ORBIS");overlayDetail.setText(tr("Conectando ao computador pela rede local…"));splashProgress.setVisibility(View.VISIBLE);retry.setVisibility(View.GONE);pairCode.setVisibility(View.GONE);pairConnect.setVisibility(View.GONE);pairScan.setVisibility(View.GONE);changeComputer.setVisibility(View.GONE);offlineButton.setVisibility(View.GONE);}}
 private void showError(String s){if(!personalMode&&overlay!=null){overlayScroll.setVisibility(View.VISIBLE);overlay.setVisibility(View.VISIBLE);overlayTitle.setText("ORBIS");overlayDetail.setText(s);splashProgress.setVisibility(View.GONE);retry.setVisibility(View.VISIBLE);pairCode.setVisibility(View.GONE);pairConnect.setVisibility(View.GONE);pairScan.setVisibility(View.GONE);changeComputer.setVisibility(View.VISIBLE);offlineButton.setVisibility(OfflineSnapshot.exists(this)?View.VISIBLE:View.GONE);}}
 private void showPairing(String message){
  if(personalMode)return;trusted=false;verifiedPair=null;activeSession="";if(web!=null){web.stopLoading();web.setVisibility(View.GONE);}
  if(overlay==null)return;overlayScroll.setVisibility(View.VISIBLE);overlay.setVisibility(View.VISIBLE);overlayTitle.setText("ORBIS");overlayDetail.setText(message.isEmpty()?tr("No computador, gere um código de sincronização pessoal ou um convite de equipe. Cole o código ou escaneie o QR. Os dois aparelhos devem estar na mesma rede Wi-Fi."):message);
  splashProgress.setVisibility(View.GONE);retry.setVisibility(View.GONE);changeComputer.setVisibility(View.GONE);offlineButton.setVisibility(View.GONE);pairCode.setVisibility(View.VISIBLE);pairConnect.setVisibility(View.VISIBLE);pairScan.setVisibility(View.VISIBLE);pairConnect.setEnabled(true);
 }
 void pickPersonalAvatar(java.util.function.Consumer<String> callback){
  if(!personalMode||destroyed)return;avatarCallback=callback;
  Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
  try{startActivityForResult(i,AVATAR_PICK);}catch(ActivityNotFoundException e){avatarCallback=null;toast(tr("Seletor de imagens indisponível."));}
 }
 private void scanQr(){
  if(checkSelfPermission(Manifest.permission.CAMERA)!=PackageManager.PERMISSION_GRANTED){requestPermissions(new String[]{Manifest.permission.CAMERA},QR_PERMISSION);return;}
  try{startActivityForResult(new Intent(this,QrScanActivity.class),QR_SCAN);}catch(Exception e){toast(tr("Câmera indisponível. Cole o código."));}
 }
 private void submitPair(){
  if(connecting)return;try{
   Pairing p=Pairing.parse(pairCode.getText().toString());
   ((android.view.inputmethod.InputMethodManager)getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(pairCode.getWindowToken(),0);verifyAndOpen(p,true);
  }catch(IllegalArgumentException e){overlayDetail.setText(tr(e.getMessage()));}
 }
 private void leavePersonal(){
  personalMode=false;
  if(personalView!=null){root.removeView(personalView);personalView=null;}
 }
 private void showPersonal(){
  if(destroyed)return;connectionEpoch++;connecting=false;personalMode=true;trusted=false;verifiedPair=null;activeSession="";
  getPreferences(MODE_PRIVATE).edit().putBoolean("personalMode",true).apply();clearVoice(false);closeOfflineDialogs();
  if(currentJob!=null)cancel(currentJob,true);
  if(web!=null){web.stopLoading();web.removeJavascriptInterface("MirandeskAndroid");root.removeView(web);web.destroy();web=null;}
  if(overlayScroll!=null)overlayScroll.setVisibility(View.GONE);
  if(personalView!=null)root.removeView(personalView);
  if(!localWorkspaceOpen){localWorkspaceOpen=true;startActivityForResult(new Intent(this,LocalWorkspaceActivity.class),LOCAL_WORKSPACE);}

 }
 private void beginJoin(){
  try{if(!PersonalStore.load(this).configured()){showPersonal();return;}}catch(Exception e){toast(tr("Seu perfil pessoal não pôde ser aberto."));return;}
  setIntent(new Intent(this,MainActivity.class));leavePersonal();if(web==null)createView();showPairing("");
 }
 private void openPaired(){Pairing p=Secrets.pairing(this);if(p==null){beginJoin();return;}leavePersonal();if(web==null)createView();verifyAndOpen(p,false);}
 private void verifyAndOpen(Pairing p,boolean newPair){
  if(connecting||destroyed||personalMode)return;connecting=true;trusted=false;verifiedPair=null;long epoch=++connectionEpoch;showLoading();
  worker.execute(()->{try{
   SessionAccess access=Api.validate(p);
   if(newPair){
    JSONObject personal=PersonalModel.shareProfile(PersonalStore.load(this).profile());JSONObject session=Api.session(p);
    JSONObject remote=session.optJSONObject("profile");if(remote==null||!access.role.equals(session.optString("role")))throw new IOException(tr("Perfil remoto inválido."));
    ui.post(()->{if(destroyed||epoch!=connectionEpoch||personalMode)return;connecting=false;askShareProfile(p,access,personal,remote,epoch);});return;
   }
   ui.post(()->{if(destroyed||epoch!=connectionEpoch||personalMode)return;finishConnection(p,access,false);});
  }catch(Exception e){ui.post(()->{if(destroyed||epoch!=connectionEpoch||personalMode)return;connecting=false;String msg=tr("Não foi possível validar o computador. Verifique se o Orbis está aberto, a mesma rede Wi-Fi, o código e a permissão do firewall.");
    if(e instanceof Api.AuthorizationDenied){if(newPair)showPairing(tr("Convite inválido, expirado ou revogado. Solicite um novo código ao responsável pelo espaço."));else revokeCurrent(p);}else if(newPair)showPairing(msg);else showError(msg);
   });}});
 }
 private void askShareProfile(Pairing p,SessionAccess access,JSONObject personal,JSONObject remote,long epoch){
  String current=remote.optString("name","").trim(),name=personal.optString("name"),role=access.role;
  String note=current.isEmpty()?tr("Seu nome, avatar, cargo e empresa serão usados para identificar você no projeto."):tr("Este acesso já possui o perfil ")+current+tr(". Usar o seu perfil substituirá apenas os dados de apresentação desse acesso.");
  AlertDialog.Builder profileBuilder=new AlertDialog.Builder(this).setTitle(tr("Entrar como ")+name+"?")
   .setMessage(note+tr("\n\nPermissão do convite: ")+("owner".equals(role)?tr("Proprietário"):"write".equals(role)?tr("Edição"):tr("Leitura"))+tr(". Seu cargo não altera a permissão."))
   .setNegativeButton(tr("Cancelar"),(d,b)->showPairing(""));
  if(!current.isEmpty())profileBuilder.setNeutralButton(tr("Manter perfil do projeto"),(d,b)->finishConnection(p,access,true));
  AlertDialog dialog=profileBuilder.setPositiveButton(tr("Usar meu perfil"),(d,b)->{connecting=true;showLoading();worker.execute(()->{try{Api.updateProfile(p,personal);SessionAccess checked=Api.validate(p);ui.post(()->{if(!destroyed&&epoch==connectionEpoch&&!personalMode)finishConnection(p,checked,true);});}catch(Exception e){ui.post(()->{if(!destroyed&&epoch==connectionEpoch&&!personalMode){connecting=false;showPairing(tr("Não foi possível enviar o perfil ao projeto. Confira a conexão e tente novamente."));}});}});}).create();
  dialog.setOnCancelListener(d->showPairing(""));dialog.show();
 }
 private void finishConnection(Pairing p,SessionAccess access,boolean newPair){
  if(destroyed||personalMode)return;connecting=false;
  try{
   if(newPair){Secrets.save(this,p);NoteDraftStore.clear(this);TaskWidget.prefs(this).edit().clear().apply();TaskWidget.logout(this);OfflineSnapshot.clear(this);clearWebData();}
   if(!SessionAccess.install(access))throw new IOException(tr("Computador alterado."));OfflineSnapshot.prune(this,access);
   getPreferences(MODE_PRIVATE).edit().putBoolean("personalMode",false).apply();
   verifiedPair=p;pairCode.setText("");web.setVisibility(View.VISIBLE);web.clearSslPreferences();web.loadUrl(widgetUrl(getIntent()));TaskWidget.requestForeground(this);
  }catch(Exception e){if(newPair)showPairing(tr("Não foi possível salvar o pareamento."));else showError(tr("Computador indisponível. Tente novamente."));}
 }
 private void revokeCurrent(Pairing pair){
  if(pair==null||(OriginPolicy.pairing()!=null&&OriginPolicy.pairing()!=pair))return;
  if(OriginPolicy.pairing()==pair||verifiedPair==pair){unpair();toast(tr("Seu acesso foi revogado. Solicite ao responsável um novo convite."));}
 }
 private void recheckForeground(Pairing p){
  updates.execute(()->{try{SessionAccess access=Api.validate(p);if(SessionAccess.install(access))OfflineSnapshot.prune(this,access);}
   catch(Api.AuthorizationDenied denied){TaskWidget.revoke(this,p);ui.post(()->{if(!destroyed)revokeCurrent(p);});}
   catch(Exception e){ui.post(()->{if(!destroyed&&visible&&p==verifiedPair&&p==OriginPolicy.pairing()){trusted=false;verifiedPair=null;showError(tr("Computador indisponível. Reconecte pela mesma rede Wi-Fi ou consulte a última sincronização."));}});}});
 }
 private void clearWebData(){
  trusted=false;clearVoice(false);if(web!=null){web.stopLoading();web.clearCache(true);web.clearHistory();web.clearFormData();web.clearSslPreferences();}
  CookieManager.getInstance().removeAllCookies(null);WebStorage.getInstance().deleteAllData();
 }
 private void confirmChange(){
  new AlertDialog.Builder(this).setTitle(tr("Trocar computador ou perfil?")).setMessage(tr("Isso desconecta este celular e limpa a cópia temporária local. Seus dados no computador permanecem.")).setNegativeButton(tr("Cancelar"),null).setPositiveButton(tr("Desconectar"),(d,b)->unpair()).show();
 }
 private void unpair(){
  closeOfflineDialogs();trusted=false;verifiedPair=null;activeSession="";clearVoice(false);if(currentJob!=null)cancel(currentJob,true);
  
  NoteDraftStore.clear(this);Secrets.clear(this);OfflineSnapshot.clear(this);TaskWidget.prefs(this).edit().clear().apply();TaskWidget.logout(this);clearWebData();
  if(web!=null){root.removeView(web);web.removeJavascriptInterface("MirandeskAndroid");web.destroy();web=null;}
  createView();pairCode.setText("");showPersonal();
 }
 private TextView offlineLine(String value,int sp,boolean bold){
  TextView t=text(value,sp,WHITE,bold);t.setGravity(Gravity.START);t.setPadding(0,d(4),0,d(8));return t;
 }
 private void openOffline(){
  Pairing p=Secrets.pairing(this);worker.execute(()->{JSONObject snapshot=OfflineSnapshot.load(this,p);ui.post(()->{if(destroyed||p!=OriginPolicy.pairing())return;
   if(snapshot==null){toast(tr("Não há dados locais disponíveis. Conecte o computador."));return;}
   ScrollView scroll=new ScrollView(this);LinearLayout data=new LinearLayout(this);data.setOrientation(LinearLayout.VERTICAL);data.setPadding(d(18),d(8),d(18),d(8));scroll.addView(data);
   JSONObject space=snapshot.optJSONObject("space");long at=snapshot.optLong("syncedAt",0);String date=java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.DEFAULT,java.text.DateFormat.DEFAULT,AppLocale.locale(this)).format(new java.util.Date(at));
   data.addView(offlineLine((space==null?tr("Último espaço"):space.optString("name",tr("Último espaço")))+" · "+date+tr("\nSomente leitura. Conecte o PC para editar e sincronizar novamente."),14,false));
   for(String kind:new String[]{"notes","tasks","events"}){
    org.json.JSONArray list=snapshot.optJSONArray(kind);int n=list==null?0:list.length();data.addView(offlineLine(("notes".equals(kind)?tr("Notas"):"tasks".equals(kind)?tr("Tarefas"):tr("Calendário"))+" ("+n+")",17,true));
    for(int i=0;i<n;i++){JSONObject row=list.optJSONObject(i);if(row==null)continue;String title=row.optString("title",tr("Sem título"));
     if("notes".equals(kind)){Button open=new Button(this);open.setAllCaps(false);open.setText(title);open.setOnClickListener(v->{ScrollView note=new ScrollView(this);TextView body=offlineLine(row.optString("body",""),15,false);body.setPadding(d(20),d(12),d(20),d(12));note.addView(body);if(offlineNoteDialog!=null)offlineNoteDialog.dismiss();offlineNoteDialog=new AlertDialog.Builder(this).setTitle(title).setView(note).setPositiveButton(tr("Fechar"),null).create();offlineNoteDialog.show();});data.addView(open);}
     else if("tasks".equals(kind)){String dateTime=row.optString("dueDate");if(dateTime.isEmpty())dateTime=row.optString("startDate");String time=row.optString("dueTime");if(time.isEmpty())time=row.optString("startTime");data.addView(offlineLine(("done".equals(row.optString("status"))?"✓ ":"• ")+title+(dateTime.isEmpty()?"":" — "+dateTime+" "+time),14,false));}
     else{String event=row.optString("start","");try{event=java.time.Instant.parse(event).atZone(java.time.ZoneId.systemDefault()).format(java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.SHORT).withLocale(AppLocale.locale(this)));}catch(Exception ignored){}data.addView(offlineLine("• "+title+" — "+event,14,false));}
    }
   }
   closeOfflineDialogs();offlineDialog=new AlertDialog.Builder(this).setTitle("Orbis · Offline").setView(scroll).setPositiveButton(tr("Fechar"),null).create();offlineDialog.show();
  });});
 }
 private void closeOfflineDialogs(){if(offlineNoteDialog!=null){offlineNoteDialog.dismiss();offlineNoteDialog=null;}if(offlineDialog!=null){offlineDialog.dismiss();offlineDialog=null;}}
 private void ready(){if(!personalMode&&overlay!=null&&verifiedPair!=null&&trusted){overlay.setVisibility(View.GONE);overlayScroll.setVisibility(View.GONE);}}
 private WebResourceResponse blocked(){
  return new WebResourceResponse("text/plain","UTF-8",403,"Blocked",Collections.singletonMap("Cache-Control","no-store"),new ByteArrayInputStream(new byte[0]));
 }
 private final class Client extends WebViewClient {
  @Override public boolean shouldOverrideUrlLoading(WebView view,WebResourceRequest req){
   String url=req.getUrl().toString();
   if(req.isForMainFrame()?OriginPolicy.top(url):OriginPolicy.trusted(url))return false;
   // Internal blob URLs may support image previews only; never navigate the top document to them.
   if(!req.isForMainFrame())return true;
   if(req.hasGesture()&&OriginPolicy.external(url)){externalLink(req.getUrl());}
   return true;
  }
  @Override public WebResourceResponse shouldInterceptRequest(WebView view,WebResourceRequest req){
   String url=req.getUrl().toString();Pairing pair=verifiedPair;
   if(trusted&&MobileLayout.serves(url,req.getMethod(),req.isForMainFrame(),pair)){
    try{return new WebResourceResponse("text/css","UTF-8",200,"OK",Collections.singletonMap("Cache-Control","no-store"),getAssets().open("android-layout.css"));}catch(IOException ignored){return blocked();}
   }
   if(MobileLayout.matches(url,pair))return blocked();
   if(req.isForMainFrame()?OriginPolicy.top(url):OriginPolicy.trusted(url))return null;
   // Android may handle blob/data internally rather than invoking this callback. Allow only
   // trusted-origin blob image/recording references as subresources, never as main documents.
   if(!req.isForMainFrame()&&OriginPolicy.blob(url))return null;
   return blocked();
  }
  @Override public void onPageStarted(WebView w,String url,Bitmap favicon){
   if(personalMode){w.stopLoading();return;}clearVoice(false);trusted=verifiedPair!=null&&verifiedPair==OriginPolicy.pairing()&&OriginPolicy.top(url);
   if(!trusted){w.stopLoading();showError(tr("Navegação externa bloqueada."));return;}
   showLoading();
  }
  private void applyLayout(WebView w,String url){Pairing pair=verifiedPair;if(trusted&&pair!=null&&pair==OriginPolicy.pairing()&&w==web&&OriginPolicy.top(url)&&OriginPolicy.top(w.getUrl()))w.evaluateJavascript(MobileLayout.script(pair)+MobileLayout.personalButtonScript(pair)+MobileLayout.drawerButtonScript(pair),null);}
  @Override public void onPageCommitVisible(WebView w,String url){if(OriginPolicy.top(url)&&trusted){applyLayout(w,url);ready();}}
  @Override public void onPageFinished(WebView w,String url){if(OriginPolicy.top(url)&&trusted){applyLayout(w,url);ready();}}
  @Override public void onReceivedError(WebView w,WebResourceRequest r,WebResourceError e){
   if(r.isForMainFrame()){trusted=false;showError(tr("Computador indisponível. Abra o Orbis no PC e conecte ambos à mesma rede Wi-Fi."));}
  }
  @Override public void onReceivedHttpError(WebView w,WebResourceRequest r,WebResourceResponse e){
   if(r.isForMainFrame()){trusted=false;showError(tr("Servidor indisponível agora. Tente novamente em instantes."));}
  }
  @Override public void onReceivedSslError(WebView w,SslErrorHandler h,SslError error){
   Pairing p=verifiedPair;boolean valid=false;
   try{android.os.Bundle c=android.net.http.SslCertificate.saveState(error.getCertificate());byte[] der=c==null?null:c.getByteArray("x509-certificate");
    valid=p!=null&&p==OriginPolicy.pairing()&&OriginPolicy.trusted(error.getUrl())&&p.matchesPin(der)
        &&!error.hasError(SslError.SSL_EXPIRED)&&!error.hasError(SslError.SSL_NOTYETVALID)&&!error.hasError(SslError.SSL_DATE_INVALID)&&!error.hasError(SslError.SSL_INVALID);
   }catch(Exception ignored){}
   if(valid){h.proceed();return;}h.cancel();trusted=false;verifiedPair=null;showError(tr("O certificado do computador mudou ou não confere. Seus dados não foram enviados. Confira o pareamento."));
  }
  @Override public boolean onRenderProcessGone(WebView v,RenderProcessGoneDetail detail){
   clearVoice(false);trusted=false;root.removeView(v);v.destroy();web=null;new AlertDialog.Builder(MainActivity.this).setTitle("Orbis").setMessage(tr("O navegador do Android foi encerrado. Abra novamente para retomar.")).setPositiveButton(tr("Reabrir"),(d,x)->recreate()).setNegativeButton(tr("Fechar"),(d,x)->finish()).setCancelable(false).show();return true;
  }
 }
 boolean openQuickBrowser(String raw){
  if(Build.VERSION.SDK_INT<28){toast(tr("O navegador interno exige Android 9 ou superior."));return false;}
  if(raw==null)raw="";
  if(!activeSession.isEmpty()&&raw.contains(activeSession))return false;
  String url=raw.isEmpty()?"":QuickBrowserPolicy.normalize(raw);if(url==null)return false;
  startActivity(new Intent(this,QuickBrowserActivity.class).putExtra(QuickBrowserActivity.URL,url).putExtra(AppLocale.EXTRA,AppLocale.get(this)));return true;
 }
 private void externalLink(Uri uri){
  if(!activeSession.isEmpty()&&uri.toString().contains(activeSession)){toast(tr("Link com dados privados bloqueado."));return;}
  String url=uri.toString();if(QuickBrowserPolicy.allowed(url)&&Build.VERSION.SDK_INT>=28){
   new AlertDialog.Builder(this).setTitle(tr("Abrir link?")).setMessage(tr("Escolha o navegador isolado do aplicativo ou o navegador externo.")).setNegativeButton(tr("Cancelar"),null).setNeutralButton(tr("Externo"),(d,b)->openExternal(uri)).setPositiveButton(tr("Interno"),(d,b)->openQuickBrowser(url)).show();
  }else openExternal(uri);
 }
 private void openExternal(Uri uri){try{startActivity(new Intent(Intent.ACTION_VIEW,uri));}catch(ActivityNotFoundException e){toast(tr("Nenhum navegador disponível."));}}
 private final class Chrome extends WebChromeClient {
  @Override public boolean onShowFileChooser(WebView w,ValueCallback<Uri[]> c,FileChooserParams params){
   if(!trusted||!visible){c.onReceiveValue(null);return true;}
   if(chooser!=null)chooser.onReceiveValue(null);chooser=c;
   Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE);
   i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE,params.getMode()==FileChooserParams.MODE_OPEN_MULTIPLE);
   ArrayList<String> accepted=new ArrayList<>();
   String[] types=params.getAcceptTypes();if(types!=null)for(String entry:types)if(entry!=null)for(String m:entry.split(",")){m=m.trim();if(m.contains("/")&&!m.equals("*/*")&&!m.startsWith("."))accepted.add(m);}
   if(!accepted.isEmpty())i.putExtra(Intent.EXTRA_MIME_TYPES,accepted.toArray(new String[0]));
   try{startActivityForResult(i,FILE_PICK);}catch(Exception e){chooser.onReceiveValue(null);chooser=null;toast(tr("Seletor de arquivos não disponível."));}
   return true;
  }
  @Override public void onPermissionRequest(PermissionRequest req){
   runOnUiThread(()->{
    if(!trusted||!visible||!OriginPolicy.origin(req.getOrigin().toString())){req.deny();return;}
    if(pendingPermission!=null){pendingPermission.deny();pendingPermission=null;}
    ArrayList<String> permissions=new ArrayList<>();
    for(String resource:req.getResources()){
     if(PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(resource)&&checkSelfPermission(Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED)permissions.add(Manifest.permission.RECORD_AUDIO);
     else if(PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(resource)&&checkSelfPermission(Manifest.permission.CAMERA)!=PackageManager.PERMISSION_GRANTED)permissions.add(Manifest.permission.CAMERA);
    }
    if(permissions.isEmpty()){grantMedia(req);return;}
    pendingPermission=req;requestPermissions(permissions.toArray(new String[0]),RECORD_PERMISSION);
   });
  }
  @Override public void onPermissionRequestCanceled(PermissionRequest r){runOnUiThread(()->{if(pendingPermission==r)pendingPermission=null;});}
  @Override public void onGeolocationPermissionsShowPrompt(String origin,GeolocationPermissions.Callback cb){cb.invoke(origin,false,false);}
 }
 private void grantMedia(PermissionRequest req){
  if(!trusted||!OriginPolicy.origin(req.getOrigin().toString())){req.deny();return;}
  ArrayList<String> allowed=new ArrayList<>();
  for(String resource:req.getResources()){
   if(PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(resource)&&checkSelfPermission(Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED)allowed.add(resource);
   else if(PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(resource)&&checkSelfPermission(Manifest.permission.CAMERA)==PackageManager.PERMISSION_GRANTED)allowed.add(resource);
  }
  if(allowed.isEmpty())req.deny();else req.grant(allowed.toArray(new String[0]));
 }
 @Override public void onRequestPermissionsResult(int r,String[] permissions,int[] results){
  super.onRequestPermissionsResult(r,permissions,results);if(r==QR_PERMISSION){if(results.length>0&&results[0]==PackageManager.PERMISSION_GRANTED)scanQr();else toast(tr("Sem permissão de câmera. Você pode colar o código."));return;}if(r==RECORD_PERMISSION&&pendingPermission!=null){PermissionRequest req=pendingPermission;pendingPermission=null;grantMedia(req);}
 }
 private boolean selectedDocument(Uri uri){
  if(uri==null||!"content".equals(uri.getScheme())||uri.getAuthority()==null||uri.getAuthority().startsWith(getPackageName()))return false;
  // ACTION_OPEN_DOCUMENT grants explicit access to the document(s) the user picked.
  // Reject arbitrary providers' URI or our own private APK provider.
  if(!DocumentsContract.isDocumentUri(this,uri))return false;
  return checkUriPermission(uri,android.os.Process.myPid(),android.os.Process.myUid(),Intent.FLAG_GRANT_READ_URI_PERMISSION)==PackageManager.PERMISSION_GRANTED;
 }
 @Override protected void onActivityResult(int request,int result,Intent data){
  super.onActivityResult(request,result,data);
  if(request==LOCAL_WORKSPACE){localWorkspaceOpen=false;String action=result==RESULT_OK&&data!=null?data.getStringExtra(LocalWorkspaceActivity.ACTION):"";
   if(LocalWorkspaceActivity.CONNECT.equals(action)){openPaired();return;}
   if(LocalWorkspaceActivity.UPDATE.equals(action)){personalMode=true;overlayScroll.setVisibility(View.VISIBLE);overlay.setVisibility(View.VISIBLE);overlayTitle.setText(tr("ORBIS / ATUALIZAÇÕES"));overlayDetail.setText(tr("Verificação manual. Volte ao espaço pessoal quando terminar."));splashProgress.setVisibility(View.GONE);pairCode.setVisibility(View.GONE);pairConnect.setVisibility(View.GONE);pairScan.setVisibility(View.GONE);retry.setVisibility(View.GONE);changeComputer.setVisibility(View.GONE);offlineButton.setVisibility(View.GONE);checkPublicUpdate(true);return;}
   finish();return;
  }
  if(request==AVATAR_PICK){java.util.function.Consumer<String> callback=avatarCallback;avatarCallback=null;if(result==RESULT_OK&&data!=null&&data.getData()!=null&&callback!=null){Uri uri=data.getData();worker.execute(()->{try{String image=AvatarThumbnail.fromUri(this,uri);ui.post(()->{if(!destroyed&&personalMode)callback.accept(image);});}catch(Exception e){ui.post(()->toast(e.getMessage()==null?tr("Não foi possível criar o avatar."):tr(e.getMessage())));}});}return;}

  if(request==QR_SCAN){if(result==RESULT_OK&&data!=null){String code=data.getStringExtra(QrScanActivity.CODE);if(code!=null){pairCode.setText(code);submitPair();}}return;}
  if(request==FILE_PICK){
   ValueCallback<Uri[]> callback=chooser;chooser=null;if(callback==null)return;
   ArrayList<Uri> files=new ArrayList<>();if(result==RESULT_OK&&data!=null){
    ClipData clips=data.getClipData();if(clips!=null)for(int i=0;i<clips.getItemCount();i++){Uri u=clips.getItemAt(i).getUri();if(selectedDocument(u))files.add(u);}
    else if(selectedDocument(data.getData()))files.add(data.getData());
   }
   callback.onReceiveValue(files.isEmpty()?null:files.toArray(new Uri[0]));
  }else if(request==CREATE_DOCUMENT){
   PendingExport exp=pendingExport;pendingExport=null;if(exp==null)return;
   if(result!=RESULT_OK||data==null||data.getData()==null||!"content".equals(data.getData().getScheme())){exp.temp.delete();toast(tr("Exportação cancelada."));return;}
   exportDocument(exp,data.getData());
  }else if(request==INSTALL_PERMISSION){if(getPackageManager().canRequestPackageInstalls())installUpdate();else toast(tr("Permissão de instalação não concedida."));}
 }
 @Override public void onBackPressed(){
  if(personalMode){super.onBackPressed();return;}
  if(web==null){super.onBackPressed();return;}
  if(overlayScroll.getVisibility()==View.VISIBLE){if(!connecting){showPersonal();return;}super.onBackPressed();return;}
  web.evaluateJavascript("(function(){return typeof window.mirandeskCloseSelectPicker==='function'&&window.mirandeskCloseSelectPicker()===true;})()",answer->{if(!"true".equals(answer)&&!isFinishing())workspaceBackFallback();});
 }
 private void workspaceBackFallback(){
  if(web==null||isFinishing())return;
  if(web.canGoBack()){web.goBack();return;}
  // The web app can also handle its own modal/back-stack. If unavailable, leave normally.
  web.evaluateJavascript("(function(){if(typeof window.mirandeskBack==='function'){return !!window.mirandeskBack();}return false;})()",answer->{if(!"true".equals(answer)&&!isFinishing())MainActivity.super.onBackPressed();});
 }
 private final class Bridge {
  @JavascriptInterface public String getAppLocale(){Pairing p=verifiedPair;return trusted&&!destroyed&&p!=null&&p==OriginPolicy.pairing()?AppLocale.saved(MainActivity.this):"";}
  @JavascriptInterface public boolean setAppLocale(String locale){Pairing p=verifiedPair;if(!trusted||!visible||destroyed||p==null||p!=OriginPolicy.pairing()||!AppLocale.set(MainActivity.this,locale))return false;ui.post(()->{refreshLanguageLabels();AppLocale.refreshWidgets(MainActivity.this);});return true;}

  @JavascriptInterface public boolean openInternalBrowser(String url){
   if(!trusted||!visible||destroyed||Build.VERSION.SDK_INT<28||url==null||(!url.isEmpty()&&QuickBrowserPolicy.normalize(url)==null)||(!activeSession.isEmpty()&&url.contains(activeSession)))return false;
   ui.post(()->openQuickBrowser(url));return true;
  }

  private Pairing draftPair(String token,String space){
   Pairing p=verifiedPair;
   return trusted&&!destroyed&&p!=null&&p==OriginPolicy.pairing()&&p.token.equals(token)&&token.equals(activeSession)&&SessionAccess.canWrite(p)&&SessionAccess.allows(p,space)?p:null;
  }
  @JavascriptInterface public boolean storeNoteDraft(String token,String space,String id,String json){Pairing p=draftPair(token,space);return p!=null&&NoteDraftStore.save(MainActivity.this,SessionAccess.fingerprint(p),space,id,json);}
  @JavascriptInterface public String readNoteDraft(String token,String space,String id){Pairing p=draftPair(token,space);return p==null?"":NoteDraftStore.read(MainActivity.this,SessionAccess.fingerprint(p),space,id);}
  @JavascriptInterface public boolean deleteNoteDraft(String token,String space,String id){Pairing p=draftPair(token,space);return p!=null&&NoteDraftStore.delete(MainActivity.this,SessionAccess.fingerprint(p),space,id);}
  @JavascriptInterface public boolean startVoice(String id){
   if(!trusted||!visible||destroyed||activeSession.isEmpty()||!SessionAccess.canWrite(verifiedPair)||!OriginPolicy.id(id))return false;
   ui.post(()->startVoiceNative(id));return true;
  }
  @JavascriptInterface public boolean finishVoice(String id){
   if(!trusted||!visible||!OriginPolicy.id(id))return false;ui.post(()->finishVoiceNative(id));return true;
  }
  @JavascriptInterface public String readVoice(String id,int offset){
   if(!trusted||!visible||activeSession.isEmpty()||!OriginPolicy.id(id)||offset<0||offset%65536!=0)return "";
   synchronized(voiceLock){if(!voiceReady||!id.equals(voiceId)||voiceFile==null||offset>=voiceFile.length())return "";
    try(RandomAccessFile in=new RandomAccessFile(voiceFile,"r")){in.seek(offset);byte[] bytes=new byte[(int)Math.min(65536,in.length()-offset)];in.readFully(bytes);return android.util.Base64.encodeToString(bytes,android.util.Base64.NO_WRAP);}catch(Exception e){return "";}
   }
  }
  @JavascriptInterface public void cancelVoice(String id){if(trusted&&OriginPolicy.id(id))ui.post(()->{if(id.equals(voiceId))clearVoice(false);});}

  @JavascriptInterface public boolean downloadFile(String space,String id,String filename,String token){
   if(!trusted||!visible||!SessionAccess.allows(verifiedPair,space)||!OriginPolicy.id(id)||!OriginPolicy.session(token))return false;
   String session=activeSession;if(!session.isEmpty()&&!session.equals(token))return false;
   ui.post(()->{if(trusted&&visible&&!destroyed)download(space,id,filename,token);});return true;
  }
  @JavascriptInterface public boolean rememberSession(String token){
   if(!trusted||!OriginPolicy.session(token)||SessionAccess.get(verifiedPair)==null)return false;
   activeSession=token;ui.post(()->TaskWidget.sessionChanged(MainActivity.this));return true;
  }
  @JavascriptInterface public String restoreSession(){
   if(!trusted)return "";String token=Secrets.get(MainActivity.this);if(!OriginPolicy.session(token))return "";activeSession=token;return token;
  }
  @JavascriptInterface public void forgetSession(boolean manual){
   if(!trusted)return;activeSession="";ui.post(()->{if(manual)unpair();else{trusted=false;verifiedPair=null;clearVoice(false);TaskWidget.logout(MainActivity.this);showError(tr("Não foi possível abrir a sessão. Confira a conexão com o computador ou troque de computador."));}});
  }
  @JavascriptInterface public void revokeSession(){if(trusted){Pairing p=verifiedPair;ui.post(()->revokeCurrent(p));}}
  @JavascriptInterface public void openPersonalWorkspace(){if(trusted&&visible&&!destroyed)ui.post(()->new AlertDialog.Builder(MainActivity.this).setTitle(tr("Voltar ao meu espaço?")).setMessage(tr("Salve o que estiver editando. A conexão com o projeto fica guardada; seus espaços locais permanecem separados.")).setNegativeButton(tr("Cancelar"),null).setPositiveButton(tr("Voltar"),(d,b)->showPersonal()).show());}
  @JavascriptInterface public void changePairing(){if(trusted)ui.post(()->confirmChange());}
  @JavascriptInterface public boolean sessionReady(String token){
   if(!trusted||!OriginPolicy.session(token)||SessionAccess.get(verifiedPair)==null)return false;
   activeSession=token;ui.post(()->{maybeOfferUpdate(false);TaskWidget.requestForeground(MainActivity.this);});return true;
  }
  @JavascriptInterface public boolean cacheOfflineSnapshot(String json){
   Pairing p=verifiedPair;if(!trusted||p==null||p!=OriginPolicy.pairing()||!p.token.equals(activeSession))return false;
   return OfflineSnapshot.save(MainActivity.this,p,json);
  }
  @JavascriptInterface public boolean refreshTasksWidget(){if(!trusted)return false;Pairing p=verifiedPair;ui.post(()->{if(p!=null&&p==OriginPolicy.pairing()&&SystemClock.elapsedRealtime()-lastScopeRefresh>2500){lastScopeRefresh=SystemClock.elapsedRealtime();recheckForeground(p);}TaskWidget.requestForeground(MainActivity.this);});return true;}
  @JavascriptInterface public boolean checkPublicUpdate(){
   if(!trusted||!visible||destroyed)return false;ui.post(()->MainActivity.this.checkPublicUpdate(true));return true;
  }
  @JavascriptInterface public boolean checkForUpdate(String ignored){
   // Legacy bridge signature; no credential is used by the public release checker.
   return checkPublicUpdate();
  }
 }
 private void toast(String s){if(!destroyed)Toast.makeText(this,s==null?tr("Operação não concluída"):s,Toast.LENGTH_SHORT).show();}
 private Job begin(String title,String message){
  if(currentJob!=null){toast(tr("Aguarde a transferência atual."));return null;}
  Job j=new Job();currentJob=j;progress=new ProgressDialog(this);
  progress.setTitle(title);progress.setMessage(message);progress.setProgressStyle(ProgressDialog.STYLE_HORIZONTAL);progress.setMax(100);progress.setProgress(0);progress.setIndeterminate(true);progress.setCancelable(true);progress.setCanceledOnTouchOutside(false);progress.setButton(DialogInterface.BUTTON_NEGATIVE,tr("Cancelar"),(d,x)->cancel(j,true));progress.setOnCancelListener(d->cancel(j,true));
  progress.show();return j;
 }
 private Job beginUpdate(PublicRelease release){
  if(currentJob!=null){toast(tr("Aguarde a transferência atual."));return null;}
  Job j=new Job();j.updateStats=new UpdateDownloadStats(release.bytes,SystemClock.elapsedRealtime());currentJob=j;verifiedUpdate=null;pendingUpdateInstall=false;
  LinearLayout card=new LinearLayout(this);card.setOrientation(LinearLayout.VERTICAL);card.setPadding(d(12),d(10),d(12),d(8));card.setElevation(d(8));
  android.graphics.drawable.GradientDrawable bg=new android.graphics.drawable.GradientDrawable();bg.setColor(BLACK);bg.setCornerRadius(d(8));bg.setStroke(d(1),ACCENT);card.setBackground(bg);
  card.setClickable(false);card.setFocusable(false);
  TextView title=text(tr("Atualização")+" · Orbis "+release.versionName,13,WHITE,true);title.setGravity(Gravity.START);card.addView(title,new LinearLayout.LayoutParams(-1,-2));
  TextView detail=text("0% · 0 kbps",12,MUTED,false);detail.setGravity(Gravity.START);card.addView(detail,new LinearLayout.LayoutParams(-1,-2));
  ProgressBar bar=new ProgressBar(this,null,android.R.attr.progressBarStyleHorizontal);bar.setMax(100);bar.setProgress(0);bar.setIndeterminate(false);card.addView(bar,new LinearLayout.LayoutParams(-1,d(16)));
  Button stop=new Button(this);stop.setText(tr("Cancelar"));stop.setAllCaps(false);LinearLayout.LayoutParams sp=new LinearLayout.LayoutParams(-2,d(48));sp.gravity=Gravity.END;card.addView(stop,sp);stop.setOnClickListener(v->cancel(j,true));
  int available=getResources().getDisplayMetrics().widthPixels-root.getPaddingLeft()-root.getPaddingRight()-d(24);FrameLayout.LayoutParams frame=new FrameLayout.LayoutParams(Math.min(d(312),Math.max(d(140),available)),-2,Gravity.BOTTOM|Gravity.END);frame.setMargins(d(12),d(12),d(12),d(12));root.addView(card,frame);
  updateProgressCard=card;updateProgressTitle=title;updateProgressDetail=detail;updateProgressBar=bar;
  j.updateTick=new Runnable(){@Override public void run(){
   if(destroyed||currentJob!=j||j.cancelled||updateProgressCard!=card)return;
   UpdateDownloadStats.Sample sample=j.updateStats.sample(SystemClock.elapsedRealtime());
   updateProgressBar.setProgress(sample.percent);
   updateProgressTitle.setText((sample.received==sample.total?tr("Verificando APK…"):tr("Atualização"))+" · Orbis "+release.versionName);
   updateProgressDetail.setText(String.format(AppLocale.locale(MainActivity.this),"%d%% · %.0f kbps",sample.percent,sample.kilobitsPerSecond));
   ui.postDelayed(this,250);
  }};
  ui.postDelayed(j.updateTick,250);return j;
 }
 private void clearUpdateProgress(Job j){if(j.updateTick!=null){ui.removeCallbacks(j.updateTick);j.updateTick=null;}if(updateProgressCard!=null){root.removeView(updateProgressCard);updateProgressCard=null;updateProgressTitle=null;updateProgressDetail=null;updateProgressBar=null;}}
 private void cancel(Job j,boolean notify){
  j.cancelled=true;if(j.future!=null)j.future.cancel(true);
  if(currentJob==j){currentJob=null;if(j.updateStats!=null)clearUpdateProgress(j);if(progress!=null){progress.dismiss();progress=null;}}
  if(notify)toast(tr("Transferência cancelada."));
 }
 private void report(Job j,long count,long all){
  if(j.updateStats!=null){j.updateStats.received(count);return;}
  long now=SystemClock.elapsedRealtime();if(now-lastProgressAt<160&&count!=all)return;lastProgressAt=now;
  ui.post(()->{if(destroyed||currentJob!=j||j.cancelled||progress==null)return;
   progress.setIndeterminate(all<=0);if(all>0){progress.setMax(100);progress.setProgress((int)Math.min(100,count*100.0/all));}
   progress.setMessage(size(count)+" / "+size(all));
  });
 }
 private String size(long bytes){double gb=bytes/1073741824.0;if(gb>=1)return String.format(AppLocale.locale(this),"%.2f GB",gb);return String.format(AppLocale.locale(this),"%.1f MB",bytes/1048576.0);}
 private void finishJob(Job j,Runnable next){
  ui.post(()->{if(currentJob==j){currentJob=null;if(j.updateStats!=null)clearUpdateProgress(j);if(progress!=null){progress.dismiss();progress=null;}if(!destroyed&&!j.cancelled&&next!=null)next.run();}});
 }
 private void download(String space,String id,String filename,String token){
  if(!trusted||!visible||destroyed)return;
  Job j=begin(tr("Baixar arquivo"),tr("Verificando arquivo privado…"));if(j==null)return;
  if(Build.VERSION.SDK_INT>=29){
   j.future=worker.submit(()->{
    Uri destination=null;try{
     Api.Metadata meta=Api.metadata(space,id,filename,token);if(j.cancelled)throw new InterruptedIOException();
     ContentValues values=new ContentValues();values.put(MediaStore.MediaColumns.DISPLAY_NAME,meta.name);values.put(MediaStore.MediaColumns.MIME_TYPE,meta.mime);values.put(MediaStore.MediaColumns.RELATIVE_PATH,Environment.DIRECTORY_DOWNLOADS+"/Orbis");values.put(MediaStore.MediaColumns.IS_PENDING,1);
     destination=getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,values);if(destination==null)throw new IOException(tr("Não foi possível abrir Downloads"));rememberPending(destination);
     try(OutputStream out=getContentResolver().openOutputStream(destination,"w")){Api.download(space,id,token,meta,out,(a,b)->report(j,a,b));}
     if(j.cancelled)throw new InterruptedIOException();ContentValues done=new ContentValues();done.put(MediaStore.MediaColumns.IS_PENDING,0);if(getContentResolver().update(destination,done,null,null)<1)throw new IOException(tr("Não foi possível concluir o arquivo"));
     Uri exported=destination;clearPending(destination);destination=null;finishJob(j,()->downloadComplete(exported,meta,tr("Salvo em Downloads/Orbis.")));
    }catch(Exception e){if(destination!=null){try{getContentResolver().delete(destination,null,null);}catch(Exception ignored){}clearPending(destination);}finishJob(j,()->toast(e.getMessage()==null?tr("Download não concluído"):tr(e.getMessage())));}
   });
  }else{
   j.future=worker.submit(()->{
    File temp=null;try{
     Api.Metadata meta=Api.metadata(space,id,filename,token);if(j.cancelled)throw new InterruptedIOException();
     temp=File.createTempFile("export-",".part",getCacheDir());
     try(OutputStream out=new FileOutputStream(temp)){Api.download(space,id,token,meta,out,(a,b)->report(j,a,b));}
     if(j.cancelled)throw new InterruptedIOException();File verified=temp;temp=null;ui.post(()->{
      if(destroyed||currentJob!=j||j.cancelled){verified.delete();return;}
      currentJob=null;if(progress!=null){progress.dismiss();progress=null;}chooseDocument(new PendingExport(verified,meta));
     });
    }catch(Exception e){if(temp!=null)temp.delete();finishJob(j,()->toast(e.getMessage()==null?tr("Download não concluído"):tr(e.getMessage())));}
   });
  }
 }
 private void rememberPending(Uri uri){getSharedPreferences("exports",MODE_PRIVATE).edit().putString("pending",uri.toString()).commit();}
 private void clearPending(Uri uri){android.content.SharedPreferences p=getSharedPreferences("exports",MODE_PRIVATE);if(uri.toString().equals(p.getString("pending","")))p.edit().remove("pending").commit();}
 private void cleanupOwnedPending(){
  File[] parts=getCacheDir().listFiles((d,n)->n.startsWith("export-")&&n.endsWith(".part"));
  if(parts!=null)for(File f:parts)if(System.currentTimeMillis()-f.lastModified()>2*60*60*1000L)f.delete();
  if(Build.VERSION.SDK_INT<29)return;
  android.content.SharedPreferences p=getSharedPreferences("exports",MODE_PRIVATE);String saved=p.getString("pending","");
  if(saved.isEmpty())return;
  Uri u=Uri.parse(saved);
  if(!"media".equals(u.getAuthority())||!saved.startsWith("content://media/external/downloads/")){p.edit().remove("pending").apply();return;}
  // Only delete the app-created URI if MediaStore confirms it remains pending.
  try(android.database.Cursor c=getContentResolver().query(u,new String[]{MediaStore.MediaColumns.IS_PENDING},null,null,null)){
   if(c!=null&&c.moveToFirst()&&c.getInt(0)==1)getContentResolver().delete(u,null,null);
   p.edit().remove("pending").apply();
  }catch(Exception ignored){}
 }
 private void chooseDocument(PendingExport exp){
  if(pendingExport!=null&&pendingExport!=exp)pendingExport.temp.delete();pendingExport=exp;
  if(!visible){deferExport=true;return;}deferExport=false;
  Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT).setType(exp.meta.mime).addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_TITLE,exp.meta.name).addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION|Intent.FLAG_GRANT_READ_URI_PERMISSION);
  try{startActivityForResult(i,CREATE_DOCUMENT);}catch(Exception e){pendingExport=null;exp.temp.delete();toast(tr("Não foi possível escolher a pasta."));}
 }
 private void exportDocument(PendingExport exp,Uri uri){
  Job j=begin(tr("Salvar arquivo"),tr("Copiando original verificado…"));if(j==null){exp.temp.delete();try{DocumentsContract.deleteDocument(getContentResolver(),uri);}catch(Exception ignored){}return;}
  j.future=worker.submit(()->{
   try{
    try(InputStream in=new FileInputStream(exp.temp);OutputStream out=getContentResolver().openOutputStream(uri,"w")){Transfer.verifiedCopy(in,out,exp.meta.bytes,exp.meta.sha,(a,b)->report(j,a,b));}
    if(j.cancelled)throw new InterruptedIOException();finishJob(j,()->downloadComplete(uri,exp.meta,tr("Arquivo salvo.")));
   }catch(Exception e){try{DocumentsContract.deleteDocument(getContentResolver(),uri);}catch(Exception ignored){}finishJob(j,()->toast(e.getMessage()==null?tr("Exportação não concluída"):tr(e.getMessage())));}
   finally{exp.temp.delete();}
  });
 }
 private boolean safeOpen(String mime){
  return "application/pdf".equals(mime)||"image/png".equals(mime)||"image/jpeg".equals(mime)||"image/webp".equals(mime)||"image/gif".equals(mime)||"image/bmp".equals(mime)||"text/plain".equals(mime)||mime.startsWith("audio/")||mime.startsWith("video/");
 }
 private void downloadComplete(Uri uri,Api.Metadata meta,String message){
  if(!visible){pendingCompletedUri=uri;pendingCompletedMeta=meta;pendingCompletedMessage=message;return;}
  AlertDialog.Builder a=new AlertDialog.Builder(this).setTitle(meta.name).setMessage(message+tr("\nOriginal verificado por SHA-256.")).setNegativeButton(tr("Fechar"),null);
  if(safeOpen(meta.mime))a.setPositiveButton(tr("Abrir"),(dialog,b)->{
   Intent open=new Intent(Intent.ACTION_VIEW).setDataAndType(uri,meta.mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);open.setClipData(ClipData.newRawUri(meta.name,uri));try{startActivity(open);}catch(Exception e){toast(tr("Nenhum aplicativo disponível para este tipo de arquivo."));}
  });
  a.show();
 }
 private void checkPublicUpdate(boolean manual){
  if(destroyed)return;long request=manual?updateGate.manual():updateGate.automatic("public-orbis-release");if(request<0)return;
  if(releaseEpoch==request&&releaseCheck!=null){manualReleaseCheck|=manual;return;}
  releaseEpoch=request;manualReleaseCheck=manual;setPublicStatus("Orbis "+Updates.VERSION+tr(" · verificando GitHub…"));
  releaseCheck=releaseWorker.submit(()->{
   try{
    PublicRelease release=Updates.check();int relation=release.relation(Updates.VERSION_CODE,Updates.VERSION);
    ui.post(()->{if(destroyed||!updateGate.current(request)||releaseEpoch!=request)return;
     boolean userRequested=manualReleaseCheck;releaseEpoch=-1;releaseCheck=null;
     if(relation>0){pendingUpdate=release;setPublicStatus("Orbis "+release.versionName+tr(" disponível"));maybeOfferUpdate(userRequested);}
     else{pendingUpdate=null;publicStatus(userRequested,relation==0?"latest":"local-newer",relation==0?"Orbis "+Updates.VERSION+tr(" · última versão"):"Orbis "+Updates.VERSION+tr(" · versão instalada mais recente"));}
    });
   }catch(Exception e){ui.post(()->{if(destroyed||!updateGate.current(request)||releaseEpoch!=request)return;boolean userRequested=manualReleaseCheck;releaseEpoch=-1;releaseCheck=null;publicStatus(userRequested,"unknown","Orbis "+Updates.VERSION+tr(" · não foi possível consultar o GitHub"));});}
  });
 }
 private void setPublicStatus(String message){lastPublicStatus=message;if(publicUpdateStatus!=null)publicUpdateStatus.setText(message);}
 private void publicStatus(boolean manual,String key,String message){
  setPublicStatus(message);if(visible&&!destroyed&&!isFinishing()&&updateGate.status(manual,SystemClock.elapsedRealtime(),key))toast(message);
 }
 private void maybeOfferUpdate(boolean manual){
  PublicRelease release=pendingUpdate;
  if(release==null||!visible||destroyed||isFinishing()||currentJob!=null||release.versionCode<=Updates.VERSION_CODE)return;
  if(updateOffer!=null&&updateOffer.isShowing())return;
  if(!updateGate.offer(release.versionCode,manual))return;
  updateOffer=new AlertDialog.Builder(this).setTitle("Orbis "+release.versionName).setMessage(tr("Uma nova versão está disponível no GitHub público (")+size(release.bytes)+tr("). O APK será baixado somente se você escolher e verificado antes de abrir o instalador. Seus dados e acesso permanecem.")).setNegativeButton(tr("Agora não"),null).setPositiveButton(tr("Baixar atualização"),(dialog,b)->{
   Job j=beginUpdate(release);if(j==null)return;
   verifiedUpdate=null;
   j.future=worker.submit(()->{try{Updates.fetch(this,release,(a,c)->report(j,a,c));if(j.cancelled)throw new InterruptedIOException();finishJob(j,()->{verifiedUpdate=release;if(visible&&!isFinishing())installUpdate();else pendingUpdateInstall=true;});}catch(Exception e){finishJob(j,()->toast(e.getMessage()==null?tr("Atualização rejeitada"):tr(e.getMessage())));}});
  }).create();updateOffer.setOnDismissListener(d->updateOffer=null);updateOffer.show();
 }
 private void installUpdate(){
  File file=new File(getCacheDir(),"verified-update.apk");PublicRelease release=verifiedUpdate;
  if(release==null){toast(tr("Confirme e baixe uma atualização primeiro."));return;}
  try{Updates.verifyPackage(this,release,file);}catch(Exception e){verifiedUpdate=null;file.delete();toast(tr("Atualização não verificada. Baixe novamente."));return;}
  if(!getPackageManager().canRequestPackageInstalls()){
   try{startActivityForResult(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+getPackageName())),INSTALL_PERMISSION);}catch(Exception e){toast(tr("Permissão de instalação não disponível."));}
   return;
  }
  
  try{Intent i=new Intent(Intent.ACTION_VIEW).setDataAndType(UpdateProvider.URI,"application/vnd.android.package-archive").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_ACTIVITY_NEW_TASK);i.setClipData(ClipData.newRawUri("Orbis APK",UpdateProvider.URI));startActivity(i);}catch(Exception e){toast(tr("Não foi possível abrir o instalador."));}
 }
}
