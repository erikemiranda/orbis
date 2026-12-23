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
  String noteId=note.getString("id"),newId=java.util.UUID.randomUUID().toString();
  ok(d.noteAutosave(aid)&&d.noteAutosave(bid),"older projects default to autosave enabled");
  d.setNoteAutosave(aid,false);d.stageNote(aid,noteId,"Título em edição","Texto  com espaços\n");d.stageNote(aid,newId,"Nova local","Ainda não salva");
  ok(d.item(aid,"notes",noteId).getString("title").equals("Nota")&&d.item(aid,"notes",newId)==null,"manual mode does not mutate existing notes or create saved shell");
  ok(d.noteDisplay(aid,noteId).getString("title").equals("Título em edição")&&d.noteDisplayRows(aid).length()==2,"live draft overlays existing row and lists new note");
  d=new PersonalModel(new JSONObject(d.db.toString()));
  ok(!d.noteAutosave(aid)&&d.noteAutosave(bid)&&d.noteDraft(aid,newId)!=null&&d.noteDraft(bid,newId)==null,"preference and draft survive reopen and remain scoped");
  d.commitNote(aid,noteId);
  ok(d.noteDraft(aid,noteId)==null&&d.noteDraft(aid,newId)!=null&&d.item(aid,"notes",noteId).getString("detail").equals("Texto  com espaços\n"),"explicit save commits only chosen note, preserving text whitespace");
  d.commitNote(aid,newId);
  ok(d.item(aid,"notes",newId)!=null&&d.noteDraft(aid,newId)==null&&d.rows(aid,"notes").length()==2,"manual new note promotes same ID once");
  d.stageNote(aid,noteId,"","body");d.stageNote(aid,newId,"Outro","body2");d.setNoteAutosave(aid,true);
  ok(d.noteAutosave(aid)&&d.noteDraft(aid,noteId)==null&&d.noteDraft(aid,newId)==null&&d.item(aid,"notes",noteId).getString("title").equals("Sem título"),"enable autosave commits local pending drafts in selected project");
  d.setNoteAutosave(aid,false);d.stageNote(aid,newId,"Exclusão","draft");d.removeNote(aid,newId);
  ok(d.noteDisplay(aid,newId)==null&&d.rows(aid,"notes").length()==1,"delete removes both saved note and draft");
  ok(!PersonalModel.shareProfile(d.profile()).toString().contains("draft"),"draft data is never in share profile");
  System.out.println(n+" personal model checks passed");
 }
}
