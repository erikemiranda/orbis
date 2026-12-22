package com.orbisdesk.workspace;
import java.io.*;
import java.net.*;
import javax.net.ssl.HttpsURLConnection;
import java.nio.charset.StandardCharsets;

/** Public network route deliberately receives no Pairing, token, workspace ID, or profile. */
final class PublicUpdatesHttp {
 private static HttpsURLConnection open(String url,int timeout)throws Exception{
  HttpsURLConnection h=(HttpsURLConnection)new URL(url).openConnection();
  h.setInstanceFollowRedirects(false);h.setConnectTimeout(6500);h.setReadTimeout(timeout);h.setUseCaches(false);h.setRequestMethod("GET");
  h.setRequestProperty("User-Agent","Orbis-Android");h.setRequestProperty("Accept-Encoding","identity");h.setRequestProperty("Cache-Control","no-cache");return h;
 }
 static PublicRelease check()throws Exception{
  long deadline=System.nanoTime()+15000000000L;HttpsURLConnection h=open(PublicRelease.MANIFEST_URL,8000);h.setRequestProperty("Accept","application/json");
  try{
   if(h.getResponseCode()!=200)throw new IOException("Manifesto público indisponível.");
   long len=h.getContentLengthLong();if(len>65536)throw new IOException("Manifesto grande demais.");
   try(InputStream in=h.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){
    byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1){if(Thread.currentThread().isInterrupted()||System.nanoTime()>deadline)throw new InterruptedIOException("Consulta não concluída.");if(out.size()+n>65536)throw new IOException("Manifesto grande demais.");out.write(b,0,n);}
    return PublicRelease.parse(new String(out.toByteArray(),StandardCharsets.UTF_8));
   }
  }finally{h.disconnect();}
 }
 static void fetch(PublicRelease release,File part,Integrity.Progress progress)throws Exception{
  String target=release.url;long deadline=System.nanoTime()+300000000000L;
  for(int hop=0;hop<=4;hop++){
   if(Thread.currentThread().isInterrupted()||System.nanoTime()>deadline)throw new InterruptedIOException("Transferência cancelada ou expirada.");
   if(!release.allowsDownloadUrl(target))throw new IOException("Destino de atualização não autorizado.");
   HttpsURLConnection h=open(target,15000);h.setRequestProperty("Accept","application/octet-stream");
   try{
    int code=h.getResponseCode();
    if(code==301||code==302||code==303||code==307||code==308){
     String location=h.getHeaderField("Location");if(location==null||location.length()>8192)throw new IOException("Redirecionamento inválido.");
     target=new URL(new URL(target),location).toExternalForm();
     if(!release.allowsDownloadUrl(target))throw new IOException("Redirecionamento de atualização rejeitado.");
     continue;
    }
    if(code!=200)throw new IOException("APK público indisponível.");
    long n=h.getContentLengthLong();if(n>=0&&n!=release.bytes)throw new IOException("APK incompleto.");
    try(InputStream raw=h.getInputStream();InputStream in=new FilterInputStream(raw){
     private void deadlineCheck()throws InterruptedIOException{if(Thread.currentThread().isInterrupted()||System.nanoTime()>deadline)throw new InterruptedIOException("Transferência cancelada ou expirada.");}
     @Override public int read()throws IOException{deadlineCheck();int result=super.read();deadlineCheck();return result;}
     @Override public int read(byte[] b,int off,int count)throws IOException{deadlineCheck();int result=super.read(b,off,count);deadlineCheck();return result;}
    }){Integrity.copy(in,part,release.bytes,release.sha256,progress);}
    return;
   }finally{h.disconnect();}
  }
  throw new IOException("Redirecionamentos excessivos.");
 }
}
