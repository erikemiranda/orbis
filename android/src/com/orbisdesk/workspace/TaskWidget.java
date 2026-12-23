package com.orbisdesk.workspace;
import android.app.*;
import android.app.job.*;
import android.appwidget.*;
import android.content.*;
import android.os.*;
import android.net.Uri;
import android.view.View;
import android.widget.*;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;
import java.time.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.locks.ReentrantLock;
import org.json.*;

public class TaskWidget extends AppWidgetProvider {
 static final String OPEN="com.orbisdesk.workspace.WIDGET_OPEN", REFRESH="com.orbisdesk.workspace.WIDGET_REFRESH", COMPLETE="com.orbisdesk.workspace.WIDGET_COMPLETE";
 static final String WID="widgetId", SPACE="space", TASK="task", NEW="new", KIND="kind";
 static final String ACCESS_REVOKED="com.orbisdesk.workspace.ACCESS_REVOKED";
 static final int JOB_REFRESH=28010;
 static final ExecutorService completion=Executors.newSingleThreadExecutor(), direct=Executors.newSingleThreadExecutor();
 static final Set<Integer> completing=Collections.synchronizedSet(new HashSet<Integer>());
 static final AtomicBoolean queued=new AtomicBoolean();
 static final ReentrantLock refreshLock=new ReentrantLock();
 static SharedPreferences prefs(Context c){return c.getSharedPreferences("task_widgets",Context.MODE_PRIVATE);}
 static int[] widgets(Context c){AppWidgetManager m=AppWidgetManager.getInstance(c);ArrayList<Integer> all=new ArrayList<>();for(Class<?> cls:new Class<?>[]{TaskWidget.class,CalendarWidget.class,ChatWidget.class})for(int id:m.getAppWidgetIds(new ComponentName(c,cls)))all.add(id);int[] out=new int[all.size()];for(int n=0;n<out.length;n++)out[n]=all.get(n);return out;}
 static Class<?> provider(Context c,int id){AppWidgetProviderInfo i=AppWidgetManager.getInstance(c).getAppWidgetInfo(id);if(i==null||i.provider==null||!c.getPackageName().equals(i.provider.getPackageName()))return null;String name=i.provider.getClassName();if(name.equals(CalendarWidget.class.getName()))return CalendarWidget.class;if(name.equals(ChatWidget.class.getName()))return ChatWidget.class;if(name.equals(TaskWidget.class.getName()))return TaskWidget.class;return null;}
 static String kind(Context c,int id){Class<?> cls=provider(c,id);return cls==CalendarWidget.class?"calendar":cls==ChatWidget.class?"chat":"tasks";}
 static boolean exists(Context c,int id){return provider(c,id)!=null;}
 static String selected(Context c,int id){return prefs(c).getString(id+".space","");}
 static void select(Context c,int id,String space){if(!exists(c,id)||!OriginPolicy.id(space))return;prefs(c).edit().putString(id+".space",space).remove(id+".cache").apply();render(c,id,"Consulta solicitada · ↻",false);requestForeground(c);}
 static String fingerprint(String token){Pairing p=OriginPolicy.pairing();return p!=null&&p.token.equals(token)?SessionAccess.fingerprint(p):"";}
 static String clean(String s,int limit){if(s==null)return "";s=s.replaceAll("[\\p{Cntrl}\\p{Cf}]"," ").trim();return s.length()<=limit?s:s.substring(0,limit);}
 static JSONObject cached(Context c,int id,String token){try{
  if(!OriginPolicy.session(token))return null;JSONObject data=new JSONObject(prefs(c).getString(id+".cache",""));
  if(!fingerprint(token).equals(data.optString("account"))||!selected(c,id).equals(data.optString("space"))||!kind(c,id).equals(data.optString("kind","tasks")))return null;return data;
 }catch(Exception e){return null;}}
 static void clearCache(Context c,int id){prefs(c).edit().remove(id+".cache").apply();}
 static void sessionChanged(Context c){String token=Secrets.get(c);for(int id:widgets(c)){if(cached(c,id,token)==null){clearCache(c,id);render(c,id,null,false);}}requestForeground(c);}
 static void logout(Context c){for(int id:widgets(c)){clearCache(c,id);render(c,id,"Conecte no Orbis",false);}}
 static void revoke(Context c,Pairing pair){
  if(Secrets.revoke(c,pair)&&OriginPolicy.pairing()==null){NoteDraftStore.clear(c);OfflineSnapshot.clear(c);prefs(c).edit().clear().apply();logout(c);c.sendBroadcast(new Intent(ACCESS_REVOKED).setPackage(c.getPackageName()));}
 }
 static void schedule(Context c){schedule(c,false);}
 static void schedule(Context c,boolean force){
  if(widgets(c).length==0)return;JobScheduler js=c.getSystemService(JobScheduler.class);if(js==null)return;
  // Never cancel an active job to refresh. This was vulnerable to rapid login/edit/exit cycles.
  try{if(js.getPendingJob(JOB_REFRESH)==null)js.schedule(new JobInfo.Builder(JOB_REFRESH,new ComponentName(c,WidgetRefreshJob.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setOverrideDeadline(2000).build());}catch(RuntimeException ignored){}
 }
 static void requestForeground(Context c){request(c,null,25000);}
 static void request(Context c,PendingResult pending,long budget){
  Context app=c.getApplicationContext();schedule(app);
  if(widgets(app).length==0){if(pending!=null)pending.finish();return;}
  // Foreground/session and real widget taps run an actual request now, instead of depending on OEM job dispatch.
  final AtomicBoolean finished=new AtomicBoolean();
  Runnable finish=()->{if(pending!=null&&finished.compareAndSet(false,true))pending.finish();};
  if(pending!=null)new Handler(Looper.getMainLooper()).postDelayed(finish,8000);
  if(!queued.compareAndSet(false,true)){finish.run();return;}
  direct.execute(()->{queued.set(false);try{refreshAll(app,budget);}finally{finish.run();}});
 }
 @Override public void onUpdate(Context c,AppWidgetManager m,int[] ids){for(int id:ids)render(c,id,null,false);request(c,goAsync(),7000);}
 @Override public void onAppWidgetOptionsChanged(Context c,AppWidgetManager m,int id,Bundle b){render(c,id,null,false);schedule(c);}
 @Override public void onDeleted(Context c,int[] ids){SharedPreferences.Editor edit=prefs(c).edit();for(int id:ids){edit.remove(id+".cache");edit.remove(id+".space");}edit.apply();}
 @Override public void onDisabled(Context c){if(widgets(c).length==0){JobScheduler js=c.getSystemService(JobScheduler.class);if(js!=null)js.cancel(JOB_REFRESH);}}
 @Override public void onReceive(Context c,Intent i){
  super.onReceive(c,i);String action=i.getAction();if(!REFRESH.equals(action)&&!COMPLETE.equals(action))return;
  int id=i.getIntExtra(WID,-1);if(!exists(c,id))return;
  if(REFRESH.equals(action)){render(c,id,"Consulta solicitada · ↻",false);request(c,goAsync(),7000);return;}
  if(!"tasks".equals(kind(c,id)))return;
  String sp=i.getStringExtra(SPACE),t=i.getStringExtra(TASK),token=Secrets.get(c);Pairing pair=OriginPolicy.pairing();
  JSONObject cache=cached(c,id,token);
  if(!OriginPolicy.id(sp)||!OriginPolicy.id(t)||!sp.equals(selected(c,id))||!canWrite(cache)||!contains(cache,t)){render(c,id,"Atualize antes de concluir",false);request(c,goAsync(),7000);return;}
  if(!completing.add(id))return;
  final PendingResult pending=goAsync();Context app=c.getApplicationContext();
  final AtomicBoolean finished=new AtomicBoolean();Runnable finish=()->{if(finished.compareAndSet(false,true))pending.finish();};
  new Handler(Looper.getMainLooper()).postDelayed(finish,8000);
  render(c,id,"Concluindo…",false);
  completion.execute(()->{try{
   if(pair!=OriginPolicy.pairing()||!token.equals(Secrets.get(app))||!sp.equals(selected(app,id)))throw new WidgetApi.Denied();
   WidgetApi.complete(pair,token,sp,t);
   if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(app))&&sp.equals(selected(app,id))){removeFromCache(app,id,token,t);render(app,id,"Tarefa concluída · ↻",false);}
  }catch(WidgetApi.Denied e){if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(app))&&sp.equals(selected(app,id))){clearCache(app,id);render(app,id,"Acesso indisponível",false);}}
   catch(Exception e){if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(app)))render(app,id,"Sem confirmação · toque em ↻",false);}
   finally{completing.remove(id);requestForeground(app);finish.run();}
  });
 }
 static boolean contains(JSONObject data,String id){JSONArray a=data==null?null:data.optJSONArray("tasks");if(a!=null)for(int i=0;i<a.length();i++){JSONObject t=a.optJSONObject(i);if(t!=null&&id.equals(t.optString("id")))return true;}return false;}
 static boolean canWrite(JSONObject data){return data!=null&&("owner".equals(data.optString("role"))||"write".equals(data.optString("role")));}
 static void removeFromCache(Context c,int id,String token,String task){try{JSONObject obj=cached(c,id,token);if(obj==null)return;JSONArray arr=obj.optJSONArray("tasks"),next=new JSONArray();for(int i=0;i<arr.length();i++){JSONObject t=arr.optJSONObject(i);if(t!=null&&!task.equals(t.optString("id")))next.put(t);}obj.put("tasks",next);obj.put("count",Math.max(0,obj.optInt("count",arr.length())-1));prefs(c).edit().putString(id+".cache",obj.toString()).apply();}catch(Exception ignored){}}
 static void refreshAll(Context c){refreshAll(c,25000);}
 static void refreshAll(Context c,long budget){
  long deadline=SystemClock.elapsedRealtime()+budget;
  boolean locked=false;
  try{locked=refreshLock.tryLock(Math.min(2500,budget),TimeUnit.MILLISECONDS);if(locked)refreshLocked(c,deadline);}
  catch(InterruptedException ignored){Thread.currentThread().interrupt();}
  finally{if(locked)refreshLock.unlock();}
 }
 static void refreshLocked(Context c,long deadline){
  int[] ids=widgets(c);if(ids.length==0)return;
  String token=Secrets.get(c);Pairing pair=OriginPolicy.pairing();if(!OriginPolicy.session(token)){logout(c);return;}
  JSONArray spaces;
  try{spaces=WidgetApi.session(token,deadline).getJSONArray("spaces");SessionAccess scope=SessionAccess.get(pair);if(scope!=null)OfflineSnapshot.prune(c,scope);}
  catch(WidgetApi.Denied e){revoke(c,pair);return;}
  catch(Exception e){if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(c)))for(int id:ids)render(c,id,offline(c,id,token),false);return;}
  if(pair!=OriginPolicy.pairing()||!token.equals(Secrets.get(c)))return;
  HashMap<String,JSONObject> results=new HashMap<>();HashSet<String> denied=new HashSet<>(),failed=new HashSet<>();
  for(int id:ids){
   if(pair!=OriginPolicy.pairing()||!token.equals(Secrets.get(c))||Thread.currentThread().isInterrupted())return;
   if(!exists(c,id))continue;
   String space=selected(c,id),k=kind(c,id);
   if(space.isEmpty()&&spaces.length()>0){JSONObject first=spaces.optJSONObject(0);String firstId=first==null?"":first.optString("id");if(OriginPolicy.id(firstId)){space=firstId;prefs(c).edit().putString(id+".space",space).apply();}}
   JSONObject authorized=null;
   for(int n=0;n<spaces.length();n++){JSONObject x=spaces.optJSONObject(n);if(x!=null&&space.equals(x.optString("id")))authorized=x;}
   if(authorized==null){clearCache(c,id);OfflineSnapshot.clearSpace(c,pair,space);render(c,id,space.isEmpty()?"Nenhum espaço disponível":"Espaço indisponível · selecione outro",false);continue;}
   String key=k+":"+space;
   try{
    if("chat".equals(k)){
     JSONObject snapshot=new JSONObject().put("account",SessionAccess.fingerprint(pair)).put("space",space).put("kind",k).put("name",clean(authorized.optString("name"),100)).put("checked",System.currentTimeMillis());
     save(c,id,pair,token,space,snapshot);continue;
    }
    if(!results.containsKey(key)&&!denied.contains(key)&&!failed.contains(key)){
     try{results.put(key,"calendar".equals(k)?WidgetApi.calendar(pair,token,space,deadline):WidgetApi.tasks(pair,token,space,deadline));}catch(WidgetApi.Denied x){denied.add(key);}catch(Exception x){failed.add(key);}
    }
    if(pair!=OriginPolicy.pairing()||!token.equals(Secrets.get(c))||!space.equals(selected(c,id)))continue;
    if(denied.contains(key)){clearCache(c,id);OfflineSnapshot.clearSpace(c,pair,space);render(c,id,"Acesso revogado · selecione outro",false);continue;}
    if(failed.contains(key)){render(c,id,offline(c,id,token),false);continue;}
    JSONObject response=results.get(key);JSONObject serverSpace=response.getJSONObject("space");
    if(!space.equals(serverSpace.optString("id")))throw new WidgetApi.Denied();
    String role=response.optString("role");if(!Arrays.asList("owner","write","read").contains(role))throw new WidgetApi.Denied();
    ArrayList<WidgetTask> taskList=new ArrayList<>();JSONArray incoming=response.getJSONArray("tasks");
    for(int j=0;j<incoming.length();j++){JSONObject t=incoming.optJSONObject(j);if(t!=null){WidgetTask row=task(t);if(row.pending())taskList.add(row);}}
    JSONObject snapshot=new JSONObject().put("account",SessionAccess.fingerprint(pair)).put("space",space).put("kind",k).put("name",clean(serverSpace.optString("name"),100)).put("role",role).put("checked",System.currentTimeMillis());
    if("calendar".equals(k)){
     WidgetMonth month=new WidgetMonth(LocalDate.now());for(WidgetTask t:taskList)month.task(t);
     JSONArray events=response.getJSONArray("events");for(int j=0;j<events.length();j++){JSONObject e=events.optJSONObject(j);if(e!=null)month.event(e.optString("start"),e.optString("end"),ZoneId.systemDefault());}
     JSONArray days=new JSONArray();for(int n:month.counts)days.put(n);snapshot.put("month",month.month.toString()).put("days",days).put("count",month.total());
    }else{
     taskList.sort(WidgetTask.sorter(LocalDate.now()));JSONArray compact=new JSONArray();
     for(int j=0;j<Math.min(30,taskList.size());j++){WidgetTask t=taskList.get(j);compact.put(new JSONObject().put("id",t.id).put("title",t.title).put("dueDate",t.due).put("startDate",t.start).put("dueTime",t.dueTime).put("startTime",t.startTime).put("status",t.status).put("priority",t.priority).put("project",t.project).put("order",t.order));}
     snapshot.put("tasks",compact).put("count",taskList.size());
    }
    save(c,id,pair,token,space,snapshot);
   }catch(WidgetApi.Denied e){if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(c))&&space.equals(selected(c,id))){clearCache(c,id);OfflineSnapshot.clearSpace(c,pair,space);render(c,id,"Acesso indisponível",false);}}
   catch(Exception e){if(pair==OriginPolicy.pairing()&&token.equals(Secrets.get(c)))render(c,id,offline(c,id,token),false);}
  }
 }
 static void save(Context c,int id,Pairing pair,String token,String space,JSONObject snapshot){
  if(pair==OriginPolicy.pairing()&&exists(c,id)&&token.equals(Secrets.get(c))&&space.equals(selected(c,id))){prefs(c).edit().putString(id+".cache",snapshot.toString()).apply();render(c,id,null,true);}
 }
 static String offline(Context c,int id,String token){return cached(c,id,token)==null?"Sem conexão · toque ↻":"Offline · última consulta";}
 static WidgetTask task(JSONObject t){return new WidgetTask(t.optString("id"),clean(t.optString("title"),160),t.optString("dueDate"),t.optString("startDate"),t.optString("dueTime"),t.optString("startTime"),t.optString("status"),t.optString("priority"),clean(t.optString("project"),75),t.optDouble("order",0));}
 static PendingIntent link(Context c,int id,String sp,String task,boolean add){
  String k=kind(c,id);Intent i=new Intent(c,MainActivity.class).setAction(OPEN).setData(Uri.parse("orbis-widget://open/"+id+"/"+k+"/"+(OriginPolicy.id(task)?task:add?"new":"main")+"/"+(OriginPolicy.id(sp)?sp:"none"))).putExtra(KIND,k).putExtra(SPACE,sp).putExtra(TASK,task).putExtra(NEW,add).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP|Intent.FLAG_ACTIVITY_NEW_TASK);
  return PendingIntent.getActivity(c,0,i,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
 }
 static PendingIntent configure(Context c,int id){Intent i=new Intent(c,WidgetSettingsActivity.class).setData(Uri.parse("orbis-widget://configure/"+id)).putExtra(WID,id).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);return PendingIntent.getActivity(c,0,i,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);}
 static PendingIntent event(Context c,int id,String action,String sp,String t){
  Class<?> cls=provider(c,id);if(cls==null)cls=TaskWidget.class;
  Intent i=new Intent(c,cls).setAction(action).setData(Uri.parse("orbis-widget://event/"+id+"/"+action+"/"+(OriginPolicy.id(t)?t:"all"))).putExtra(WID,id).putExtra(SPACE,sp).putExtra(TASK,t);
  return PendingIntent.getBroadcast(c,0,i,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
 }
 static void render(Context c,int id,String override,boolean online){
  if(!exists(c,id))return;
  AppWidgetManager mgr=AppWidgetManager.getInstance(c);String sp=selected(c,id),token=Secrets.get(c),k=kind(c,id);JSONObject data=cached(c,id,token);
  RemoteViews root=new RemoteViews(c.getPackageName(),"calendar".equals(k)?R.layout.calendar_widget:"chat".equals(k)?R.layout.chat_widget:R.layout.task_widget);
  PendingIntent open=link(c,id,sp,"",false);
  root.setTextViewText(R.id.widget_heading,AppLocale.text(c,"chat".equals(k)?"CHAT":"calendar".equals(k)?"CALENDÁRIO":"TAREFAS"));root.setContentDescription(R.id.widget_refresh,AppLocale.text(c,"calendar".equals(k)?"Atualizar calendário":"chat".equals(k)?"Atualizar espaço":"Atualizar tarefas"));
  root.setOnClickPendingIntent(R.id.widget_heading,open);root.setOnClickPendingIntent(R.id.widget_space,configure(c,id));
  root.setOnClickPendingIntent(R.id.widget_refresh,event(c,id,REFRESH,sp,""));root.setOnClickPendingIntent(R.id.widget_status,open);
  root.setTextViewText(R.id.widget_space,data==null?AppLocale.text(c,"Espaço do PC ›"):"PC · "+data.optString("name")+" ›");
  String status=override==null?null:AppLocale.text(c,override);int count=0;boolean writable=canWrite(data);
  boolean recent=online||(override==null&&data!=null&&System.currentTimeMillis()-data.optLong("checked",0)<120000);
  if("chat".equals(k)){
   root.setTextViewText(R.id.chat_open,AppLocale.text(c,"Abrir chat ↗"));root.setContentDescription(R.id.chat_open,AppLocale.text(c,"Abrir chat privado"));root.setOnClickPendingIntent(R.id.chat_open,open);
   if(status==null&&data!=null)status=AppLocale.text(c,"Chat privado · abrir app");
  }else{
   root.setViewVisibility(R.id.widget_add,("calendar".equals(k)||writable)?View.VISIBLE:View.GONE);
   root.setContentDescription(R.id.widget_add,AppLocale.text(c,"calendar".equals(k)?"Abrir calendário":"Nova tarefa"));root.setOnClickPendingIntent(R.id.widget_add,"calendar".equals(k)?open:link(c,id,sp,"",true));
   int height=mgr.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,220);
   int slots=Math.max(1,Math.min(10,(height-104)/48));
   LocalDate today=LocalDate.now();
   if("calendar".equals(k)){
    WidgetMonth month=new WidgetMonth(today);root.setTextViewText(R.id.widget_heading,month.title(AppLocale.locale(c)));
    int width=mgr.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,220);boolean narrow=width<185;
    float textSize=height<180?8f:width<185?10f:12f;String[] weekdays=AppLocale.weekdays(c,narrow);
    int[] weekdayIds={R.id.cal_weekday_0,R.id.cal_weekday_1,R.id.cal_weekday_2,R.id.cal_weekday_3,R.id.cal_weekday_4,R.id.cal_weekday_5,R.id.cal_weekday_6};for(int j=0;j<7;j++)root.setTextViewText(weekdayIds[j],weekdays[j]);
    JSONArray days=data!=null&&month.month.toString().equals(data.optString("month"))?data.optJSONArray("days"):null;
    if(days!=null&&days.length()==month.counts.length)for(int j=0;j<days.length();j++)month.counts[j]=Math.max(0,Math.min(9999,days.optInt(j,0)));else days=null;
    int[] rows={R.id.cal_row_0,R.id.cal_row_1,R.id.cal_row_2,R.id.cal_row_3,R.id.cal_row_4,R.id.cal_row_5};for(int j=0;j<6;j++)root.setViewVisibility(rows[j],j<month.rows()?View.VISIBLE:View.GONE);
    int[] cells={R.id.cal_day_0,R.id.cal_day_1,R.id.cal_day_2,R.id.cal_day_3,R.id.cal_day_4,R.id.cal_day_5,R.id.cal_day_6,R.id.cal_day_7,R.id.cal_day_8,R.id.cal_day_9,R.id.cal_day_10,R.id.cal_day_11,R.id.cal_day_12,R.id.cal_day_13,R.id.cal_day_14,R.id.cal_day_15,R.id.cal_day_16,R.id.cal_day_17,R.id.cal_day_18,R.id.cal_day_19,R.id.cal_day_20,R.id.cal_day_21,R.id.cal_day_22,R.id.cal_day_23,R.id.cal_day_24,R.id.cal_day_25,R.id.cal_day_26,R.id.cal_day_27,R.id.cal_day_28,R.id.cal_day_29,R.id.cal_day_30,R.id.cal_day_31,R.id.cal_day_32,R.id.cal_day_33,R.id.cal_day_34,R.id.cal_day_35,R.id.cal_day_36,R.id.cal_day_37,R.id.cal_day_38,R.id.cal_day_39,R.id.cal_day_40,R.id.cal_day_41};for(int j=0;j<42;j++){LocalDate date=month.dayAt(j);boolean inside=month.inMonth(date),current=date.equals(today);int marks=month.count(date);int cell=cells[j];
     String label=inside?String.valueOf(date.getDayOfMonth()):"";if(marks>0&&!narrow)label+="•";
     root.setTextViewText(cell,label);root.setTextViewTextSize(cell,android.util.TypedValue.COMPLEX_UNIT_SP,textSize);root.setTextColor(cell,current?0xff111111:marks>0?0xff8FE3CA:0xffE8EEF0);
     if(current)root.setInt(cell,"setBackgroundResource",R.drawable.widget_calendar_today);else root.setInt(cell,"setBackgroundResource",R.drawable.widget_calendar_cell);
     root.setContentDescription(cell,inside?date.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.FULL).withLocale(AppLocale.locale(c)))+(current?AppLocale.text(c,", hoje"):"")+(marks>0?", "+marks+AppLocale.text(c," compromisso(s)"):""):AppLocale.text(c,"Dia fora do mês"));root.setOnClickPendingIntent(cell,open);
    }
    count=month.total();if(status==null&&data!=null)status=days==null?AppLocale.text(c,"Atualize para marcar as datas"):month.marked()==0?AppLocale.text(c,"Nenhuma data marcada"):month.marked()+AppLocale.text(c," dia(s) marcado(s)");
   }else{
    root.removeAllViews(R.id.widget_rows);
    ArrayList<WidgetTask> rows=new ArrayList<>();JSONArray tasks=data==null?null:data.optJSONArray("tasks");
    if(tasks!=null)for(int j=0;j<tasks.length();j++){JSONObject o=tasks.optJSONObject(j);if(o!=null){WidgetTask t=task(o);if(t.pending())rows.add(t);}}
    rows.sort(WidgetTask.sorter(today));
    for(int j=0;j<Math.min(slots,rows.size());j++){
     WidgetTask t=rows.get(j);RemoteViews row=new RemoteViews(c.getPackageName(),R.layout.task_widget_row);
     row.setTextViewText(R.id.row_title,t.title.isEmpty()?AppLocale.text(c,"Sem título"):t.title);row.setTextViewText(R.id.row_due,t.detail(today,AppLocale.locale(c),v->AppLocale.text(c,v)));row.setTextViewText(R.id.row_check,writable&&recent?"□":"·");
     row.setContentDescription(R.id.row_check,writable&&recent?AppLocale.text(c,"Concluir ")+t.title:AppLocale.text(c,"Abrir ")+t.title);
     row.setOnClickPendingIntent(R.id.row_open,link(c,id,sp,t.id,false));
     row.setOnClickPendingIntent(R.id.row_check,writable&&recent?event(c,id,COMPLETE,sp,t.id):link(c,id,sp,t.id,false));root.addView(R.id.widget_rows,row);
    }
    count=data==null?0:data.optInt("count",rows.size());if(status==null&&data!=null)status=rows.isEmpty()?AppLocale.text(c,"Nenhuma pendência"):count+AppLocale.text(c," pendente(s)")+(writable?"":AppLocale.text(c," · só leitura"));
   }
  }
  if(status==null)status=OriginPolicy.token(token)?AppLocale.text(c,"Sem dados · toque ↻ ou abra app"):AppLocale.text(c,"Conecte no Orbis");
  if(override==null&&data!=null&&!recent&&!"chat".equals(k))status+=AppLocale.text(c," · última consulta");
  root.setTextViewText(R.id.widget_status,status);mgr.updateAppWidget(id,root);
 }
}
