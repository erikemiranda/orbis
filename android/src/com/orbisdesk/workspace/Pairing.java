package com.orbisdesk.workspace;
import java.net.*;
import java.security.*;
import java.security.cert.*;
import java.util.Locale;
import javax.net.ssl.*;

/** A desktop address, leaf certificate fingerprint, and access token supplied together by user. */
final class Pairing {
 final String host,origin,pin,token;
 final int port;
 private Pairing(String host,int port,String pin,String token){
  this.host=host;this.port=port;this.origin="https://"+host+":"+port;this.pin=pin;this.token=token;
 }
 static Pairing parse(String code){
  if(code==null||code.length()>512)throw new IllegalArgumentException("Código inválido.");
  String[] s=code.trim().split("\\|",-1);
  if(s.length!=4||!"orbis1".equals(s[0])||!s[2].matches("[a-f0-9]{64}")||!validToken(s[3]))throw new IllegalArgumentException("Cole o código completo gerado pelo Orbis no computador.");
  try{
   URI u=new URI(s[1]);
   if(!"https".equals(u.getScheme())||!privateHost(u.getHost())||u.getPort()<1||u.getPort()>65535||u.getUserInfo()!=null||u.getRawQuery()!=null||u.getRawFragment()!=null||u.getRawPath()==null||!u.getRawPath().isEmpty())throw new IllegalArgumentException();
   Pairing p=new Pairing(u.getHost(),u.getPort(),s[2],s[3]);
   if(!p.origin.equals(s[1]))throw new IllegalArgumentException();
   return p;
  }catch(Exception e){throw new IllegalArgumentException("O endereço deve ser HTTPS de uma rede local (10.x, 172.16–31.x ou 192.168.x).");}
 }
 String code(){return "orbis1|"+origin+"|"+pin+"|"+token;}
 static boolean validToken(String token){return token!=null&&token.matches("[A-Za-z0-9_-]{32,160}");}
 static boolean privateHost(String str){
  if(str==null||!str.matches("(?:0|[1-9][0-9]{0,2})(?:\\.(?:0|[1-9][0-9]{0,2})){3}"))return false;
  String[] q=str.split("\\.");int[] n=new int[4];
  for(int j=0;j<4;j++){n[j]=Integer.parseInt(q[j]);if(n[j]>255)return false;}
  return (n[0]==10||n[0]==172&&n[1]>=16&&n[1]<=31||n[0]==192&&n[1]==168)&&n[3]!=0&&n[3]!=255;
 }
 boolean matchesOrigin(String url){
  try{URI u=new URI(url);return "https".equalsIgnoreCase(u.getScheme())&&host.equals(u.getHost())&&u.getPort()==port&&u.getUserInfo()==null;}
  catch(Exception e){return false;}
 }
 boolean matchesPin(byte[] der){
  if(der==null||der.length==0||der.length>65536)return false;
  try{
   byte[] h=MessageDigest.getInstance("SHA-256").digest(der);
   byte[] expected=new byte[32];for(int i=0;i<expected.length;i++)expected[i]=(byte)Integer.parseInt(pin.substring(2*i,2*i+2),16);
   if(!MessageDigest.isEqual(expected,h))return false;
   X509Certificate cert=(X509Certificate)CertificateFactory.getInstance("X.509").generateCertificate(new java.io.ByteArrayInputStream(der));
   cert.checkValidity();return true;
  }catch(Exception e){return false;}
 }
 X509TrustManager trustManager(){
  return new X509TrustManager(){
   @Override public void checkClientTrusted(X509Certificate[] c,String t)throws CertificateException{throw new CertificateException("Cliente não autorizado.");}
   @Override public void checkServerTrusted(X509Certificate[] c,String t)throws CertificateException{
    if(c==null||c.length==0||!matchesPin(c[0].getEncoded()))throw new CertificateException("Certificado do computador não confere.");
   }
   @Override public X509Certificate[] getAcceptedIssuers(){return new X509Certificate[0];}
  };
 }
 HttpsURLConnection connect(String relative)throws Exception{
  if(relative==null||!relative.matches("/api\\.php\\?[^#\\r\\n]+"))throw new X509CertificateException("Rota não autorizada.");
  HttpsURLConnection h=(HttpsURLConnection)new URL(origin+relative).openConnection(Proxy.NO_PROXY);
  SSLContext ssl=SSLContext.getInstance("TLS");ssl.init(null,new TrustManager[]{trustManager()},new SecureRandom());
  h.setSSLSocketFactory(ssl.getSocketFactory());
  // The exact private IP and leaf pin identify the chosen desktop, even if its IP SAN changed.
  h.setHostnameVerifier((name,session)->{if(!host.equals(name))return false;try{java.security.cert.Certificate[] peer=session.getPeerCertificates();return peer.length>0&&matchesPin(peer[0].getEncoded());}catch(Exception e){return false;}});
  h.setInstanceFollowRedirects(false);return h;
 }
 private static final class X509CertificateException extends java.io.IOException{X509CertificateException(String msg){super(msg);}}
}
