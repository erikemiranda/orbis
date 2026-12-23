package com.orbisdesk.workspace;
public class UpdateDownloadStatsTest {
 private static void check(boolean result,String name){if(!result)throw new AssertionError(name);System.out.println("PASS "+name);}
 public static void main(String[] args){
  UpdateDownloadStats stats=new UpdateDownloadStats(2000000,1000);
  check(stats.sample(1000).percent==0,"initial zero");
  stats.received(250000);UpdateDownloadStats.Sample a=stats.sample(1250);
  check(a.percent==12&&Math.abs(a.kilobitsPerSecond-8000)<.001,"actual 250KB / 250ms = 8000kbps");
  check(stats.sample(1500).kilobitsPerSecond==0,"stalled download reports zero");
  stats.received(1000000);a=stats.sample(2000);
  check(a.percent==50&&Math.abs(a.kilobitsPerSecond-12000)<.001,"actual delta, not average or guessed rate");
  stats.received(900000);check(stats.sample(2100).received==1000000,"stale lower count ignored");
  stats.received(2000000);a=stats.sample(2500);check(a.percent==100&&a.received==a.total,"exact 100% after all bytes");
  stats.received(Long.MAX_VALUE);check(stats.sample(2600).received==2000000,"clamp count to manifest bytes");
 }
}
