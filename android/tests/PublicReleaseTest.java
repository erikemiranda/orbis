package com.orbisdesk.workspace;
import org.json.*;
import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.*;

public final class PublicReleaseTest {
 static int pass;
 static void ok(boolean result,String label){if(!result)throw new AssertionError(label);pass++;System.out.println("PASS "+label);}
 static JSONObject example(String version,long code,byte[] apk)throws Exception{
  String filename="Orbis-"+version+".apk";
  String sha=Integrity.hex(MessageDigest.getInstance("SHA-256").digest(apk));
  return new JSONObject().put("schema",1).put("versionName",version).put("versionCode",code).put("android",new JSONObject().put("file",filename).put("bytes",apk.length).put("sha256",sha).put("url",PublicRelease.DOWNLOAD_BASE+version+"/"+filename)).put("windows",new JSONObject());
 }
 static void reject(JSONObject json,String message){try{PublicRelease.parse(json.toString());throw new AssertionError(message);}catch(Exception e){ok(true,message);}}
 public static void main(String[] args)throws Exception{
  byte[] bytes=new byte[1024*1024];new Random(1221).nextBytes(bytes);
  JSONObject good=example("1.1.2",10102,bytes);PublicRelease release=PublicRelease.parse(good.toString());
  ok(release.versionCode==10102&&release.versionName.equals("1.1.2")&&release.bytes==bytes.length,"valid public release schema");
  ok(release.relation(10101,"1.1.1")==1,"new version offered before download");
  ok(PublicRelease.parse(example("1.1.1",10101,bytes).toString()).relation(10101,"1.1.1")==0,"current version not offered");
  ok(PublicRelease.parse(example("1.1.0",10100,bytes).toString()).relation(10101,"1.1.1")==-1,"older manifest never downgrades");
  try{PublicRelease.parse(example("1.1.0",10102,bytes).toString()).relation(10101,"1.1.1");throw new AssertionError("inconsistent version accepted");}catch(IOException expected){ok(true,"marketing version downgrade is rejected despite larger version code");}
  JSONObject wrong=new JSONObject(good.toString());wrong.put("schema",2);reject(wrong,"unknown schema rejected");
  wrong=new JSONObject(good.toString());wrong.put("versionCode","10102");reject(wrong,"string version code rejected");
  wrong=new JSONObject(good.toString());wrong.put("versionName","1.1.2/..");reject(wrong,"unsafe version name rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("file","browser.apk");reject(wrong,"different release filename rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("sha256","f".repeat(63));reject(wrong,"wrong hash length rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("sha256","F".repeat(64));reject(wrong,"uppercase/noncanonical hash rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("bytes",0);reject(wrong,"zero-byte APK rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("bytes",PublicRelease.MAX_APK_BYTES+1);reject(wrong,"oversized APK rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("url","https://example.org/Orbis-1.1.2.apk");reject(wrong,"arbitrary release URL rejected");
  wrong=new JSONObject(good.toString());wrong.getJSONObject("android").put("url",release.url+"?token=x");reject(wrong,"query injection in canonical release URL rejected");
  ok(release.allowsDownloadUrl(release.url),"exact official release URL accepted");
  for(String h:List.of("release-assets.githubusercontent.com","objects.githubusercontent.com","github-releases.githubusercontent.com")){
   ok(release.allowsDownloadUrl("https://"+h+"/github-production-release-asset-2e65be/1234/9d3-c3?sp=r&sig=example%2F%3D"),"GitHub asset redirect accepted: "+h);
  }
  String[] invalid={"http://release-assets.githubusercontent.com/github-production-release-asset/1234/x","https://release-assets.githubusercontent.com.evil.example/github-production-release-asset/1234/x","https://evil.example@release-assets.githubusercontent.com/github-production-release-asset/1234/x","https://release-assets.githubusercontent.com:8443/github-production-release-asset/1234/x","https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/latest.json","https://github.com/another/repo/releases/download/v1.1.2/Orbis-1.1.2.apk","https://release-assets.githubusercontent.com/private/abc","https://release-assets.githubusercontent.com/github-production-release-asset/../secret","https://release-assets.githubusercontent.com/github-production-release-asset/%2e%2e/secret","https://release-assets.githubusercontent.com/github-production-release-asset/1234/x#secret"};
  for(String url:invalid)ok(!release.allowsDownloadUrl(url),"unsafe redirect rejected: "+url);
  Path tmp=Files.createTempFile("orbis-release-test",".apk");try{
   Integrity.Copy c=Integrity.copy(new ByteArrayInputStream(bytes),tmp.toFile(),release.bytes,release.sha256,null);
   ok(c.bytes==bytes.length&&Arrays.equals(bytes,Files.readAllBytes(tmp)),"streamed APK exact size/hash");
   byte[] corrupt=bytes.clone();corrupt[45]^=1;
   try{Integrity.copy(new ByteArrayInputStream(corrupt),tmp.toFile(),release.bytes,release.sha256,null);throw new AssertionError("wrong bytes accepted");}catch(IOException expected){ok(true,"same-length corrupted APK rejected");}
   try{Integrity.copy(new ByteArrayInputStream(Arrays.copyOf(bytes,bytes.length-1)),tmp.toFile(),release.bytes,release.sha256,null);throw new AssertionError("truncated bytes accepted");}catch(IOException expected){ok(true,"truncated APK rejected");}
  }finally{Files.deleteIfExists(tmp);}
  ForegroundUpdateGate gate=new ForegroundUpdateGate();gate.start();long first=gate.automatic("public-orbis-release");
  ok(first>=0&&gate.automatic("public-orbis-release")==-1,"automatic check without paired token and one attempt per foreground");
  ok(gate.status(false,1000,"unknown"),"offline status can be shown without blocking app");gate.stop();
  ok(!gate.current(first),"stale network result from stopped activity ignored");gate.start();
  ok(gate.automatic("public-orbis-release")>=0,"fresh public check at next open");
  ok(gate.offer(10102,false)&&!gate.offer(10102,false),"duplicate automatic update prompt suppressed");
  ok(gate.offer(10102,true),"explicit manual retry can offer again");
  System.out.println(pass+" public update tests passed");
 }
}
