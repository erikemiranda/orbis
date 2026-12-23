package com.orbisdesk.workspace;
import android.content.Context;
import android.content.pm.*;
import android.os.Build;
import java.io.*;
import java.util.*;

final class Updates {
 static final long VERSION_CODE=10115;
 static final String VERSION="1.1.15";
 static final String PACKAGE="com.orbisdesk.workspace";
 static PublicRelease check()throws Exception{return PublicUpdatesHttp.check();}
 static File fetch(Context c,PublicRelease release,Integrity.Progress progress)throws Exception{
  if(release.relation(VERSION_CODE,VERSION)<=0)throw new IOException("Já está atualizado.");
  File part=new File(c.getCacheDir(),"update-download.apk"),dest=new File(c.getCacheDir(),"verified-update.apk");
  if(dest.exists()&&!dest.delete())throw new IOException("Não foi possível limpar a atualização anterior.");
  try{
   PublicUpdatesHttp.fetch(release,part,progress);verifyPackage(c,release,part);
   if(Thread.currentThread().isInterrupted())throw new InterruptedIOException("Transferência cancelada.");
   if(!part.renameTo(dest))throw new IOException("Não foi possível salvar a atualização.");return dest;
  }finally{if(part.exists())part.delete();}
 }
 static void verifyPackage(Context c,PublicRelease release,File apk)throws Exception{
  if(!apk.isFile()||apk.length()!=release.bytes)throw new IOException("APK incompleto.");
  PackageManager pm=c.getPackageManager();int flags=Build.VERSION.SDK_INT>=28?PackageManager.GET_SIGNING_CERTIFICATES:PackageManager.GET_SIGNATURES;
  PackageInfo current=pm.getPackageInfo(PACKAGE,flags),candidate=pm.getPackageArchiveInfo(apk.getAbsolutePath(),flags);
  if(candidate==null||!PACKAGE.equals(candidate.packageName)||!PACKAGE.equals(c.getPackageName())||!current.packageName.equals(candidate.packageName))throw new IOException("Pacote de atualização não corresponde ao aplicativo.");
  long installed=Build.VERSION.SDK_INT>=28?current.getLongVersionCode():current.versionCode;
  long actual=Build.VERSION.SDK_INT>=28?candidate.getLongVersionCode():candidate.versionCode;
  if(actual<=installed||actual!=release.versionCode||!release.versionName.equals(candidate.versionName)||release.relation(installed,current.versionName)<=0)throw new IOException("Versão não corresponde ao manifesto ou é antiga.");
  Signature[] a=Build.VERSION.SDK_INT>=28?(current.signingInfo==null?null:current.signingInfo.getApkContentsSigners()):current.signatures;
  Signature[] b=Build.VERSION.SDK_INT>=28?(candidate.signingInfo==null?null:candidate.signingInfo.getApkContentsSigners()):candidate.signatures;
  if(a==null||b==null||a.length==0||a.length!=b.length||!new HashSet<Signature>(Arrays.asList(a)).equals(new HashSet<Signature>(Arrays.asList(b))))throw new IOException("Assinatura da atualização não confere.");
 }
}
