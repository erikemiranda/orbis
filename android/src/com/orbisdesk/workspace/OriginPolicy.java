package com.orbisdesk.workspace;
import java.net.URI;
import java.util.Locale;
final class OriginPolicy {
 static volatile Pairing paired;
 static Pairing pairing(){return paired;}
 static void setPairing(Pairing p){paired=p;}
 static String base(){Pairing p=paired;return p==null?"":p.origin+"/";}
 static boolean origin(String url){Pairing p=paired;return p!=null&&p.matchesOrigin(url);}
 static boolean top(String url){
  if(!origin(url))return false;
  try{String raw=new URI(url).getRawPath();return "/".equals(raw)||"/index.html".equals(raw);}
  catch(Exception e){return false;}
 }
 static boolean trusted(String url){
  if(!origin(url))return false;
  try{
   String raw=new URI(url).getRawPath();
   if(raw==null)return false;
   return "/".equals(raw)||raw.matches("/(?:index\\.html|api\\.php|app\\.js|sha256\\.js|qrcode\\.js|style\\.css|pdf\\.min\\.mjs|pdf\\.worker\\.min\\.mjs|monogram\\.svg|monogram\\.png|JetBrainsMono-Regular\\.woff2|favicon\\.ico)");
  }catch(Exception e){return false;}
 }
 static boolean blob(String url){String b=base();return !b.isEmpty()&&url.startsWith("blob:"+b);}
 static boolean session(String token){Pairing p=paired;return p!=null&&p.token.equals(token);}
 static boolean external(String url){
  try{URI u=new URI(url);String s=u.getScheme();return u.getHost()!=null&&u.getUserInfo()==null&&("https".equalsIgnoreCase(s)||"http".equalsIgnoreCase(s));}catch(Exception e){return false;}
 }
 static boolean id(String id){return id!=null&&id.matches("(?i)(?:[a-f0-9]{32}|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})");}
 static boolean token(String token){return Pairing.validToken(token);}
 static String safeName(String filename){
  if(filename==null)return "arquivo";
  String s=filename.replaceAll("[\\p{Cntrl}\\p{Cf}]", "").replace('/','_').replace('\\','_').replace(':','_').trim();
  while(s.startsWith("."))s=s.substring(1);
  while(s.endsWith(".")||s.endsWith(" "))s=s.substring(0,s.length()-1);
  if(s.isEmpty())s="arquivo";
  if(s.length()>140){int dot=s.lastIndexOf('.');String suffix=dot>0&&s.length()-dot<20?s.substring(dot):"";s=s.substring(0,Math.min(140-suffix.length(),s.length()))+suffix;}
  return s;
 }
 static String responseName(String header,String fallback){
  // RFC 5987 filename*=UTF-8''... is authoritative. '+' is not form-space in this field.
  if(header!=null){
   java.util.regex.Matcher m=java.util.regex.Pattern.compile("(?i)(?:^|;\\s*)filename\\*=UTF-8''([^;]+)").matcher(header);
   if(m.find())try{return safeName(java.net.URLDecoder.decode(m.group(1).trim().replace("+","%2B"),"UTF-8"));}catch(Exception ignored){}
  }
  return safeName(fallback);
 }
 static String mime(String mime){
  if(mime==null)return "application/octet-stream";
  String m=mime.toLowerCase(Locale.ROOT);
  if(!m.matches("[a-z0-9!#$&^_.+-]+/[a-z0-9!#$&^_.+-]+"))return "application/octet-stream";
  return m;
 }
}
