package com.orbisdesk.workspace;
import java.net.URI;
import java.util.Locale;
/** Isolated quick browser: public HTTPS URLs only, no workspace/local hosts. */
final class QuickBrowserPolicy {
 static String normalize(String value){
  if(value==null)return null;String raw=value.trim();if(raw.isEmpty()||raw.length()>2048||raw.matches(".*\\s.*"))return null;
  if(!raw.contains("://"))raw="https://"+raw;
  try{
   URI u=new URI(raw);if(!"https".equalsIgnoreCase(u.getScheme())||u.getUserInfo()!=null||u.getHost()==null||u.getPort()!=-1&&u.getPort()!=443)return null;
   String host=u.getHost().toLowerCase(Locale.ROOT);if(host.endsWith("."))host=host.substring(0,host.length()-1);
   if(host.indexOf(':')>=0||!host.contains(".")||host.equals("localhost")||host.endsWith(".local")||host.endsWith(".lan")||host.endsWith(".internal")||host.endsWith(".localhost"))return null;
   if(host.matches("[0-9.]+")){
    String[] q=host.split("\\.");if(q.length!=4)return null;int[] n=new int[4];for(int i=0;i<4;i++){n[i]=Integer.parseInt(q[i]);if(n[i]<0||n[i]>255||!Integer.toString(n[i]).equals(q[i]))return null;}
    if(n[0]==0||n[0]==10||n[0]==127||n[0]>=224||n[0]==169&&n[1]==254||n[0]==172&&n[1]>=16&&n[1]<=31||n[0]==192&&n[1]==168||n[0]==100&&n[1]>=64&&n[1]<=127||n[0]==198&&(n[1]==18||n[1]==19))return null;
   }else if(!host.matches("[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?")||host.contains(".."))return null;
   return u.toASCIIString();
  }catch(Exception e){return null;}
 }
 static boolean allowed(String url){return url!=null&&url.toLowerCase(Locale.ROOT).startsWith("https://")&&normalize(url)!=null;}
}
