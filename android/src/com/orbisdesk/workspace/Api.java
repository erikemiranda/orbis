package com.orbisdesk.workspace;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import org.json.*;
final class Api {
 static String encode(String s)throws UnsupportedEncodingException{return URLEncoder.encode(s,"UTF-8").replace("+","%20");}
 static HttpURLConnection open(String query,String token)throws Exception{
  Pairing p=OriginPolicy.pairing();
  if(p==null||!p.token.equals(token))throw new IOException("Conecte o Orbis primeiro.");
  return open(p,query);
 }
 static HttpURLConnection open(Pairing p,String query)throws Exception{
  HttpURLConnection h=p.connect("/api.php?"+query);h.setInstanceFollowRedirects(false);h.setConnectTimeout(10000);h.setReadTimeout(45000);h.setUseCaches(false);h.setRequestMethod("GET");h.setRequestProperty("Authorization","Bearer "+p.token);h.setRequestProperty("Accept-Encoding","identity");return h;
 }
 static final class AuthorizationDenied extends IOException{AuthorizationDenied(){super("Convite revogado ou sessão expirada.");}}
 static SessionAccess sessionAccess(Pairing p,JSONObject response)throws Exception{
  JSONArray rows=response.optJSONArray("spaces");if(rows==null)throw new IOException("Resposta de acesso inválida.");
  java.util.ArrayList<String> ids=new java.util.ArrayList<>();for(int i=0;i<rows.length();i++){JSONObject space=rows.optJSONObject(i);if(space==null)throw new IOException("Espaço inválido.");ids.add(space.optString("id"));}
  try{return SessionAccess.create(p,response.optString("role"),ids);}catch(IllegalArgumentException e){throw new AuthorizationDenied();}
 }
 static SessionAccess validate(Pairing p)throws Exception{
  HttpURLConnection h=open(p,"action=widget_session");h.setConnectTimeout(6000);h.setReadTimeout(8000);
  try{int status=h.getResponseCode();if(status==401||status==403)throw new AuthorizationDenied();if(status!=200)throw new IOException("Computador indisponível.");
   try(InputStream in=h.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){
    byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1){if(out.size()+n>1048576)throw new IOException("Resposta inválida.");out.write(b,0,n);}
    return sessionAccess(p,new JSONObject(new String(out.toByteArray(),StandardCharsets.UTF_8)));
   }
  }finally{h.disconnect();}
 }
 static JSONObject session(Pairing p)throws Exception{return profileRequest(p,"session",null);}
 static JSONObject updateProfile(Pairing p,JSONObject profile)throws Exception{return profileRequest(p,"profile_update",PersonalModel.shareProfile(profile));}
 private static JSONObject profileRequest(Pairing p,String action,JSONObject body)throws Exception{
  if(!"session".equals(action)&&!"profile_update".equals(action))throw new IOException("Ação inválida.");
  HttpURLConnection h=open(p,"action="+action);h.setConnectTimeout(6000);h.setReadTimeout(8000);
  try{
   if(body!=null){byte[] bytes=body.toString().getBytes(StandardCharsets.UTF_8);h.setRequestMethod("POST");h.setDoOutput(true);h.setRequestProperty("Content-Type","application/json");h.setFixedLengthStreamingMode(bytes.length);try(OutputStream out=h.getOutputStream()){out.write(bytes);}}
   check(h);try(InputStream in=h.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1){if(out.size()+n>1048576)throw new IOException("Resposta inválida.");out.write(b,0,n);}JSONObject r=new JSONObject(new String(out.toByteArray(),StandardCharsets.UTF_8));if(r.optJSONObject("profile")==null)throw new IOException("Perfil inválido.");return r;}
  }finally{h.disconnect();}
 }
 static void check(HttpURLConnection h)throws IOException{
  int code=h.getResponseCode();if(code==401||code==403)throw new AuthorizationDenied();if(code!=200)throw new IOException("Servidor respondeu HTTP "+code);
 }
 static JSONObject json(String query,String token)throws Exception{
  HttpURLConnection h=open(query,token);try{check(h);try(InputStream in=h.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){
   byte[] b=new byte[16384];int n;while((n=in.read(b))!=-1){if(out.size()+n>64*1024*1024)throw new IOException("Resposta muito grande");out.write(b,0,n);}return new JSONObject(new String(out.toByteArray(),StandardCharsets.UTF_8));
  }}finally{h.disconnect();}
 }
 static final class Metadata {
  final long bytes;final String name,mime,sha;
  Metadata(long b,String n,String m,String s){bytes=b;name=n;mime=m;sha=s;}
 }
 static Metadata metadata(String space,String id,String filename,String token)throws Exception{
  if(!OriginPolicy.id(space)||!OriginPolicy.id(id))throw new IOException("Arquivo inválido");
  HttpURLConnection h=open("action=download&space="+encode(space)+"&id="+encode(id),token);
  try{
   h.setRequestMethod("HEAD");int code=h.getResponseCode();
   if(code==200){
    long bytes=h.getContentLengthLong();String sha=h.getHeaderField("X-Content-SHA256");if(sha==null)sha=h.getHeaderField("ETag");if(sha!=null)sha=sha.replace("\"","").trim();
    if(bytes>=0&&sha!=null&&sha.matches("(?i)[0-9a-f]{64}")){
     // Filename from the user's explicit click is sanitized; metadata integrity is authoritative.
     return new Metadata(bytes,OriginPolicy.responseName(h.getHeaderField("Content-Disposition"),filename),OriginPolicy.mime(h.getContentType()),sha);
    }
   }else if(code==401||code==403||code==404)throw new IOException("Arquivo não disponível nesta área");
  }finally{h.disconnect();}
  // Older servers may not advertise HEAD/SHA. Use their authenticated private state metadata.
  JSONObject state=json("action=state&space="+encode(space),token);JSONArray files=state.getJSONArray("files");
  for(int i=0;i<files.length();i++){
   JSONObject f=files.getJSONObject(i);
   if(!f.optString("id").equals(id))continue;
   if(f.has("deletedAt")&&!f.isNull("deletedAt")&&!f.optString("deletedAt","").isEmpty())throw new IOException("Arquivo está na lixeira");
   long bytes=f.getLong("bytes");String sha=f.getString("sha256");
   if(bytes<0||!sha.matches("(?i)[0-9a-f]{64}"))throw new IOException("Metadados de integridade inválidos");
   return new Metadata(bytes,OriginPolicy.safeName(f.optString("filename",filename)),OriginPolicy.mime(f.optString("mime")),sha);
  }
  throw new IOException("Arquivo não encontrado");
 }
 static long download(String space,String id,String token,Metadata metadata,OutputStream out,Transfer.Progress p)throws Exception{
  HttpURLConnection h=open("action=download&space="+encode(space)+"&id="+encode(id),token);try{check(h);
   long n=h.getContentLengthLong();if(n>=0&&n!=metadata.bytes)throw new IOException("Tamanho do arquivo foi alterado");
   try(InputStream in=h.getInputStream()){return Transfer.verifiedCopy(in,out,metadata.bytes,metadata.sha,p);}
  }finally{h.disconnect();}
 }
 static void downloadApk(JSONObject m,String token,File tmp,Integrity.Progress p)throws Exception{
  long bytes=m.getLong("bytes");String sha=m.getString("sha256");
  if(bytes<=0||!sha.matches("(?i)[a-f0-9]{64}"))throw new IOException("Manifesto inválido");
  HttpURLConnection h=open("action=apk",token);try{check(h);long n=h.getContentLengthLong();if(n>=0&&n!=bytes)throw new IOException("APK incompleto");
   try(InputStream in=h.getInputStream()){Integrity.copy(in,tmp,bytes,sha,p);}
  }finally{h.disconnect();}
 }
}
