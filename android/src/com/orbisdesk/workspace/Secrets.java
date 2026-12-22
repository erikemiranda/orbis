package com.orbisdesk.workspace;
import android.content.Context;
import android.content.SharedPreferences;
import android.security.keystore.*;
import android.util.Base64;
import java.security.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import java.nio.charset.StandardCharsets;
final class Secrets {
 private static final String ALIAS="orbis.pairing.v1";
 private static boolean loaded;
 private static SecretKey key() throws Exception {
  KeyStore k=KeyStore.getInstance("AndroidKeyStore");k.load(null);
  if(!k.containsAlias(ALIAS)){
   KeyGenerator g=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");
   g.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());
   return g.generateKey();
  }
  return (SecretKey)k.getKey(ALIAS,null);
 }
 private static SharedPreferences prefs(Context c){return c.getSharedPreferences("pairing",Context.MODE_PRIVATE);}
 static synchronized void save(Context c,Pairing p)throws Exception{
  Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.ENCRYPT_MODE,key());
  byte[] data=a.doFinal(p.code().getBytes(StandardCharsets.UTF_8));
  if(!prefs(c).edit().putString("iv",Base64.encodeToString(a.getIV(),Base64.NO_WRAP)).putString("data",Base64.encodeToString(data,Base64.NO_WRAP)).commit())throw new Exception("Não foi possível salvar a conexão");
  SessionAccess.reset(OriginPolicy.pairing());OriginPolicy.setPairing(p);loaded=true;
 }
 static synchronized Pairing pairing(Context c) {
  if(loaded)return OriginPolicy.pairing();
  try{
   String data=prefs(c).getString("data","");
   if(!data.isEmpty()){
    Cipher a=Cipher.getInstance("AES/GCM/NoPadding");a.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,Base64.decode(prefs(c).getString("iv",""),Base64.NO_WRAP)));
    OriginPolicy.setPairing(Pairing.parse(new String(a.doFinal(Base64.decode(data,Base64.NO_WRAP)),StandardCharsets.UTF_8)));
   }
  }catch(Exception e){OriginPolicy.setPairing(null);}
  loaded=true;return OriginPolicy.pairing();
 }
 static String get(Context c){Pairing p=pairing(c);return p==null?"":p.token;}
 static synchronized void clear(Context c){prefs(c).edit().clear().commit();SessionAccess.reset(OriginPolicy.pairing());OriginPolicy.setPairing(null);loaded=true;}
 static synchronized boolean revoke(Context c,Pairing pair){if(pair==null||pair!=pairing(c))return false;clear(c);return true;}
}
