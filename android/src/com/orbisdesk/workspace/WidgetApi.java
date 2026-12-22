package com.orbisdesk.workspace;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import org.json.*;
final class WidgetApi {
 static final class Denied extends IOException{Denied(){super("Sem acesso");}}
 static JSONObject query(Pairing pair,String action,String token,String space,JSONObject body,long deadline)throws Exception{
  if(android.os.SystemClock.elapsedRealtime()>=deadline)throw new InterruptedIOException("Tempo da consulta esgotado");
  if(pair==null||pair!=OriginPolicy.pairing()||!pair.token.equals(token)||!action.matches("widget_session|widget_tasks|widget_calendar|task_complete"))throw new IOException("Sessão inválida");
  if(!"widget_session".equals(action)&&!OriginPolicy.id(space))throw new IOException("Espaço inválido");
  String q="action="+action+("widget_session".equals(action)?"":"&space="+Api.encode(space));
  HttpURLConnection h=Api.open(pair,q);
  int remaining=(int)Math.max(1,Math.min(7000,deadline-android.os.SystemClock.elapsedRealtime()));h.setConnectTimeout(Math.min(5000,remaining));h.setReadTimeout(remaining);
  try{
   if(body!=null){byte[] b=body.toString().getBytes(StandardCharsets.UTF_8);h.setRequestMethod("POST");h.setDoOutput(true);h.setRequestProperty("Content-Type","application/json");h.setFixedLengthStreamingMode(b.length);try(OutputStream out=h.getOutputStream()){out.write(b);}}
   int code=h.getResponseCode();if(code==401||code==403||code==404)throw new Denied();if(code!=200)throw new IOException("Requisição não concluída");
   try(InputStream in=h.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1){if(android.os.SystemClock.elapsedRealtime()>=deadline||Thread.currentThread().isInterrupted())throw new InterruptedIOException("Tempo da consulta esgotado");if(out.size()+n>4*1024*1024)throw new IOException("Resposta muito grande");out.write(b,0,n);}return new JSONObject(new String(out.toByteArray(),StandardCharsets.UTF_8));}
  }finally{h.disconnect();}
 }
 static JSONObject session(String token)throws Exception{return session(token,android.os.SystemClock.elapsedRealtime()+12000);}
 static JSONObject session(String token,long deadline)throws Exception{Pairing p=OriginPolicy.pairing();JSONObject result=query(p,"widget_session",token,"",null,deadline);if(p==null||p!=OriginPolicy.pairing())throw new Denied();try{SessionAccess scope=Api.sessionAccess(p,result);if(!SessionAccess.install(scope))throw new Denied();return result;}catch(Api.AuthorizationDenied e){throw new Denied();}}
 static JSONObject tasks(Pairing pair,String token,String space,long deadline)throws Exception{return query(pair,"widget_tasks",token,space,null,deadline);}
 static JSONObject calendar(Pairing pair,String token,String space,long deadline)throws Exception{return query(pair,"widget_calendar",token,space,null,deadline);}
 static void complete(Pairing pair,String token,String space,String task)throws Exception{if(!OriginPolicy.id(task))throw new IOException("Tarefa inválida");query(pair,"task_complete",token,space,new JSONObject().put("id",task),android.os.SystemClock.elapsedRealtime()+7000);}
}
