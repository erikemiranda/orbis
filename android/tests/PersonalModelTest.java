package com.orbisdesk.workspace;
import org.json.*;
public class PersonalModelTest {
 static int n;
 static void ok(boolean x,String msg){if(!x)throw new AssertionError(msg);System.out.println("PASS "+msg);n++;}
 public static void main(String[] args)throws Exception{
  PersonalModel d=new PersonalModel(null);ok(!d.configured()&&d.projects().length()==0,"fresh install requires personal profile");
  JSONObject profile=d.setProfile("Erike teste","Diretor de arte","Empresa teste","planet");
  ok(d.configured()&&profile.optString("avatar").equals("planet"),"local identity created with avatar/name/position/company");
  String pid=profile.optString("id");
  JSONObject a=d.addProject("Pessoal","personal"),b=d.addProject("Projeto teste","project");String aid=a.getString("id"),bid=b.getString("id");
  JSONObject note=d.saveItem(aid,"notes",null,"Nota","Conteúdo independente","","todo");
  JSONObject task=d.saveItem(bid,"tasks",null,"Tarefa","Descrição","2026-12-23","doing");
  JSONObject e=d.saveItem(bid,"events",null,"Evento","Agenda","2026-12-24","todo");
  ok(d.rows(aid,"tasks").length()==0&&d.rows(bid,"notes").length()==0,"project records are scoped");
  d.saveItem(bid,"tasks",task.getString("id"),"Tarefa","Concluída","2026-12-23","done");
  ok(d.rows(bid,"tasks").length()==1&&d.item(bid,"tasks",task.getString("id")).getString("status").equals("done"),"status and edit persist without duplicate");
  d=new PersonalModel(new JSONObject(d.db.toString()));ok(d.configured()&&d.profile().getString("id").equals(pid)&&d.item(aid,"notes",note.getString("id")).getString("detail").equals("Conteúdo independente"),"local reload preserves data and identity");
  d.setProfile("Erike teste","Artista","Empresa","moon");ok(pid.equals(d.profile().optString("id")),"editing profile preserves identity");
  JSONObject share=PersonalModel.shareProfile(d.profile());
  ok(share.length()==4&&!share.has("id")&&!share.has("role")&&!share.has("projects")&&share.optString("avatar").equals("moon"),"join payload is only presentation; no project data or role");
  d.remove(bid,"events",e.getString("id"));ok(d.rows(bid,"events").length()==0&&d.rows(aid,"notes").length()==1,"delete scoped to selected project and item");
  try{d.setProfile("","x","x","planet");throw new AssertionError("blank name accepted");}catch(IllegalArgumentException expected){ok(true,"blank name rejected");}
  try{d.setProfile("A","B","C","admin");throw new AssertionError("unsafe avatar accepted");}catch(IllegalArgumentException expected){ok(true,"unknown avatar rejected");}
  try{d.saveItem(aid,"events",null,"Sem data","","","todo");throw new AssertionError("empty event date accepted");}catch(IllegalArgumentException expected){ok(true,"event date required");}
  System.out.println(n+" personal model checks passed");
 }
}
