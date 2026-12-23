package com.orbisdesk.workspace;
import android.content.Context;
import android.security.keystore.*;
import android.util.AtomicFile;
import java.io.*;
import java.security.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import java.nio.charset.StandardCharsets;
import org.json.*;

/** Private device data: separate from remote-pair cache and browser storage. */
final class PersonalStore {
 private static final String ALIAS="orbis.personal.v1";
 static final int MAX=12*1024*1024;
 private static SecretKey key()throws Exception{
  KeyStore k=KeyStore.getInstance("AndroidKeyStore");k.load(null);
  if(!k.containsAlias(ALIAS)){KeyGenerator g=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");g.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());return g.generateKey();}
  return (SecretKey)k.getKey(ALIAS,null);
 }
 private static AtomicFile file(Context c){return new AtomicFile(new File(c.getFilesDir(),"personal-orbis-v1.enc"));}
 static synchronized PersonalModel load(Context c)throws Exception{
  AtomicFile f=file(c);byte[] buf;try(FileInputStream in=f.openRead()){if(in.getChannel().size()>MAX+128)throw new IOException("Arquivo pessoal excede o limite.");ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[8192];int n;while((n=in.read(b))!=-1)out.write(b,0,n);buf=out.toByteArray();}catch(FileNotFoundException e){if(f.getBaseFile().exists())throw e;return new PersonalModel(null);}
  if(buf.length<29||buf[0]!=1)throw new IOException("Arquivo pessoal inválido.");
  Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,buf,1,12));
  return new PersonalModel(new JSONObject(new String(a.doFinal(buf,13,buf.length-13),StandardCharsets.UTF_8)));
 }
 static synchronized void save(Context c,PersonalModel model)throws Exception{
  byte[] plain=model.db.toString().getBytes(StandardCharsets.UTF_8);if(plain.length>MAX)throw new IOException("Limite local atingido. Nenhum dado existente foi apagado.");
  Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.ENCRYPT_MODE,key());byte[] iv=a.getIV();if(iv.length!=12)throw new IOException("IV inválido.");
  byte[] encrypted=a.doFinal(plain);AtomicFile f=file(c);FileOutputStream out=null;
  try{out=f.startWrite();out.write(1);out.write(iv);out.write(encrypted);f.finishWrite(out);}catch(Exception e){if(out!=null)f.failWrite(out);throw e;}
 }
}
