package com.orbisdesk.workspace;
public final class MobileLayoutTest {
 static void ok(boolean b,String message){if(!b)throw new AssertionError(message);System.out.println("PASS "+message);}
 public static void main(String[] args){
  Pairing p=Pairing.parse("orbis1|https://192.168.1.2:39371|"+"a".repeat(64)+"|"+"b".repeat(40));
  Pairing q=Pairing.parse("orbis1|https://192.168.1.3:39371|"+"c".repeat(64)+"|"+"d".repeat(40));
  OriginPolicy.setPairing(p);String u=p.origin+MobileLayout.PATH;
  ok(MobileLayout.serves(u,"GET",false,p),"exact paired CSS subresource");
  ok(!MobileLayout.serves(u,"GET",true,p),"main frame refused");
  ok(!MobileLayout.serves(u,"POST",false,p),"non-GET refused");
  ok(!MobileLayout.serves(u+"?x=1","GET",false,p),"query refused");
  ok(!MobileLayout.serves(q.origin+MobileLayout.PATH,"GET",false,p),"foreign origin refused");
  ok(!MobileLayout.serves(p.origin+"/api.php","GET",false,p),"API never intercepted");
  ok(!OriginPolicy.top(u)&&!OriginPolicy.trusted(u),"CSS remains outside navigation and ordinary resource allowlist");
  ok(MobileLayout.script(p).contains(p.origin)&&MobileLayout.script(p).contains("document.getElementById")&&MobileLayout.script(p).contains("appendChild(l)"),"paired and idempotent JavaScript");
  ok(MobileLayout.drawerButtonScript(p).contains(p.origin)&&MobileLayout.drawerButtonScript(p).contains("android-drawer-close")&&MobileLayout.drawerButtonScript(p).contains("m.click()"),"paired idempotent drawer close reuses existing toggle");
  ok(MobileLayout.drawerButtonScript(null).isEmpty(),"no drawer script without pairing");
  OriginPolicy.setPairing(q);ok(!MobileLayout.serves(u,"GET",false,p),"old pairing denied after re-pair");
  OriginPolicy.setPairing(null);ok(!MobileLayout.serves(u,"GET",false,p),"revoked pairing denied");
 }
}
