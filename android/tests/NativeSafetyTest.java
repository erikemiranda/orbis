package com.orbisdesk.workspace;
import java.io.*;
import java.util.*;
import java.security.*;
public final class NativeSafetyTest {
 static void test(boolean ok,String label){if(!ok)throw new AssertionError(label);System.out.println("PASS "+label);}
 static void rejects(byte[] src,long length,String sha,String label)throws Exception{
  try{Transfer.verifiedCopy(new ByteArrayInputStream(src),new ByteArrayOutputStream(),length,sha,null);throw new AssertionError(label);}
  catch(IOException expected){System.out.println("PASS "+label);}
 }
 static String sha(byte[] b)throws Exception{return Integrity.hex(MessageDigest.getInstance("SHA-256").digest(b));}
 public static void main(String[] args)throws Exception{
  String token="a".repeat(43), pin="f".repeat(64);
  Pairing pair=Pairing.parse("orbis1|https://192.168.1.44:8443|"+pin+"|"+token);
  OriginPolicy.setPairing(pair);
  test(OriginPolicy.top(pair.origin+"/")&&OriginPolicy.trusted(pair.origin+"/app.js?x=1#notes")&&OriginPolicy.trusted(pair.origin+"/qrcode.js"),"trusted paired HTTPS origin and app paths accepted");
  test(OriginPolicy.origin(pair.origin)&&!OriginPolicy.top(pair.origin+"/api.php")&&!OriginPolicy.trusted(pair.origin+"/private"),"origin alone never grants bridge path access");
  String[] bad={"http://192.168.1.44:8443/","https://192.168.1.45:8443/","https://192.168.1.44.example.org:8443/","https://192.168.1.44@evil.test:8443/","https://evil.test@192.168.1.44:8443/","https://192.168.1.44:8444/","https://192.168.1.44:8443/../wp-admin/","https://192.168.1.44:8443/%2e%2e/wp-admin/","https://192.168.1.44:8443/%252e%252e/","https://192.168.1.44:8443/%2f..","https://192.168.1.44:8443/%5c..","file:///sdcard/file.html","content://private/file","javascript:alert(1)","data:text/html,bad"};
  for(String u:bad)test(!OriginPolicy.trusted(u),"reject "+u);
  test(OriginPolicy.blob("blob:"+pair.origin+"/25a")&&!OriginPolicy.blob("blob:https://192.168.1.45:8443/25a"),"only paired-origin blobs");
  test(OriginPolicy.session(token)&&!OriginPolicy.session("b".repeat(43)),"native bridge can only use paired token");
  for(String host:new String[]{"example.org","127.0.0.1","172.15.1.2","172.32.1.2","192.169.1.2","169.254.1.2","192.168.01.2","192.168.1.255","192.168.1.999"})try{Pairing.parse("orbis1|https://"+host+":8443|"+pin+"|"+token);throw new AssertionError("accepted "+host);}catch(IllegalArgumentException expected){System.out.println("PASS reject pairing host "+host);}
  for(String url:new String[]{"https://192.168.1.44:8443/","https://192.168.1.44:8443/path","https://u@192.168.1.44:8443","http://192.168.1.44:8443","https://192.168.1.44:8443?x=1","https://192.168.1.44:8443#x","https://192.168.1.44","https://192.168.1.44:70000"})try{Pairing.parse("orbis1|"+url+"|"+pin+"|"+token);throw new AssertionError("accepted "+url);}catch(IllegalArgumentException expected){System.out.println("PASS reject pairing address "+url);}
  test(Pairing.parse("orbis1|https://10.2.3.4:8443|"+pin+"|"+token).host.equals("10.2.3.4")&&Pairing.parse("orbis1|https://172.31.2.3:443|"+pin+"|"+token).host.equals("172.31.2.3"),"other private IPv4 pairing ranges accepted");
  test(OriginPolicy.external("https://example.org/path")&&!OriginPolicy.external("javascript:alert(1)")&&!OriginPolicy.external("https://text@example.org/")&&!OriginPolicy.external("file:///private"),"external link whitelist is web URLs only");
  test(OriginPolicy.id("1234567890abcdef1234567890abcdef")&&OriginPolicy.id("a11b22c3-d456-7890-abcd-ef0123456789")&&!OriginPolicy.id("../../secret"),"valid scoped IDs, no path traversal");
  test(OriginPolicy.token("a".repeat(43))&&!OriginPolicy.token("a".repeat(19))&&!OriginPolicy.token("a".repeat(161))&&!OriginPolicy.token("good".repeat(10)+"\r\nAuthorization: Bearer bad"),"reject token header injection and abnormal sizes");
  test(OriginPolicy.safeName("../../foto\\nome.pdf").indexOf('/')<0&&OriginPolicy.safeName("../../foto\\nome.pdf").indexOf('\\')<0&&!OriginPolicy.safeName("../../foto\\nome.pdf").startsWith("."),"sanitize unsafe path and separators");
  test(OriginPolicy.safeName(" ").equals("arquivo")&&OriginPolicy.safeName("a".repeat(1000)+".pdf").length()<=140&&OriginPolicy.safeName("a".repeat(1000)+".pdf").endsWith(".pdf"),"safe fallback and bounded filename preserve suffix");
  test(OriginPolicy.responseName("attachment; filename=\"f.pdf\"; filename*=UTF-8''Artes%C3%A3o%20%2B%20estudo.pdf","bad").equals("Artesão + estudo.pdf"),"authoritative UTF-8 name preserves plus and accents");
  test(OriginPolicy.mime("application/pdf").equals("application/pdf")&&OriginPolicy.mime("text/plain\r\nX: y").equals("application/octet-stream"),"MIME header validation");
  byte[] b=new byte[10*1024*1024+13];new Random(721).nextBytes(b);String digest=sha(b);
  ByteArrayOutputStream out=new ByteArrayOutputStream();long[] progress={0};
  long count=Transfer.verifiedCopy(new ByteArrayInputStream(b),out,b.length,digest,(x,y)->{progress[0]=x;});
  test(count==b.length&&progress[0]==b.length&&Arrays.equals(b,out.toByteArray()),"10 MiB streamed original byte-identical and progress reaches exact size");
  rejects(Arrays.copyOf(b,b.length-1),b.length,digest,"reject truncated download");
  rejects(Arrays.copyOf(b,b.length+1),b.length,digest,"reject excessive download");
  b[17]^=0x7f;rejects(b,b.length,digest,"reject same-size wrong SHA");
  Thread.currentThread().interrupt();try{Transfer.verifiedCopy(new ByteArrayInputStream(b),new ByteArrayOutputStream(),b.length,sha(b),null);throw new AssertionError("cancel");}catch(InterruptedIOException expected){System.out.println("PASS cancelled transfer interrupted");}finally{Thread.interrupted();}
 }
}
