package com.subcount.viewer;

import android.app.job.JobParameters;
import android.app.job.JobService;

public class RefreshJob extends JobService {
    @Override public boolean onStartJob(JobParameters p) {
        new Thread(() -> { try { Widgets.refresh(this); } finally { jobFinished(p, false); } }).start();
        return true;
    }

    @Override public boolean onStopJob(JobParameters p) { return false; }
}
