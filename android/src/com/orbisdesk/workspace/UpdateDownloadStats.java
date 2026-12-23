package com.orbisdesk.workspace;
/** Actual byte counts sampled against a monotonic clock. No guessed speed. */
final class UpdateDownloadStats {
 static final class Sample {
  final long received,total; final int percent; final double kilobitsPerSecond;
  Sample(long n,long t,double speed){received=n;total=t;percent=t>0?(int)Math.min(100,Math.floor((double)n*100/t)):0;kilobitsPerSecond=speed;}
 }
 private final long total;
 private long bytes,lastBytes,lastTime;
 UpdateDownloadStats(long expected,long nowMs){if(expected<=0)throw new IllegalArgumentException("expected");total=expected;lastTime=nowMs;}
 synchronized void received(long count){if(count>=bytes)bytes=Math.min(total,count);}
 synchronized Sample sample(long nowMs){
  long elapsed=nowMs-lastTime;if(elapsed<=0)return new Sample(bytes,total,0);
  // bytes * 8 / milliseconds = decimal kilobits per second.
  double rate=(bytes-lastBytes)*8.0/elapsed;lastBytes=bytes;lastTime=nowMs;
  return new Sample(bytes,total,rate);
 }
}
