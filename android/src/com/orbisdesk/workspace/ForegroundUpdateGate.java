package com.orbisdesk.workspace;
/** Main-thread only. A stopped Activity invalidates old network results. */
final class ForegroundUpdateGate {
 private long epoch=0,offered=0;
 private boolean started;
 private String checkedToken="",lastStatus="";
 private boolean statusShown;
 private long lastStatusAt=Long.MIN_VALUE;
 void start(){epoch++;started=true;checkedToken="";offered=0;statusShown=false;}
 void stop(){epoch++;started=false;checkedToken="";offered=0;statusShown=false;}
 void reset(){epoch++;checkedToken="";offered=0;statusShown=false;}
 long automatic(String token){if(!started||token==null||token.isEmpty()||token.equals(checkedToken))return -1;checkedToken=token;return epoch;}
 long manual(){return started?epoch:-1;}
 boolean current(long request){return started&&request==epoch;}
 // Automatic status is non-blocking and debounced for short installer/picker returns.
 boolean status(boolean manual,long time,String key){
  if(!started)return false;
  if(manual){statusShown=true;lastStatus=key;lastStatusAt=time;return true;}
  if(statusShown)return false;
  statusShown=true;
  if(key.equals(lastStatus)&&lastStatusAt!=Long.MIN_VALUE&&time>=lastStatusAt&&time-lastStatusAt<8000)return false;
  lastStatus=key;lastStatusAt=time;return true;
 }
 boolean offer(long version,boolean manual){if(!started||version<=0||!manual&&offered==version)return false;offered=version;return true;}
}
