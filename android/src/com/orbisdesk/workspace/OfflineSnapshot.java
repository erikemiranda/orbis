package com.orbisdesk.workspace;
import android.content.Context;
import android.security.keystore.*;
import android.util.AtomicFile;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import org.json.*;

/** One last synced workspace for read-only consultation; no queued writes or cached attachments/chat. */
final class OfflineSnapshot {
 private static final String ALIAS="orbis.offline.v1";
 private static final int LIMIT=1024*1024;
 private static String last="";
 private static AtomicFile file(Context c){return new AtomicFile(new File(c.getFilesDir(),"offline-v1.enc"));}
 private static SecretKey key()throws Exception{
  KeyStore store=KeyStore.getInstance("AndroidKeyStore");store.load(null);
  if(!store.containsAlias(ALIAS)){
   KeyGenerator g=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");
   g.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());return g.generateKey();
  }
  return (SecretKey)store.getKey(ALIAS,null);
 }
 private static byte[] aad(Pairing p){return ("orbis-offline-v1|"+p.code()).getBytes(StandardCharsets.UTF_8);}
 static boolean exists(Context c){return OriginPolicy.pairing()!=null&&file(c).getBaseFile().isFile();}
 private static JSONObject clean(JSONObject row,String[] keys,int bodyMax)throws Exception{
  JSONObject out=new JSONObject();
  if(row==null)return out;
  for(String k:keys){String v=row.optString(k,"");int max=k.equals("body")?bodyMax:500;out.put(k,v.length()>max?v.substring(0,max):v);}
  return out;
 }
 static synchronized boolean save(Context c,Pairing p,String text){
  if(p==null||p!=OriginPolicy.pairing()||text==null||text.length()>LIMIT)return false;
  try{
   JSONObject in=new JSONObject(text),space=in.optJSONObject("space");if(space==null||!SessionAccess.allows(p,space.optString("id")))return false;
   String keyId=SessionAccess.fingerprint(p)+"|"+space.optString("id")+"|"+in.optLong("revision",-1);
   if(keyId.equals(last)&&in.has("revision"))return true;
   JSONObject out=new JSONObject().put("space",clean(space,new String[]{"id","name"},0)).put("syncedAt",System.currentTimeMillis());
   for(String kind:new String[]{"notes","tasks","events"}){
    JSONArray list=in.optJSONArray(kind),res=new JSONArray();if(list==null)list=new JSONArray();
    int n=Math.min("notes".equals(kind)?60:"tasks".equals(kind)?250:200,list.length());
    String[] keys="notes".equals(kind)?new String[]{"id","title","body","updatedAt"}:"tasks".equals(kind)?new String[]{"id","title","status","dueDate","startDate","dueTime","startTime","priority"}:new String[]{"id","title","start","end"};
    for(int i=0;i<n;i++){JSONObject row=list.optJSONObject(i);if(row!=null&&OriginPolicy.id(row.optString("id")))res.put(clean(row,keys,10000));}out.put(kind,res);
   }
   byte[] data=out.toString().getBytes(StandardCharsets.UTF_8);if(data.length>LIMIT)return false;
   Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.ENCRYPT_MODE,key());a.updateAAD(aad(p));byte[] encrypted=a.doFinal(data);byte[] iv=a.getIV();if(iv.length!=12||p!=OriginPolicy.pairing())return false;
   AtomicFile f=file(c);FileOutputStream stream=null;
   try{stream=f.startWrite();stream.write(iv);stream.write(encrypted);f.finishWrite(stream);last=keyId;return true;}
   catch(Exception e){if(stream!=null)f.failWrite(stream);return false;}
  }catch(Exception e){return false;}
 }
 static synchronized JSONObject load(Context c,Pairing p){
  if(p==null||p!=OriginPolicy.pairing())return null;
  try{
   byte[] bytes=file(c).readFully();if(bytes.length<28||bytes.length>LIMIT+28)return null;
   Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,bytes,0,12));a.updateAAD(aad(p));
   byte[] data=a.doFinal(bytes,12,bytes.length-12);
   if(p!=OriginPolicy.pairing())return null;return new JSONObject(new String(data,StandardCharsets.UTF_8));
  }catch(Exception e){return null;}
 }
 static synchronized void prune(Context c,SessionAccess scope){if(scope==null||scope.pairing!=OriginPolicy.pairing())return;JSONObject old=load(c,scope.pairing);if(old!=null){JSONObject sp=old.optJSONObject("space");if(sp==null||!scope.spaces.contains(sp.optString("id")))clear(c);}}
 static synchronized void clearSpace(Context c,Pairing pair,String space){JSONObject old=load(c,pair);JSONObject sp=old==null?null:old.optJSONObject("space");if(sp!=null&&space.equals(sp.optString("id")))clear(c);}
 static synchronized void clear(Context c){last="";file(c).delete();}
}
