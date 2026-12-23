package com.orbisdesk.workspace;
class QuickBrowserPolicyTest {
 public static void main(String[] args){
  String[] allowed={"https://example.com","https://example.com/notes?q=1","https://8.8.8.8"};
  for(String u:allowed)if(!QuickBrowserPolicy.allowed(u))throw new AssertionError("public HTTPS refused "+u);
  for(String u:new String[]{"http://example.com","https://localhost","https://127.0.0.1","https://192.168.1.4","https://10.1.1.1","https://172.16.1.4","https://[::1]","https://attacker@public.com","https://public.com:444","https://app.local","file:///data/private","javascript:alert(1)","https://192.168.001.1"})if(QuickBrowserPolicy.allowed(u))throw new AssertionError("unsafe URL accepted "+u);
  if(!"https://example.com".equals(QuickBrowserPolicy.normalize("example.com")))throw new AssertionError("bare host");
  System.out.println("PASS public HTTPS browser policy and private/credential URL denial");
 }
}
