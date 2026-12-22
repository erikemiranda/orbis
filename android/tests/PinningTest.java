package com.orbisdesk.workspace;
import java.nio.file.*;
import java.io.*;
import java.security.*;
import java.security.cert.*;
import java.util.*;
public final class PinningTest {
 static void test(boolean ok,String label){if(!ok)throw new AssertionError(label);System.out.println("PASS "+label);}
 static X509Certificate cert(byte[] der)throws Exception{return (X509Certificate)CertificateFactory.getInstance("X.509").generateCertificate(new ByteArrayInputStream(der));}
 static String sha(byte[] b)throws Exception{return java.util.HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(b));}
 public static void main(String[] args)throws Exception{
  byte[] der=Files.readAllBytes(Paths.get(args[0])),other=Files.readAllBytes(Paths.get(args[1]));
  Pairing p=Pairing.parse("orbis1|https://192.168.1.44:8443|"+sha(der)+"|"+"a".repeat(43));
  test(p.matchesPin(der),"exact valid DER certificate accepted");
  test(!p.matchesPin(other)&&!p.matchesPin(null),"different and missing certificates rejected");
  p.trustManager().checkServerTrusted(new X509Certificate[]{cert(der)},"ECDHE_ECDSA");System.out.println("PASS same pinned leaf trusted for native TLS");
  try{p.trustManager().checkServerTrusted(new X509Certificate[]{cert(other)},"ECDHE_ECDSA");throw new AssertionError("unexpected certificate accepted");}catch(CertificateException expected){System.out.println("PASS mismatched TLS leaf rejected");}
  try{p.trustManager().checkServerTrusted(new X509Certificate[0],"ECDHE_ECDSA");throw new AssertionError("empty chain accepted");}catch(CertificateException expected){System.out.println("PASS missing native TLS chain rejected");}
  try{p.connect("/private?token=leak");throw new AssertionError("unsupported route accepted");}catch(IOException expected){System.out.println("PASS native HTTPS only opens designated API route");}
  try{p.connect("/api.php?action=state#bad");throw new AssertionError("fragment accepted");}catch(IOException expected){System.out.println("PASS native HTTPS refuses invalid fragments");}
 }
}
