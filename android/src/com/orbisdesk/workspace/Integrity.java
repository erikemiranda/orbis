package com.orbisdesk.workspace;

import java.io.*;
import java.security.MessageDigest;
import java.util.Locale;

/** Streaming, lossless copying and verification. No audio decoding or resampling. */
final class Integrity {
 interface Progress { void set(long count,long total); }
 static final class Copy {
  final long bytes;final String sha256;
  Copy(long n,String hash){bytes=n;sha256=hash;}
 }
 static String hex(byte[] b){StringBuilder s=new StringBuilder(b.length*2);for(byte x:b)s.append(String.format(Locale.ROOT,"%02x",x&255));return s.toString();}
 static String digest(File f)throws Exception {
  MessageDigest d=MessageDigest.getInstance("SHA-256");
  try(InputStream in=new FileInputStream(f)){byte[] buf=new byte[131072];int n;while((n=in.read(buf))!=-1)if(n>0)d.update(buf,0,n);}
  return hex(d.digest());
 }
 static Copy copy(InputStream in,File destination,long expectedBytes,String expectedSha,Progress p)throws Exception{
  if(in==null)throw new IOException("Não foi possível abrir o arquivo");
  if(expectedSha!=null&&!expectedSha.matches("[a-fA-F0-9]{64}"))throw new IOException("SHA-256 inválido");
  MessageDigest digest=MessageDigest.getInstance("SHA-256");long nbytes=0;
  try(FileOutputStream out=new FileOutputStream(destination)){
   byte[] buf=new byte[131072];int n;while((n=in.read(buf))!=-1){
    if(Thread.currentThread().isInterrupted())throw new InterruptedIOException("Transferência cancelada");if(n==0)continue;nbytes+=n;if(expectedBytes>0&&nbytes>expectedBytes)throw new IOException("Arquivo excedeu o tamanho esperado");
    out.write(buf,0,n);digest.update(buf,0,n);if(p!=null)p.set(nbytes,expectedBytes);
   }
   out.getFD().sync();
  }
  String sha=hex(digest.digest());
  if(nbytes<=0||(expectedBytes>0&&nbytes!=expectedBytes))throw new IOException("Arquivo incompleto");
  if(expectedSha!=null&&!sha.equalsIgnoreCase(expectedSha))throw new IOException("A cópia não confere com os bytes do original");
  return new Copy(nbytes,sha);
 }
}
