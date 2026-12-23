package com.orbisdesk.workspace;
import android.content.Context;
import android.security.keystore.*;
import android.util.AtomicFile;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.Locale;

/** Encrypted journal for remote notes. Never touches independent personal workspaces. */
final class NoteDraftStore {
 private static final String ALIAS="note-draft-journal-v1";
 private static final long TOTAL=48L*1024*1024;
 private static SecretKey key()throws Exception{
  KeyStore k=KeyStore.getInstance("AndroidKeyStore");k.load(null);if(!k.containsAlias(ALIAS)){KeyGenerator g=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");g.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());return g.generateKey();}return (SecretKey)k.getKey(ALIAS,null);
 }
 private static String hash(String s)throws Exception{byte[] bytes=MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8));StringBuilder out=new StringBuilder();for(byte b:bytes)out.append(String.format(Locale.ROOT,"%02x",b&255));return out.toString();}
 private static File root(Context c){return new File(c.getFilesDir(),"remote-note-drafts-v1");}
 private static File file(Context c,String scope,String space,String id)throws Exception{return new File(root(c),hash(scope+"\u0000"+space+"\u0000"+id)+".draft");}
 static synchronized boolean save(Context c,String scope,String space,String id,String json){
  if(!NoteDraftPayload.valid(space,id,json))return false;
  AtomicFile f=null;FileOutputStream out=null;
  try{File dir=root(c);if(!dir.isDirectory()&&!dir.mkdirs())return false;File target=file(c,scope,space,id);byte[] plain=json.getBytes(StandardCharsets.UTF_8);File[] files=dir.listFiles();long used=0;int n=0;if(files!=null)for(File x:files)if(x.isFile()&&x.getName().matches("[a-f0-9]{64}\\.draft")&&!x.equals(target)){used+=x.length();n++;}
   if(n>=128||used+plain.length+28>TOTAL)return false;
   Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.ENCRYPT_MODE,key());a.updateAAD(target.getName().getBytes(StandardCharsets.UTF_8));byte[] iv=a.getIV(),encrypted=a.doFinal(plain);if(iv.length!=12)return false;
   f=new AtomicFile(target);out=f.startWrite();out.write(iv);out.write(encrypted);f.finishWrite(out);return true;
  }catch(Exception e){if(f!=null&&out!=null)f.failWrite(out);return false;}
 }
 static synchronized String read(Context c,String scope,String space,String id){
  if(!OriginPolicy.id(space)||!OriginPolicy.id(id))return "";
  try{File target=file(c,scope,space,id);byte[] raw;try(FileInputStream in=new AtomicFile(target).openRead()){long len=in.getChannel().size();if(len<28||len>NoteDraftPayload.MAX+28)return "";ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[8192];int n;while((n=in.read(b))!=-1)out.write(b,0,n);raw=out.toByteArray();}
   Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,raw,0,12));a.updateAAD(target.getName().getBytes(StandardCharsets.UTF_8));String json=new String(a.doFinal(raw,12,raw.length-12),StandardCharsets.UTF_8);return NoteDraftPayload.valid(space,id,json)?json:"";
  }catch(Exception e){return "";}
 }
 static synchronized boolean delete(Context c,String scope,String space,String id){if(!OriginPolicy.id(space)||!OriginPolicy.id(id))return false;try{File f=file(c,scope,space,id);new AtomicFile(f).delete();return !f.exists();}catch(Exception e){return false;}}
 static synchronized void clear(Context c){File[] fs=root(c).listFiles();if(fs!=null)for(File f:fs)if(f.isFile()&&f.getName().matches("[a-f0-9]{64}\\.draft(?:[.](?:bak|new))?"))f.delete();}
}
