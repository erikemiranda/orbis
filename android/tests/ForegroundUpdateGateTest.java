package com.orbisdesk.workspace;
public final class ForegroundUpdateGateTest {
 static int n;
 static void expect(boolean value,String name){if(!value)throw new AssertionError(name);n++;}
 public static void main(String[] args){
  ForegroundUpdateGate g=new ForegroundUpdateGate();
  expect(g.automatic("secret")==-1,"not visible");
  g.start();expect(g.automatic("")==-1,"no session");
  long first=g.automatic("secret");expect(first>=0,"first open paired");
  expect(g.automatic("secret")==-1,"same foreground");
  expect(g.current(first),"current");
  expect(g.offer(10002,false),"offer");
  expect(!g.offer(10002,false),"dismiss suppresses duplicate");
  expect(g.offer(10002,true),"manual offer");
  expect(g.manual()==first,"manual check");
  expect(g.offer(10003,false),"later version");
  g.stop();expect(!g.current(first),"obsolete result ignored");expect(g.automatic("secret")==-1,"background");
  g.start();long next=g.automatic("secret");expect(next!=first&&next>=0,"reopen immediately");expect(g.offer(10002,false),"offer again next open");
  expect(g.automatic("secret")==-1,"reopen duplicate suppressed");
  g.reset();expect(!g.current(next),"logout invalidates result");expect(g.automatic("new")>=0,"pairing");
  expect(g.status(false,100,"latest"),"latest status on open");
  expect(!g.status(false,120,"latest"),"one status per foreground");
  g.stop();g.start();
  expect(!g.status(false,1000,"latest"),"short-return debounce");
  expect(g.status(true,1001,"latest"),"manual always reports status");
  g.stop();g.start();
  expect(g.status(false,1100,"unknown"),"changed result reported");
  g.stop();g.start();
  expect(g.status(false,10000,"unknown"),"long-return status");
  g.stop();expect(!g.status(false,20000,"latest"),"no background status");
  System.out.println(n+" foreground update scenarios passed");
 }
}
