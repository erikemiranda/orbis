package com.orbisdesk.workspace;
import java.net.*;
import java.io.*;
import org.json.*;

/** Immutable, strictly validated public release metadata (no user/profile identity). */
final class PublicRelease {
 static final String MANIFEST_URL="https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/latest.json";
 static final String DOWNLOAD_BASE="https://github.com/erikemiranda/orbis/releases/download/v";
 static final long MAX_APK_BYTES=256L*1024*1024;
 final String versionName,file,sha256,url;final long versionCode,bytes;
 private PublicRelease(String v,long c,String file,long bytes,String hash,String url){versionName=v;versionCode=c;this.file=file;this.bytes=bytes;sha256=hash;this.url=url;}
 static long integer(JSONObject obj,String key,long min,long max)throws IOException{
  Object value=obj.opt(key);if(!(value instanceof Number))throw new IOException("Manifesto de atualização inválido.");
  Number n=(Number)value;long l=n.longValue();if(Double.isNaN(n.doubleValue())||Double.isInfinite(n.doubleValue())||n.doubleValue()!=(double)l||l<min||l>max)throw new IOException("Manifesto de atualização inválido.");return l;
 }
 static String string(JSONObject obj,String key)throws IOException{Object v=obj.opt(key);if(!(v instanceof String))throw new IOException("Manifesto de atualização inválido.");return (String)v;}
 static PublicRelease parse(String json)throws Exception{
  if(json==null||json.length()>65536)throw new IOException("Manifesto de atualização inválido.");
  JSONObject root=new JSONObject(json);if(integer(root,"schema",1,1)!=1)throw new IOException("Manifesto de atualização incompatível.");
  String version=string(root,"versionName");if(!version.matches("(?:0|[1-9][0-9]{0,3})(?:\\.(?:0|[1-9][0-9]{0,3})){2}"))throw new IOException("Versão inválida.");
  long code=integer(root,"versionCode",1,2100000000L);
  JSONObject apk=root.optJSONObject("android");if(apk==null)throw new IOException("APK de atualização não anunciado.");
  String filename=string(apk,"file"),sha=string(apk,"sha256"),url=string(apk,"url");
  long bytes=integer(apk,"bytes",1,MAX_APK_BYTES);
  if(!filename.equals("Orbis-"+version+".apk")||!sha.matches("[a-f0-9]{64}")||!url.equals(DOWNLOAD_BASE+version+"/"+filename))throw new IOException("Endereço, nome ou SHA-256 de atualização inválidos.");
  return new PublicRelease(version,code,filename,bytes,sha,url);
 }
 static int compareVersionNames(String a,String b){
  String[] aa=a.split("\\."),bb=b.split("\\.");for(int j=0;j<3;j++){int c=Integer.compare(Integer.parseInt(aa[j]),Integer.parseInt(bb[j]));if(c!=0)return c;}return 0;
 }
 /** 1 update, 0 current, -1 locally newer. Inconsistent name/code fails closed. */
 int relation(long installedCode,String installedName)throws IOException{
  int code=Long.compare(versionCode,installedCode),name=compareVersionNames(versionName,installedName);
  if(Integer.signum(code)!=Integer.signum(name))throw new IOException("Versão publicada inconsistente.");
  return code;
 }
 boolean allowsDownloadUrl(String candidate){
  if(url.equals(candidate))return true;
  if(candidate==null||candidate.length()>8192)return false;
  try{
   URI u=new URI(candidate);String host=u.getHost(),path=u.getRawPath();
   if(!"https".equals(u.getScheme())||u.getUserInfo()!=null||u.getRawFragment()!=null||(u.getPort()!=-1&&u.getPort()!=443)||path==null)return false;
   // These are the fixed GitHub release storage hosts. Never follow an arbitrary Location.
   if(!("release-assets.githubusercontent.com".equals(host)||"objects.githubusercontent.com".equals(host)||"github-releases.githubusercontent.com".equals(host)))return false;
   if(path.contains("..")||path.contains("%")||path.contains("\\"))return false;
   return path.matches("/github-production-release-asset(?:-[a-z0-9]+)?/[A-Za-z0-9_./-]+");
  }catch(Exception e){return false;}
 }
}
