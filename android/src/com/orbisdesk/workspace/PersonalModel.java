package com.orbisdesk.workspace;
import org.json.*;
import java.util.*;
import java.time.LocalDate;

/** Independent local identity and workspace model. No pairing token or server authority. */
final class PersonalModel {
 static final String[] AVATARS={"initials","planet","star","moon","leaf","cat","fox","bird","lightning","flame","wave","gem","sun"};
 static final String[] MARKS={"Aa","🪐","⭐","🌙","🌿","🐈","🦊","🐦","⚡","🔥","🌊","💎","☀️"};
 final JSONObject db;
 PersonalModel(JSONObject source)throws JSONException{
  db=source==null?new JSONObject().put("schema",1).put("profile",new JSONObject()).put("projects",new JSONArray()):source;
  if(db.optInt("schema")!=1||db.optJSONObject("profile")==null||db.optJSONArray("projects")==null)throw new JSONException("Formato local inválido.");
 }
 static String field(String text,int max,boolean required){
  String s=(text==null?"":text).trim();if((required&&s.isEmpty())||s.codePointCount(0,s.length())>max)throw new IllegalArgumentException("Confira os campos e seus limites.");return s;
 }
 JSONObject profile(){return db.optJSONObject("profile");}
 boolean configured(){return !profile().optString("name").trim().isEmpty();}
 JSONArray projects(){return db.optJSONArray("projects");}
 JSONObject setProfile(String name,String position,String company,String avatar)throws JSONException{return setProfile(name,position,company,avatar,null);}
 JSONObject setProfile(String name,String position,String company,String avatar,String avatarImage)throws JSONException{
  if(!Arrays.asList(AVATARS).contains(avatar))throw new IllegalArgumentException("Avatar inválido.");
  JSONObject p=new JSONObject().put("id",profile().optString("id",UUID.randomUUID().toString())).put("name",field(name,80,true)).put("position",field(position,120,false)).put("company",field(company,160,false)).put("avatar",avatar);
  if(avatarImage!=null)p.put("avatarImage",validAvatar(avatarImage));
  else if(profile().has("avatarImage"))p.put("avatarImage",validAvatar(profile().optString("avatarImage")));
  db.put("profile",p);return p;
 }
 static String validAvatar(String value){
  if(value==null||value.isEmpty())return "";
  if(value.length()>65536)throw new IllegalArgumentException("Miniatura inválida.");
  byte[] b=java.util.Base64.getDecoder().decode(value);
  if(b.length<4||b.length>49152||(b[0]&255)!=255||(b[1]&255)!=216||!java.util.Base64.getEncoder().encodeToString(b).equals(value))throw new IllegalArgumentException("Miniatura JPEG inválida.");
  return value;
 }
 JSONObject project(String id){for(int i=0;i<projects().length();i++){JSONObject p=projects().optJSONObject(i);if(p!=null&&p.optString("id").equals(id))return p;}return null;}
 JSONObject addProject(String name,String kind)throws JSONException{
  if(projects().length()>=128)throw new IllegalArgumentException("Limite de espaços atingido.");
  if(!Arrays.asList("personal","work","project").contains(kind))throw new IllegalArgumentException("Tipo inválido.");
  JSONObject p=new JSONObject().put("id",UUID.randomUUID().toString()).put("name",field(name,180,true)).put("kind",kind).put("notes",new JSONArray()).put("tasks",new JSONArray()).put("events",new JSONArray());
  projects().put(p);return p;
 }
 JSONArray rows(String project,String kind){
  if(!Arrays.asList("notes","tasks","events").contains(kind))throw new IllegalArgumentException("Ferramenta inválida.");
  JSONObject p=project(project);if(p==null)throw new IllegalArgumentException("Espaço inválido.");return p.optJSONArray(kind);
 }
 JSONObject item(String project,String kind,String id){JSONArray a=rows(project,kind);for(int i=0;i<a.length();i++){JSONObject x=a.optJSONObject(i);if(x!=null&&id.equals(x.optString("id")))return x;}return null;}
 JSONObject saveItem(String project,String kind,String id,String title,String detail,String date,String status)throws JSONException{
  JSONArray a=rows(project,kind);JSONObject old=id==null?null:item(project,kind,id);
  if(id!=null&&old==null)throw new IllegalArgumentException("Registro não encontrado.");
  if(old==null&&a.length()>=2048)throw new IllegalArgumentException("Limite local de registros atingido.");
  String day=field(date,10,false);if(!day.isEmpty())LocalDate.parse(day);
  if(kind.equals("events")&&day.isEmpty())throw new IllegalArgumentException("Escolha a data do evento.");
  if(!Arrays.asList("todo","doing","done").contains(status))throw new IllegalArgumentException("Status inválido.");
  JSONObject r=new JSONObject().put("id",old==null?UUID.randomUUID().toString():old.optString("id")).put("title",field(title,240,true)).put("detail",field(detail,kind.equals("notes")?262144:65536,false)).put("date",day).put("status",status);
  if(old==null)a.put(r);else for(int i=0;i<a.length();i++)if(a.optJSONObject(i)==old){a.put(i,r);break;}
  return r;
 }
 void remove(String project,String kind,String id){JSONArray a=rows(project,kind);for(int i=0;i<a.length();i++){JSONObject r=a.optJSONObject(i);if(r!=null&&r.optString("id").equals(id)){a.remove(i);return;}}}
 /** Drafts and preferences live in the same authenticated private store as personal notes,
  * but are separately represented and never included in a shared profile. Older files default to autosave. */
 boolean noteAutosave(String project){return project(project).optBoolean("noteAutosave",true);}
 private JSONObject noteDrafts(String project,boolean create)throws JSONException{
  JSONObject p=project(project),d=p.optJSONObject("noteDrafts");
  if(d==null&&create){d=new JSONObject();p.put("noteDrafts",d);}return d;
 }
 JSONObject noteDraft(String project,String id)throws JSONException{
  JSONObject d=noteDrafts(project,false);return d==null?null:d.optJSONObject(id);
 }
 JSONObject noteDisplay(String project,String id)throws JSONException{
  JSONObject draft=noteDraft(project,id);return draft==null?item(project,"notes",id):draft;
 }
 JSONArray noteDisplayRows(String project)throws JSONException{
  JSONArray values=new JSONArray(),saved=rows(project,"notes");Set<String> seen=new HashSet<>();
  for(int i=0;i<saved.length();i++){JSONObject note=saved.optJSONObject(i);if(note!=null){String id=note.optString("id");seen.add(id);values.put(noteDisplay(project,id));}}
  JSONObject drafts=noteDrafts(project,false);if(drafts!=null){Iterator<String> ids=drafts.keys();while(ids.hasNext()){String id=ids.next();if(!seen.contains(id))values.put(drafts.getJSONObject(id));}}return values;
 }
 void stageNote(String project,String id,String title,String detail)throws JSONException{
  UUID.fromString(id);if(title.length()>240||detail.length()>262144)throw new IllegalArgumentException("Confira os campos e seus limites.");
  if(noteDisplay(project,id)==null&&noteDisplayRows(project).length()>=2048)throw new IllegalArgumentException("Limite local de registros atingido.");
  noteDrafts(project,true).put(id,new JSONObject().put("id",id).put("title",title).put("detail",detail).put("draft",true));
 }
 void commitNote(String project,String id)throws JSONException{
  JSONObject draft=noteDraft(project,id);if(draft==null)return;
  String title=draft.getString("title");if(title.trim().isEmpty())title="Sem título";
  JSONArray notes=rows(project,"notes");JSONObject old=item(project,"notes",id);
  if(old==null&&notes.length()>=2048)throw new IllegalArgumentException("Limite local de registros atingido.");
  JSONObject record=new JSONObject().put("id",id).put("title",title).put("detail",draft.getString("detail")).put("date","").put("status","todo");
  if(old==null)notes.put(record);else for(int i=0;i<notes.length();i++)if(notes.optJSONObject(i)==old){notes.put(i,record);break;}
  noteDrafts(project,false).remove(id);
 }
 void setNoteAutosave(String project,boolean enabled)throws JSONException{
  if(enabled){JSONObject drafts=noteDrafts(project,false);if(drafts!=null){List<String> ids=new ArrayList<>();Iterator<String> it=drafts.keys();while(it.hasNext())ids.add(it.next());for(String id:ids)commitNote(project,id);}}
  project(project).put("noteAutosave",enabled);
 }
 void removeNote(String project,String id)throws JSONException{
  JSONObject drafts=noteDrafts(project,false);if(drafts!=null)drafts.remove(id);remove(project,"notes",id);
 }
 static JSONObject shareProfile(JSONObject p)throws JSONException{JSONObject result=new JSONObject().put("name",field(p.optString("name"),80,true)).put("avatar",Arrays.asList(AVATARS).contains(p.optString("avatar"))?p.optString("avatar"):"initials").put("position",field(p.optString("position"),120,false)).put("company",field(p.optString("company"),160,false));if(p.has("avatarImage"))result.put("avatarImage",validAvatar(p.optString("avatarImage")));return result;}
}
