package com.orbisdesk.workspace;
import android.app.Activity;
import android.os.Bundle;
import android.content.Intent;
import android.graphics.ImageFormat;
import android.hardware.Camera;
import android.view.*;
import android.widget.*;
import java.util.*;
import java.util.concurrent.*;

/** On-device QR decoding, no frame storage, no network, no external activity. */
@SuppressWarnings("deprecation")
public final class QrScanActivity extends Activity implements SurfaceHolder.Callback {
 private String tr(String value){return AppLocale.text(this,value);}

 static final String CODE="orbis_pair_code";
 private final ExecutorService scan=Executors.newSingleThreadExecutor();
 private Camera camera;private boolean active,ending;private SurfaceView preview;private TextView status;
 @Override public void onCreate(Bundle b){
  super.onCreate(b);getWindow().setFlags(WindowManager.LayoutParams.FLAG_SECURE,WindowManager.LayoutParams.FLAG_SECURE);getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);root.setBackgroundColor(0xff24282d);
  TextView title=new TextView(this);title.setText(tr("ORBIS · Escanear QR"));title.setTextColor(0xff8fe3ca);title.setTextSize(20);title.setGravity(Gravity.CENTER);root.addView(title,new LinearLayout.LayoutParams(-1,dp(52)));
  preview=new SurfaceView(this);root.addView(preview,new LinearLayout.LayoutParams(-1,0,1));preview.getHolder().addCallback(this);
  status=new TextView(this);status.setText(tr("Aponte para o QR Code do computador."));status.setTextColor(0xffe8eef0);status.setTextSize(15);status.setGravity(Gravity.CENTER);root.addView(status,new LinearLayout.LayoutParams(-1,dp(70)));
  Button cancel=new Button(this);cancel.setText(tr("Cancelar"));cancel.setAllCaps(false);cancel.setOnClickListener(v->{ending=true;finish();});root.addView(cancel,new LinearLayout.LayoutParams(-1,dp(48)));setContentView(root);
 }
 private int dp(int n){return (int)(n*getResources().getDisplayMetrics().density+.5f);}
 @Override protected void onResume(){super.onResume();active=true;start();}
 @Override protected void onPause(){active=false;stop();super.onPause();}
 @Override protected void onDestroy(){active=false;stop();scan.shutdownNow();super.onDestroy();}
 @Override public void surfaceCreated(SurfaceHolder h){start();}
 @Override public void surfaceChanged(SurfaceHolder h,int f,int w,int z){start();}
 @Override public void surfaceDestroyed(SurfaceHolder h){stop();}
 private Camera.Size choose(List<Camera.Size> sizes){Camera.Size best=null;double score=Double.MAX_VALUE;for(Camera.Size s:sizes){if(s.width<640||s.height<480)continue;double rank=Math.abs(s.width*s.height-1280*720);if(rank<score){best=s;score=rank;}}return best;}
 private void start(){
  if(!active||ending||camera!=null||preview==null||!preview.getHolder().getSurface().isValid())return;
  try{
   camera=Camera.open();camera.setPreviewDisplay(preview.getHolder());camera.setDisplayOrientation(90);
   Camera.Parameters p=camera.getParameters();Camera.Size best=choose(p.getSupportedPreviewSizes());if(best!=null)p.setPreviewSize(best.width,best.height);
   if(p.getSupportedPreviewFormats().contains(ImageFormat.NV21))p.setPreviewFormat(ImageFormat.NV21);
   List<String> modes=p.getSupportedFocusModes();if(modes.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE))p.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE);
   else if(modes.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_VIDEO))p.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_VIDEO);
   camera.setParameters(p);camera.startPreview();next(camera);
  }catch(Exception e){stop();status.setText(tr("Câmera indisponível. Volte e cole o código de sincronização."));}
 }
 private void stop(){Camera old=camera;camera=null;if(old!=null){try{old.setPreviewCallback(null);old.stopPreview();}catch(Exception ignored){}old.release();}}
 private void next(Camera expected){
  if(!active||ending||camera!=expected||scan.isShutdown())return;
  try{expected.setOneShotPreviewCallback((bytes,source)->{
   if(camera!=expected||!active||ending||bytes==null)return;
   Camera.Size s=source.getParameters().getPreviewSize();int width=s.width,height=s.height;
   if(bytes.length<width*height){next(expected);return;}
   // Copy only luminance; no photos or camera files are created.
   byte[] gray=Arrays.copyOf(bytes,width*height);
   scan.execute(()->{
    String code="";
    try{String decoded=QrPayload.decode(gray,width,height);Pairing.parse(decoded);code=decoded;}catch(Exception ignored){}
    final String result=code;
    runOnUiThread(()->{if(ending||camera!=expected||!active)return;if(!result.isEmpty()){ending=true;stop();Intent i=new Intent().putExtra(CODE,result);setResult(RESULT_OK,i);finish();}else next(expected);});
   });
  });}catch(Exception e){stop();status.setText(tr("Não foi possível ler o QR. Volte e cole o código."));}
 }
}
