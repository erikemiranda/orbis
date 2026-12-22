package com.orbisdesk.workspace;
import java.util.*;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;

/** Last successful authorization manifest, tied to the exact in-memory pair. */
final class SessionAccess {
 final Pairing pairing;final String role;final Set<String> spaces;
 private static volatile SessionAccess current;
 private SessionAccess(Pairing pair,String role,Set<String> spaces){pairing=pair;this.role=role;this.spaces=Collections.unmodifiableSet(spaces);}
 static SessionAccess create(Pairing pair,String role,List<String> spaces){
  if(pair==null||!Arrays.asList("owner","read","write").contains(role)||spaces==null||spaces.size()>128)throw new IllegalArgumentException("Manifesto de acesso inválido.");
  LinkedHashSet<String> checked=new LinkedHashSet<>();
  for(String id:spaces)if(!OriginPolicy.id(id)||!checked.add(id))throw new IllegalArgumentException("Escopo de trabalho inválido.");
  if(!"owner".equals(role)&&checked.size()!=1)throw new IllegalArgumentException("Convite de equipe sem escopo autorizado.");
  return new SessionAccess(pair,role,checked);
 }
 static synchronized boolean install(SessionAccess access){if(access==null||access.pairing!=OriginPolicy.pairing())return false;current=access;return true;}
 static synchronized void reset(Pairing pair){if(current!=null&&current.pairing==pair)current=null;}
 static SessionAccess get(Pairing pair){SessionAccess a=current;return a!=null&&a.pairing==pair&&pair==OriginPolicy.pairing()?a:null;}
 static boolean allows(Pairing pair,String space){SessionAccess a=get(pair);return a!=null&&a.spaces.contains(space);}
 static boolean canWrite(Pairing pair){SessionAccess a=get(pair);return a!=null&&("owner".equals(a.role)||"write".equals(a.role));}
 static String fingerprint(Pairing pair){
  if(pair==null)return "";
  try{byte[] b=MessageDigest.getInstance("SHA-256").digest(pair.code().getBytes(StandardCharsets.UTF_8));StringBuilder s=new StringBuilder();for(byte x:b)s.append(String.format(Locale.ROOT,"%02x",x&255));return s.toString();}
  catch(Exception e){return "";}
 }
}
