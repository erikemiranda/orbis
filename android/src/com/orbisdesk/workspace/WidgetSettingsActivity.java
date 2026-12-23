package com.orbisdesk.workspace;
import android.app.*;
import android.os.*;
import android.widget.*;
import android.view.*;
import org.json.*;
import java.util.*;
import java.util.concurrent.*;
public final class WidgetSettingsActivity extends Activity {
 private final ExecutorService worker=Executors.newSingleThreadExecutor();
 @Override public void onCreate(Bundle b){
  super.onCreate(b);int id=getIntent().getIntExtra(TaskWidget.WID,-1);if(!TaskWidget.exists(this,id)){finish();return;}
  LinearLayout layout=new LinearLayout(this);layout.setOrientation(LinearLayout.VERTICAL);int d=(int)(getResources().getDisplayMetrics().density*24);layout.setPadding(d,d,d,d);layout.setBackgroundColor(0xff24282d);
  TextView title=new TextView(this);title.setText("Espaço vinculado do PC");title.setTextColor(0xffeeeeee);title.setTextSize(22);layout.addView(title);
  TextView detail=new TextView(this);detail.setText("Carregando seus espaços…");detail.setTextColor(0xffb6bec6);layout.addView(detail);
  Button cancel=new Button(this);cancel.setText("Fechar");cancel.setOnClickListener(v->finish());layout.addView(cancel);setContentView(layout);
  String token=Secrets.get(this);Pairing pair=OriginPolicy.pairing();if(!OriginPolicy.session(token)){detail.setText("Este widget mostra apenas dados de um computador conectado. Seus espaços locais não aparecem neste widget.");Button open=new Button(this);open.setText("Abrir Orbis");open.setOnClickListener(v->{startActivity(new android.content.Intent(this,MainActivity.class));finish();});layout.addView(open);return;}
  worker.execute(()->{try{JSONArray spaces=WidgetApi.session(token).getJSONArray("spaces");SessionAccess scope=SessionAccess.get(pair);if(scope!=null)OfflineSnapshot.prune(this,scope);ArrayList<String> names=new ArrayList<>(),ids=new ArrayList<>();for(int j=0;j<spaces.length();j++){JSONObject s=spaces.optJSONObject(j);if(s!=null&&OriginPolicy.id(s.optString("id"))){ids.add(s.optString("id"));names.add(TaskWidget.clean(s.optString("name"),100));}}
   runOnUiThread(()->{if(isFinishing()||isDestroyed()||pair!=OriginPolicy.pairing()||!token.equals(Secrets.get(this)))return;detail.setText("Este widget mostrará apenas o espaço conectado escolhido (PC). O espaço local do aparelho permanece separado.");if(ids.isEmpty()){detail.setText("Nenhum espaço disponível.");return;}
    int checked=ids.indexOf(TaskWidget.selected(this,id));new AlertDialog.Builder(this).setTitle("Selecionar espaço").setSingleChoiceItems(names.toArray(new String[0]),checked,(dialog,index)->{if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(this)))TaskWidget.select(this,id,ids.get(index));dialog.dismiss();finish();}).setNegativeButton("Cancelar",(x,y)->finish()).setOnCancelListener(x->finish()).show();
   });
  }catch(WidgetApi.Denied e){TaskWidget.revoke(this,pair);runOnUiThread(()->detail.setText("Seu acesso foi revogado. Abra o Orbis e gere um novo convite."));}catch(Exception e){runOnUiThread(()->detail.setText("Não foi possível carregar os espaços. Abra o app e tente novamente."));}});
 }
 @Override public void onDestroy(){worker.shutdownNow();super.onDestroy();}
}
