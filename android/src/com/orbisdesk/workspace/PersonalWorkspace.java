package com.orbisdesk.workspace;
import android.app.*;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.*;
import android.widget.*;
import android.text.InputFilter;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import org.json.*;

/** Offline-first private workspace; never accesses a remote project. */
final class PersonalWorkspace {
 private String tr(String value){return AppLocale.text(host,value);}

 private final MainActivity host;private final Runnable join,openPaired,checkUpdate;
 private final ScrollView root;private final LinearLayout panel;
 private PersonalModel model;private String selected="",section="notes";
 private final java.util.Map<String,TextView[]> noteRows=new java.util.HashMap<>();
 private static final int BG=MainActivity.BLACK,TEXT=MainActivity.WHITE,MUTED=MainActivity.MUTED,ACCENT=MainActivity.ACCENT,CARD=0xff2d3339;
 PersonalWorkspace(MainActivity a,Runnable join,Runnable openPaired,Runnable checkUpdate){
  host=a;this.join=join;this.openPaired=openPaired;this.checkUpdate=checkUpdate;
  root=new ScrollView(a);root.setFillViewport(true);root.setBackgroundColor(BG);panel=new LinearLayout(a);panel.setOrientation(LinearLayout.VERTICAL);panel.setPadding(dp(20),dp(18),dp(20),dp(22));ScrollView.LayoutParams lp=new ScrollView.LayoutParams(-1,-2);lp.gravity=Gravity.CENTER_HORIZONTAL;root.addView(panel,lp);root.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,or,ob)->{int width=Math.min(r-l,dp(760));if(width>0&&panel.getLayoutParams().width!=width){android.view.ViewGroup.LayoutParams next=panel.getLayoutParams();next.width=width;panel.setLayoutParams(next);}});reload();
 }
 View view(){return root;}
 private int dp(int n){return (int)(n*host.getResources().getDisplayMetrics().density+.5f);}
 private TextView text(String value,int sp,int color,boolean bold){TextView t=new TextView(host);t.setText(value);t.setTextSize(sp);t.setTextColor(color);t.setTypeface(Typeface.create("sans-serif",bold?Typeface.BOLD:Typeface.NORMAL));t.setPadding(0,dp(4),0,dp(4));return t;}
 private void head(String kicker,String title,String desc){panel.addView(text(kicker,11,ACCENT,true));panel.addView(text(title,29,TEXT,true));panel.addView(text(desc,14,MUTED,false));space(panel,12);}
 private void space(LinearLayout p,int n){View v=new View(host);p.addView(v,new LinearLayout.LayoutParams(1,dp(n)));}
 private GradientDrawable bg(int color){GradientDrawable b=new GradientDrawable();b.setColor(color);b.setCornerRadius(dp(8));return b;}
 private LinearLayout card(LinearLayout parent){LinearLayout v=new LinearLayout(host);v.setOrientation(LinearLayout.VERTICAL);v.setPadding(dp(14),dp(12),dp(14),dp(12));v.setBackground(bg(CARD));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.bottomMargin=dp(8);parent.addView(v,lp);return v;}
 private Button action(LinearLayout p,String label,Runnable r,boolean primary){Button b=new Button(host);b.setAllCaps(false);b.setText(label);b.setTextColor(primary?BG:TEXT);b.setBackground(bg(primary?ACCENT:0xff3a4149));b.setPadding(dp(10),dp(8),dp(10),dp(8));b.setMinHeight(dp(46));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.topMargin=dp(5);lp.bottomMargin=dp(3);p.addView(b,lp);b.setOnClickListener(v->r.run());return b;}
 private EditText edit(LinearLayout p,String label,String value,int limit,boolean multi){p.addView(text(label,13,MUTED,false));EditText e=new EditText(host);e.setText(value);e.setTextColor(TEXT);e.setHintTextColor(MUTED);e.setSingleLine(!multi);e.setFilters(new InputFilter[]{new InputFilter.LengthFilter(limit)});if(multi){e.setMinLines(4);e.setGravity(Gravity.TOP);}p.addView(e,new LinearLayout.LayoutParams(-1,-2));return e;}
 private LinearLayout form(){LinearLayout p=new LinearLayout(host);p.setOrientation(LinearLayout.VERTICAL);p.setPadding(dp(18),dp(12),dp(18),dp(12));return p;}
 private ScrollView scroll(LinearLayout p){ScrollView s=new ScrollView(host);s.addView(p);return s;}
 private void notice(String msg){Toast.makeText(host,msg,Toast.LENGTH_LONG).show();}
 private void reload(){try{model=PersonalStore.load(host);render();}catch(Exception e){panel.removeAllViews();head(tr("ORBIS / PROTEÇÃO"),tr("Dados pessoais indisponíveis"),tr("Não foi possível abrir os dados locais. Nada será substituído ou apagado."));action(panel,tr("Tentar novamente"),this::reload,true);action(panel,tr("Checar atualização"),checkUpdate,false);}}
 private interface Change {void run()throws Exception;}
 private boolean save(Change change){try{change.run();PersonalStore.save(host,model);return true;}catch(Exception e){notice(e instanceof IllegalArgumentException?tr(e.getMessage()):tr("Não foi possível salvar. Os dados anteriores foram preservados."));reload();return false;}}
 private void render(){
  panel.removeAllViews();noteRows.clear();if(model==null)return;
  if(!model.configured()){profileForm(panel,true);return;}
  if(!selected.isEmpty()&&model.project(selected)!=null){projectPage();return;}
  JSONObject me=model.profile();String name=me.optString("name");head(tr("ORBIS / SEU ESPAÇO"),tr("Olá, ")+name,tr("Seu perfil e seus projetos locais são independentes de qualquer computador."));
  LinearLayout profile=card(panel);if(!addPhoto(profile,me.optString("avatarImage"),60))addAvatarMark(profile,mark(me),60);profile.addView(text(name,20,TEXT,true));String sub=me.optString("position")+(me.optString("company").isEmpty()?"":" · "+me.optString("company"));if(!sub.trim().isEmpty())profile.addView(text(sub,13,MUTED,false));action(profile,tr("Editar meu perfil"),()->{panel.removeAllViews();profileForm(panel,false);},false);
  panel.addView(text(tr("MEUS ESPAÇOS LOCAIS"),12,ACCENT,true));for(int i=0;i<model.projects().length();i++){JSONObject p=model.projects().optJSONObject(i);if(p==null)continue;LinearLayout c=card(panel);c.addView(text(p.optString("name"),19,TEXT,true));c.addView(text(p.optJSONArray("notes").length()+tr(" notas · ")+p.optJSONArray("tasks").length()+tr(" tarefas · ")+p.optJSONArray("events").length()+tr(" eventos"),13,MUTED,false));action(c,tr("Abrir espaço"),()->{selected=p.optString("id");section="notes";render();},false);}
  if(model.projects().length()==0)panel.addView(text(tr("Ainda não há projetos. Crie seu primeiro espaço, mesmo sem rede."),14,MUTED,false));
  action(panel,tr("+ Criar espaço local"),this::newProject,true);
  space(panel,15);panel.addView(text(tr("PROJETOS COMPARTILHADOS"),12,ACCENT,true));panel.addView(text(tr("O convite concede acesso ao projeto de outra pessoa. Seu perfil viaja com você, mediante confirmação."),14,MUTED,false));
  action(panel,tr("Entrar em projeto por código ou QR"),join,false);
  if(Secrets.pairing(host)!=null)action(panel,tr("Abrir projeto conectado"),openPaired,false);
  space(panel,10);action(panel,tr("Navegador rápido"),()->host.openQuickBrowser(""),false);action(panel,tr("Checar atualização"),checkUpdate,false);panel.addView(text("Orbis "+Updates.VERSION+tr(" · Modo pessoal local\nCriado por Erike Miranda"),11,MUTED,false));
 }
 private ImageView roundAvatarView(){ImageView v=new ImageView(host);v.setScaleType(ImageView.ScaleType.CENTER_CROP);v.setOutlineProvider(new ViewOutlineProvider(){@Override public void getOutline(View view,android.graphics.Outline outline){int size=Math.min(view.getWidth(),view.getHeight());int left=(view.getWidth()-size)/2,top=(view.getHeight()-size)/2;outline.setOval(left,top,left+size,top+size);}});v.setClipToOutline(true);return v;}
 private boolean addPhoto(LinearLayout parent,String image,int size){android.graphics.Bitmap b=AvatarThumbnail.decode(image);if(b==null)return false;ImageView v=roundAvatarView();v.setImageBitmap(b);LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(dp(size),dp(size));lp.gravity=Gravity.CENTER_HORIZONTAL;parent.addView(v,lp);return true;}
 private void addAvatarMark(LinearLayout parent,String mark,int size){TextView v=text(mark,24,ACCENT,true);v.setGravity(Gravity.CENTER);v.setPadding(0,0,0,0);GradientDrawable circle=new GradientDrawable();circle.setShape(GradientDrawable.OVAL);circle.setColor(BG);circle.setStroke(dp(1),ACCENT);v.setBackground(circle);LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(dp(size),dp(size));lp.gravity=Gravity.CENTER_HORIZONTAL;parent.addView(v,lp);}
 private String mark(JSONObject p){String a=p.optString("avatar","initials");for(int i=0;i<PersonalModel.AVATARS.length;i++)if(PersonalModel.AVATARS[i].equals(a)&&i>0)return PersonalModel.MARKS[i];String n=p.optString("name","?");return n.isEmpty()?"?":new String(Character.toChars(n.codePointAt(0))).toUpperCase(java.util.Locale.ROOT);}
 private void profileForm(LinearLayout p,boolean first){
  if(first){ImageView logo=new ImageView(host);logo.setImageResource(R.drawable.ic_orbis);logo.setContentDescription("Orbis");logo.setScaleType(ImageView.ScaleType.FIT_CENTER);LinearLayout.LayoutParams markLp=new LinearLayout.LayoutParams(dp(68),dp(68));markLp.gravity=Gravity.CENTER_HORIZONTAL;p.addView(logo,markLp);space(p,12);}
  head(tr("ORBIS / IDENTIDADE"),first?tr("Crie seu perfil."):tr("Meu perfil."),tr("Seu nome, avatar, cargo e empresa ficam neste aparelho. Você pode usá-los para se apresentar em projetos compartilhados."));
  JSONObject old=model.profile();EditText name=edit(p,tr("Seu nome"),old.optString("name"),80,false),position=edit(p,tr("Cargo (opcional)"),old.optString("position"),120,false),company=edit(p,tr("Empresa (opcional)"),old.optString("company"),160,false);
  p.addView(text("AVATAR",12,ACCENT,true));final String[] chosen={old.optString("avatar","initials")};final String[] chosenPhoto={old.optString("avatarImage","")};ImageView photoPreview=roundAvatarView();LinearLayout.LayoutParams photoLp=new LinearLayout.LayoutParams(dp(76),dp(76));photoLp.gravity=Gravity.CENTER_HORIZONTAL;p.addView(photoPreview,photoLp);Runnable showPhoto=()->{android.graphics.Bitmap b=AvatarThumbnail.decode(chosenPhoto[0]);photoPreview.setImageBitmap(b);photoPreview.setVisibility(b==null?View.GONE:View.VISIBLE);};showPhoto.run();action(p,tr("Escolher foto do dispositivo (até 20 MB)"),()->host.pickPersonalAvatar(img->{chosenPhoto[0]=img;showPhoto.run();}),false);action(p,tr("Remover foto"),()->{chosenPhoto[0]="";showPhoto.run();},false);final Button[] cells=new Button[PersonalModel.AVATARS.length];for(int i=0;i<cells.length;i+=4){LinearLayout row=new LinearLayout(host);row.setOrientation(LinearLayout.HORIZONTAL);p.addView(row,new LinearLayout.LayoutParams(-1,-2));for(int j=i;j<Math.min(cells.length,i+4);j++){final int idx=j;Button b=new Button(host);cells[j]=b;b.setText(PersonalModel.MARKS[j]);b.setTextSize(22);b.setContentDescription("Avatar "+PersonalModel.AVATARS[j]);b.setTextColor(TEXT);b.setBackground(bg(chosen[0].equals(PersonalModel.AVATARS[j])?0xff44796c:CARD));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,dp(52),1);lp.setMargins(dp(3),dp(3),dp(3),dp(3));row.addView(b,lp);b.setOnClickListener(v->{chosenPhoto[0]="";showPhoto.run();chosen[0]=PersonalModel.AVATARS[idx];for(int k=0;k<cells.length;k++){if(cells[k]!=null){cells[k].setBackground(bg(k==idx?0xff44796c:CARD));cells[k].setSelected(k==idx);}}});}}
  space(p,14);p.addView(text(tr("Cargo e empresa são de apresentação; as permissões de cada projeto são definidas pelo responsável."),12,MUTED,false));action(p,first?tr("Criar meu perfil"):tr("Salvar perfil"),()->{
   if(save(()->{model.setProfile(name.getText().toString(),position.getText().toString(),company.getText().toString(),chosen[0],chosenPhoto[0]);if(first&&model.projects().length()==0)model.addProject("Pessoal","personal");})){((android.view.inputmethod.InputMethodManager)host.getSystemService(android.content.Context.INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(name.getWindowToken(),0);render();}
  },true);if(!first)action(p,tr("Voltar"),this::render,false);
 }
 /** Keep the native Spinner/selection model, but use an app-themed sheet
  * in portrait. Landscape continues to use the platform dropdown unchanged. */
 private Spinner optionSpinner(String title,String[] options){
  Spinner s=new Spinner(host){
   @Override public boolean performClick(){
    if(host.getResources().getConfiguration().orientation!=android.content.res.Configuration.ORIENTATION_PORTRAIT)return super.performClick();
    if(!isEnabled())return false;
    return showOptionSheet(this,title);
   }
  };
  s.setAdapter(new ArrayAdapter<String>(host,android.R.layout.simple_spinner_dropdown_item,options));return s;
 }
 private boolean showOptionSheet(Spinner source,String title){
  SpinnerAdapter adapter=source.getAdapter();if(adapter==null||adapter.getCount()==0)return false;
  Dialog sheet=new Dialog(host);sheet.requestWindowFeature(Window.FEATURE_NO_TITLE);
  LinearLayout content=form();content.setBackground(bg(CARD));content.addView(text(title,16,TEXT,true));
  LinearLayout choices=new LinearLayout(host);choices.setOrientation(LinearLayout.VERTICAL);
  ScrollView sc=scroll(choices);int maxH=Math.max(dp(92),host.getResources().getDisplayMetrics().heightPixels/2);
  content.addView(sc,new LinearLayout.LayoutParams(-1,Math.min(maxH,dp(adapter.getCount()*58))));
  for(int i=0;i<adapter.getCount();i++){
   final int index=i;boolean chosen=index==source.getSelectedItemPosition();String label=String.valueOf(adapter.getItem(i));
   Button b=action(choices,(chosen?"✓  ":"")+label,()->{if(source.isEnabled()&&source.getAdapter()==adapter&&index<adapter.getCount()){source.setSelection(index);sheet.dismiss();}},chosen);
   b.setGravity(Gravity.CENTER_VERTICAL|Gravity.START);b.setContentDescription(label+(chosen?tr(", selecionado"):""));b.setSelected(chosen);
   if(adapter instanceof ListAdapter)b.setEnabled(((ListAdapter)adapter).isEnabled(index));
  }
  action(content,tr("Fechar"),sheet::dismiss,false);sheet.setContentView(content);sheet.setCancelable(true);sheet.setCanceledOnTouchOutside(true);
  sheet.show();Window window=sheet.getWindow();if(window!=null){window.setBackgroundDrawableResource(android.R.color.transparent);window.setGravity(Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL);window.setLayout(Math.min(dp(460),Math.max(dp(140),host.getResources().getDisplayMetrics().widthPixels-dp(16))),WindowManager.LayoutParams.WRAP_CONTENT);window.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);window.setDimAmount(.58f);}
  return true;
 }
 private void newProject(){LinearLayout p=form();EditText name=edit(p,tr("Nome do espaço"),"",180,false);Spinner kind=optionSpinner(tr("Tipo de espaço"),new String[]{tr("Projeto"),tr("Pessoal"),tr("Trabalho")});p.addView(kind);AlertDialog d=new AlertDialog.Builder(host).setTitle(tr("Novo espaço local")).setView(scroll(p)).setNegativeButton(tr("Cancelar"),null).setPositiveButton(tr("Criar"),null).create();d.setOnShowListener(v->d.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(w->{if(save(()->{JSONObject project=model.addProject(name.getText().toString(),new String[]{"project","personal","work"}[kind.getSelectedItemPosition()]);selected=project.optString("id");section="notes";})){d.dismiss();render();}}));d.show();}
 private void projectPage(){
  JSONObject p=model.project(selected);head("ORBIS / LOCAL",p.optString("name"),tr("Dados neste dispositivo. Este espaço não foi compartilhado nem sincronizado."));
  action(panel,tr("← Meus espaços"),()->{selected="";render();},false);
  LinearLayout tabs=new LinearLayout(host);tabs.setOrientation(LinearLayout.HORIZONTAL);panel.addView(tabs,new LinearLayout.LayoutParams(-1,-2));String[] kinds={"notes","tasks","events"};String[] labels={tr("Notas"),tr("Tarefas"),tr("Agenda")};
  for(int i=0;i<kinds.length;i++){String k=kinds[i];Button b=new Button(host);b.setText(labels[i]);b.setAllCaps(false);b.setTextColor(section.equals(k)?BG:TEXT);b.setBackground(bg(section.equals(k)?ACCENT:CARD));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,dp(48),1);lp.setMargins(dp(3),dp(4),dp(3),dp(4));tabs.addView(b,lp);b.setOnClickListener(v->{section=k;render();});}
  action(panel,"+ "+(section.equals("notes")?tr("Nova nota"):section.equals("tasks")?tr("Nova tarefa"):tr("Novo evento")),()->itemForm(null),true);
  JSONArray a=model.rows(selected,section);if(section.equals("notes")){try{a=model.noteDisplayRows(selected);}catch(JSONException e){notice(tr("Não foi possível abrir os rascunhos."));return;}}if(a.length()==0)panel.addView(text(tr("Nada por aqui ainda."),14,MUTED,false));
  if(section.equals("events"))calendar(a);
  else if(section.equals("tasks")){for(String state:new String[]{"todo","doing","done"}){panel.addView(text(statusName(state),13,ACCENT,true));for(int i=0;i<a.length();i++){JSONObject item=a.optJSONObject(i);if(item!=null&&state.equals(item.optString("status")))itemRow(item);}}}
  else for(int i=0;i<a.length();i++){JSONObject item=a.optJSONObject(i);if(item!=null)noteRow(item);}
 }
 private String statusName(String s){return "done".equals(s)?tr("Concluída"):"doing".equals(s)?tr("Em andamento"):tr("A fazer");}
 private void itemRow(JSONObject item){LinearLayout c=card(panel);c.addView(text(item.optString("title"),18,TEXT,true));String detail=item.optString("detail");if(detail.length()>160)detail=detail.substring(0,160)+"…";if(!detail.isEmpty())c.addView(text(detail,14,MUTED,false));if(!item.optString("date").isEmpty())c.addView(text(item.optString("date"),12,ACCENT,false));action(c,tr("Abrir / editar"),()->itemForm(item),false);}
 private void noteRow(JSONObject item){
  String id=item.optString("id");LinearLayout c=card(panel);TextView title=text("",18,TEXT,true),excerpt=text("",14,MUTED,false),state=text("",12,ACCENT,false);c.addView(title);c.addView(excerpt);c.addView(state);noteRows.put(id,new TextView[]{title,excerpt,state});updateNoteRow(id,item.optString("title"),item.optString("detail"),item.optBoolean("draft",false)? tr("Rascunho neste aparelho"):"");action(c,tr("Abrir / editar"),()->{try{noteForm(model.noteDisplay(selected,id));}catch(JSONException e){notice(tr("Não foi possível abrir a nota."));}},false);
 }
 private void updateNoteRow(String id,String title,String detail,String status){
  TextView[] row=noteRows.get(id);if(row==null)return;row[0].setText(title.trim().isEmpty()?tr("Sem título"):title);row[1].setText(detail.length()>160?detail.substring(0,160)+"…":detail);row[1].setVisibility(detail.isEmpty()?View.GONE:View.VISIBLE);row[2].setText(status);row[2].setVisibility(status.isEmpty()?View.GONE:View.VISIBLE);
 }
 private interface NoteChange {void run(PersonalModel next)throws Exception;}
 /** Publish an in-memory state only after the existing encrypted atomic store accepts it. */
 private void changeNote(NoteChange change)throws Exception{
  PersonalModel next=new PersonalModel(new JSONObject(model.db.toString()));change.run(next);PersonalStore.save(host,next);model=next;
 }
 private void calendar(JSONArray a){
  LocalDate first=LocalDate.now().withDayOfMonth(1);panel.addView(text(first.format(DateTimeFormatter.ofPattern("MMMM yyyy",AppLocale.locale(host))),17,TEXT,true));
  int offset=first.getDayOfWeek().getValue()%7,days=first.lengthOfMonth();LinearLayout week=new LinearLayout(host);panel.addView(week);for(String n:AppLocale.weekdays(host,true)){TextView t=text(n,12,MUTED,false);t.setGravity(Gravity.CENTER);week.addView(t,new LinearLayout.LayoutParams(0,dp(28),1));}
  for(int ix=0;ix<offset+days;ix+=7){LinearLayout row=new LinearLayout(host);panel.addView(row);for(int j=0;j<7;j++){int day=ix+j-offset+1;String s="";int color=MUTED;if(day>0&&day<=days){LocalDate date=first.withDayOfMonth(day);s=""+day;for(int k=0;k<a.length();k++)if(date.toString().equals(a.optJSONObject(k).optString("date"))){s+="•";break;}if(date.equals(LocalDate.now()))color=ACCENT;}TextView t=text(s,13,color,color==ACCENT);t.setGravity(Gravity.CENTER);row.addView(t,new LinearLayout.LayoutParams(0,dp(34),1));}}
  java.util.List<JSONObject> list=new java.util.ArrayList<>();for(int i=0;i<a.length();i++)if(a.optJSONObject(i)!=null)list.add(a.optJSONObject(i));list.sort(java.util.Comparator.comparing(x->x.optString("date")));for(JSONObject item:list)itemRow(item);
 }
 private void noteForm(JSONObject old){
  final String project=selected,id=old==null?java.util.UUID.randomUUID().toString():old.optString("id");
  if(old==null){try{changeNote(next->{next.stageNote(project,id,tr("Nova nota"),"");if(next.noteAutosave(project))next.commitNote(project,id);});render();}catch(Exception e){notice(tr("Não foi possível criar a nota. Os dados anteriores foram preservados."));return;}}
  JSONObject current;try{current=model.noteDisplay(project,id);}catch(JSONException e){notice(tr("Não foi possível abrir a nota."));return;}if(current==null)return;
  LinearLayout p=form();EditText title=edit(p,tr("Título"),current.optString("title"),240,false);EditText detail=edit(p,tr("Texto"),current.optString("detail"),262144,true);
  Switch autosave=new Switch(host);autosave.setText(tr("Salvar automaticamente"));autosave.setTextColor(TEXT);autosave.setChecked(model.noteAutosave(project));autosave.setMinHeight(dp(48));p.addView(autosave);
  TextView status=text(current.optBoolean("draft")?tr("Rascunho protegido neste aparelho"):tr("✓ Salvo neste aparelho"),12,ACCENT,false);p.addView(status);
  final boolean[] safe={true},changing={false};
  Button saveNow=action(p,tr("Salvar agora"),()->{},true);
  Runnable refresh=()->{boolean auto=model.noteAutosave(project);saveNow.setVisibility(auto?View.GONE:View.VISIBLE);try{saveNow.setEnabled(!safe[0]||model.noteDraft(project,id)!=null);}catch(JSONException e){saveNow.setEnabled(true);}};
  java.util.function.Consumer<Boolean> persist=commit->{
   String name=title.getText().toString(),body=detail.getText().toString();
   try{changeNote(next->{next.stageNote(project,id,name,body);if(commit)next.commitNote(project,id);});safe[0]=true;status.setText(commit?tr("✓ Salvo neste aparelho"):tr("Rascunho protegido neste aparelho"));}
   catch(Exception e){safe[0]=false;status.setText(tr("⚠ Não foi possível proteger as alterações. Mantenha esta nota aberta e tente novamente."));}
   updateNoteRow(id,name,body,!safe[0]?tr("Alterações ainda não gravadas"):commit?"":tr("Rascunho neste aparelho"));refresh.run();
  };
  saveNow.setOnClickListener(v->persist.accept(true));refresh.run();
  autosave.setOnCheckedChangeListener((button,enabled)->{
   if(changing[0])return;
   try{changeNote(next->{if(!safe[0])next.stageNote(project,id,title.getText().toString(),detail.getText().toString());next.setNoteAutosave(project,enabled);});safe[0]=true;render();status.setText(enabled?tr("✓ Salvo automaticamente neste aparelho"):model.noteDraft(project,id)!=null?tr("Rascunho protegido neste aparelho"):tr("Salvamento manual ativado"));}
   catch(Exception e){changing[0]=true;autosave.setChecked(model.noteAutosave(project));changing[0]=false;notice(tr("Não foi possível alterar o salvamento. Os dados anteriores foram preservados."));}
   refresh.run();
  });
  android.text.TextWatcher watcher=new android.text.TextWatcher(){public void beforeTextChanged(CharSequence s,int st,int count,int after){}public void onTextChanged(CharSequence s,int st,int before,int count){persist.accept(model.noteAutosave(project));}public void afterTextChanged(android.text.Editable e){}};
  title.addTextChangedListener(watcher);detail.addTextChangedListener(watcher);
  AlertDialog d=new AlertDialog.Builder(host).setTitle(tr("Nota pessoal")).setView(scroll(p)).setCancelable(false).setNeutralButton(tr("Excluir"),null).setPositiveButton(tr("Fechar"),null).create();
  d.setOnShowListener(v->{title.requestFocus();title.setSelection(title.length());d.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(w->{if(!safe[0])persist.accept(model.noteAutosave(project));if(safe[0]){d.dismiss();render();}});d.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener(w->new AlertDialog.Builder(host).setTitle(tr("Excluir esta nota?")).setMessage(tr("A nota e seu rascunho neste aparelho serão excluídos.")).setNegativeButton(tr("Cancelar"),null).setPositiveButton(tr("Excluir"),(x,y)->{try{changeNote(next->next.removeNote(project,id));d.dismiss();render();}catch(Exception e){notice(tr("Não foi possível excluir. Os dados anteriores foram preservados."));}}).show());});d.show();
 }
 private void itemForm(JSONObject old){if("notes".equals(section)){noteForm(old);return;}String kind=section,id=old==null?null:old.optString("id");LinearLayout p=form();EditText title=edit(p,tr("Título"),old==null?"":old.optString("title"),240,false);EditText detail=edit(p,kind.equals("notes")?tr("Texto"):tr("Descrição"),old==null?"":old.optString("detail"),kind.equals("notes")?262144:65536,true);String[] date={old==null?"":old.optString("date")};if(kind.equals("events")&&date[0].isEmpty())date[0]=LocalDate.now().toString();if(!kind.equals("notes")){Button set=action(p,date[0].isEmpty()?tr("Definir data"):date[0],()->{},false);set.setOnClickListener(v->{LocalDate dt=date[0].isEmpty()?LocalDate.now():LocalDate.parse(date[0]);new DatePickerDialog(host,(view,y,m,d)->{date[0]=LocalDate.of(y,m+1,d).toString();set.setText(date[0]);},dt.getYear(),dt.getMonthValue()-1,dt.getDayOfMonth()).show();});if(kind.equals("tasks"))action(p,tr("Limpar data"),()->{date[0]="";set.setText(tr("Definir data"));},false);}
  Spinner state=optionSpinner(tr("Status da tarefa"),new String[]{tr("A fazer"),tr("Em andamento"),tr("Concluída")});String[] statuses={"todo","doing","done"};if(kind.equals("tasks")){p.addView(text(tr("Status"),13,MUTED,false));p.addView(state);if(old!=null)state.setSelection(java.util.Arrays.asList(statuses).indexOf(old.optString("status")));}
  AlertDialog.Builder builder=new AlertDialog.Builder(host).setTitle(old==null?tr("Novo registro"):tr("Editar registro")).setView(scroll(p)).setNegativeButton(tr("Cancelar"),null).setPositiveButton(tr("Salvar"),null);if(old!=null)builder.setNeutralButton(tr("Excluir"),null);AlertDialog d=builder.create();d.setOnShowListener(v->{title.requestFocus();d.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(w->{if(save(()->model.saveItem(selected,kind,id,title.getText().toString(),detail.getText().toString(),date[0],statuses[Math.max(0,state.getSelectedItemPosition())]))){d.dismiss();render();}});if(old!=null)d.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener(w->new AlertDialog.Builder(host).setTitle(tr("Excluir registro local?")).setMessage(tr("Somente este registro será excluído.")).setNegativeButton(tr("Cancelar"),null).setPositiveButton(tr("Excluir"),(x,y)->{if(save(()->model.remove(selected,kind,id))){d.dismiss();render();}}).show());});d.show();
 }
}
