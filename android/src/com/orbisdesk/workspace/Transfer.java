package com.orbisdesk.workspace;
import java.io.*;
import java.security.MessageDigest;
final class Transfer {
 interface Progress {void set(long completed,long total);}
 static long verifiedCopy(InputStream source,OutputStream target,long bytes,String sha,Progress p)throws Exception{
  if(source==null||target==null||bytes<0||sha==null||!sha.matches("(?i)[0-9a-f]{64}"))throw new IOException("Dados de integridade inválidos");
  MessageDigest digest=MessageDigest.getInstance("SHA-256");long count=0;
  byte[] buf=new byte[131072];int n;
  while((n=source.read(buf))!=-1){
   if(Thread.currentThread().isInterrupted())throw new InterruptedIOException("Transferência cancelada");
   if(n==0)continue;if(n>bytes-count)throw new IOException("Arquivo excede o tamanho informado");
   target.write(buf,0,n);digest.update(buf,0,n);count+=n;if(p!=null)p.set(count,bytes);
  }
  target.flush();
  if(count!=bytes)throw new IOException("Transferência incompleta");
  if(!Integrity.hex(digest.digest()).equalsIgnoreCase(sha))throw new IOException("A cópia não confere com o original");
  return count;
 }
}
