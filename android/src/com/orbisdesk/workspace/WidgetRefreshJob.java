package com.orbisdesk.workspace;
import android.app.job.*;
import java.util.concurrent.*;
public final class WidgetRefreshJob extends JobService {
 private final ExecutorService executor=Executors.newSingleThreadExecutor();
 private Future<?> work;
 @Override public boolean onStartJob(JobParameters p){work=executor.submit(()->{try{TaskWidget.refreshAll(getApplicationContext());}finally{if(!Thread.currentThread().isInterrupted())jobFinished(p,false);}});return true;}
 @Override public boolean onStopJob(JobParameters p){if(work!=null)work.cancel(true);return true;}
 @Override public void onDestroy(){executor.shutdownNow();super.onDestroy();}
}
