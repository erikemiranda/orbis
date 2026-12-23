package com.orbisdesk.workspace;
import android.content.Context;
import android.security.keystore.*;
import android.util.AtomicFile;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import org.json.*;

/** Device-only storage. Different key and directory from shared workspace and its journals.
 * Catalog updates are compare-and-set and atomic; each immutable-sized file part is authenticated with its ID/index. */
final class LocalWorkspaceStore {
 static final int CHUNK=256*1024, MAX_CATALOG=24*1024*1024, MAX_CHUNKS=400;
 static final String ALIAS="orbis.local.full.v1";
 private final Context context;
 private static long revision=Long.MIN_VALUE;
 LocalWorkspaceStore(Context c){context=c;}
 static boolean validId(String s){return s!=null&&s.matches("[A-Za-z0-9_-]{16,80}");}
 private static SecretKey key()throws Exception{
  KeyStore k=KeyStore.getInstance("AndroidKeyStore");k.load(null);
  if(!k.containsAlias(ALIAS)){KeyGenerator g=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");g.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());return g.generateKey();}
  return (SecretKey)k.getKey(ALIAS,null);
 }
 private File root()throws IOException{File dir=new File(context.getFilesDir(),"local-workspace-v1");if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Armazenamento local indisponível.");return dir;}
 private AtomicFile catalog()throws IOException{return new AtomicFile(new File(root(),"catalog.enc"));}
 private File chunkDirectory(String id,boolean create)throws IOException{
  if(!validId(id))throw new IOException("ID inválido.");File parent=new File(root(),"parts"),dir=new File(parent,id);
  if(create&&!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Armazenamento local indisponível.");return dir;
 }
 private AtomicFile chunk(String id,int index,boolean create)throws IOException{if(index<0||index>=MAX_CHUNKS)throw new IOException("Parte inválida.");return new AtomicFile(new File(chunkDirectory(id,create),index+".enc"));}
 private static byte[] read(AtomicFile file,int max,String aad)throws Exception{
  byte[] all;try(FileInputStream in=file.openRead()){
   if(in.getChannel().size()>max+29)throw new IOException("Limite do arquivo.");
   ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[8192];int n;while((n=in.read(b))!=-1){out.write(b,0,n);if(out.size()>max+29)throw new IOException("Limite do arquivo.");}all=out.toByteArray();
  }
  if(all.length<29||all[0]!=1)throw new IOException("Formato inválido.");
  Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,all,1,12));cipher.updateAAD(aad.getBytes(StandardCharsets.UTF_8));return cipher.doFinal(all,13,all.length-13);
 }
 private static void write(AtomicFile file,byte[] bytes,int max,String aad)throws Exception{
  if(bytes.length>max)throw new IOException("Limite local atingido. Nenhum dado existente foi apagado.");
  Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.ENCRYPT_MODE,key());cipher.updateAAD(aad.getBytes(StandardCharsets.UTF_8));byte[] iv=cipher.getIV();if(iv.length!=12)throw new IOException("IV inválido.");byte[] encrypted=cipher.doFinal(bytes);
  FileOutputStream out=null;try{out=file.startWrite();out.write(1);out.write(iv);out.write(encrypted);file.finishWrite(out);}catch(Exception e){if(out!=null)file.failWrite(out);throw e;}
 }
 String readCatalog()throws Exception{synchronized(LocalWorkspaceStore.class){
  AtomicFile f=catalog();try{
   byte[] raw=read(f,MAX_CATALOG,"catalog-v1");String json=new String(raw,StandardCharsets.UTF_8);JSONObject catalog=new JSONObject(json);validate(catalog);revision=catalog.getLong("revision");return json;
  }catch(FileNotFoundException e){if(f.getBaseFile().exists()||new File(f.getBaseFile()+".bak").exists())throw e;revision=-1;return "";}
 }}
 private static void validate(JSONObject value)throws JSONException{
  if(value.optInt("schema")!=1||value.optLong("revision",-1)<0||value.optJSONObject("profile")==null||value.optJSONObject("states")==null||value.optJSONObject("drafts")==null||value.optJSONObject("preferences")==null||value.optJSONObject("uploads")==null)throw new JSONException("Catálogo local inválido.");
 }
 boolean commit(long expected,String json)throws Exception{synchronized(LocalWorkspaceStore.class){
  if(revision==Long.MIN_VALUE)readCatalog();
  if(expected!=revision||json==null||json.length()>MAX_CATALOG)return false;
  JSONObject next=new JSONObject(json);validate(next);if(next.getLong("revision")!=expected+1)return false;
  write(catalog(),json.getBytes(StandardCharsets.UTF_8),MAX_CATALOG,"catalog-v1");revision=next.getLong("revision");return true;
 }}
 synchronized void writeChunk(String id,int index,byte[] bytes)throws Exception{if(bytes.length>CHUNK)throw new IOException("Parte excede o limite.");write(chunk(id,index,true),bytes,CHUNK,"part-v1:"+id+":"+index);}
 synchronized byte[] readChunk(String id,int index)throws Exception{return read(chunk(id,index,false),CHUNK,"part-v1:"+id+":"+index);}
 synchronized void deleteChunks(String id)throws Exception{File dir=chunkDirectory(id,false),files[]=dir.listFiles();if(files!=null)for(File f:files)if(f.isFile()&&f.getName().matches("[0-9]{1,3}\\.enc(?:\\.bak|\\.new)?"))f.delete();dir.delete();}
 synchronized long freeBytes()throws IOException{return root().getUsableSpace();}
}
