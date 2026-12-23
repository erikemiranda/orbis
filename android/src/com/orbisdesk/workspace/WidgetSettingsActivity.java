package com.orbisdesk.workspace;
import android.app.*;
import android.os.*;
import android.widget.*;
import android.view.*;
import org.json.*;
import java.util.*;
import java.util.concurrent.*;
public final class WidgetSettingsActivity extends Activity {
 private String tr(String value){return AppLocale.text(this,value);}

 private final ExecutorService worker=Executors.newSingleThreadExecutor();
 @Override public void onCreate(Bundle b){
  super.onCreate(b);int id=getIntent().getIntExtra(TaskWidget.WID,-1);if(!TaskWidget.exists(this,id)){finish();return;}
  LinearLayout layout=new LinearLayout(this);layout.setOrientation(LinearLayout.VERTICAL);int d=(int)(getResources().getDisplayMetrics().density*24);layout.setPadding(d,d,d,d);layout.setBackgroundColor(0xff24282d);
  TextView title=new TextView(this);title.setText(tr("Espaço vinculado do PC"));title.setTextColor(0xffeeeeee);title.setTextSize(22);layout.addView(title);
  TextView detail=new TextView(this);detail.setText(tr("Carregando seus espaços…"));detail.setTextColor(0xffb6bec6);layout.addView(detail);
  Button cancel=new Button(this);cancel.setText(tr("Fechar"));cancel.setOnClickListener(v->finish());layout.addView(cancel);setContentView(layout);
  String token=Secrets.get(this);Pairing pair=OriginPolicy.pairing();if(!OriginPolicy.session(token)){detail.setText(tr("Este widget mostra apenas dados de um computador conectado. Seus espaços locais não aparecem neste widget."));Button open=new Button(this);open.setText(tr("Abrir Orbis"));open.setOnClickListener(v->{startActivity(new android.content.Intent(this,MainActivity.class));finish();});layout.addView(open);return;}
  worker.execute(()->{try{JSONArray spaces=WidgetApi.session(token).getJSONArray("spaces");SessionAccess scope=SessionAccess.get(pair);if(scope!=null)OfflineSnapshot.prune(this,scope);ArrayList<String> names=new ArrayList<>(),ids=new ArrayList<>();for(int j=0;j<spaces.length();j++){JSONObject s=spaces.optJSONObject(j);if(s!=null&&OriginPolicy.id(s.optString("id"))){ids.add(s.optString("id"));names.add(TaskWidget.clean(s.optString("name"),100));}}
   runOnUiThread(()->{if(isFinishing()||isDestroyed()||pair!=OriginPolicy.pairing()||!token.equals(Secrets.get(this)))return;detail.setText(tr("Este widget mostrará apenas o espaço conectado escolhido (PC). O espaço local do aparelho permanece separado."));if(ids.isEmpty()){detail.setText(tr("Nenhum espaço disponível."));return;}
    int checked=ids.indexOf(TaskWidget.selected(this,id));new AlertDialog.Builder(this).setTitle(tr("Selecionar espaço")).setSingleChoiceItems(names.toArray(new String[0]),checked,(dialog,index)->{if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(this)))TaskWidget.select(this,id,ids.get(index));dialog.dismiss();finish();}).setNegativeButton(tr("Cancelar"),(x,y)->finish()).setOnCancelListener(x->finish()).show();
   });
  }catch(WidgetApi.Denied e){TaskWidget.revoke(this,pair);runOnUiThread(()->detail.setText(tr("Seu acesso foi revogado. Abra o Orbis e gere um novo convite.")));}catch(Exception e){runOnUiThread(()->detail.setText(tr("Não foi possível carregar os espaços. Abra o app e tente novamente.")));}});
 }
 @Override public void onDestroy(){worker.shutdownNow();super.onDestroy();}
}
