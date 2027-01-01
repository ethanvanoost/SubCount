package com.subcount.viewer;

import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobScheduler;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.widget.RemoteViews;
import java.util.ArrayList;
import java.util.List;

/** The Home Screen widgets. Each one is a picture drawn by Card. */
public final class Widgets {
    public static class One extends Base { }
    public static class Two extends Base { }
    public static class Four extends Base { }

    public abstract static class Base extends AppWidgetProvider {
        @Override public void onUpdate(Context c, AppWidgetManager m, int[] ids) { later(c, () -> refresh(c)); }
        @Override public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle o) { later(c, () -> draw(c, m, id)); }
        @Override public void onEnabled(Context c) { schedule(c); }
        @Override public void onDeleted(Context c, int[] ids) { for (int id : ids) Data.prefs(c).edit().remove("w" + id).apply(); }

        private void later(Context c, Runnable r) {
            BroadcastReceiver.PendingResult p = goAsync();
            new Thread(() -> { try { r.run(); } finally { p.finish(); } }).start();
        }
    }

    private static final Class<?>[] ALL = {One.class, Two.class, Four.class};

    static int size(Context c, int id) {
        android.appwidget.AppWidgetProviderInfo i = AppWidgetManager.getInstance(c).getAppWidgetInfo(id);
        String n = i == null ? "" : i.provider.getClassName();
        return n.endsWith("Two") ? 2 : n.endsWith("Four") ? 4 : 1;
    }

    static void set(Context c, int id, List<String> channels, boolean views) {
        Data.prefs(c).edit().putString("w" + id, String.join(",", channels) + (views ? "|v" : "|s")).commit();
    }

    /** Gets new numbers, then draws every widget. Not on the main thread. */
    static synchronized void refresh(Context c) {
        Data d = Data.read(c);
        List<String> ids = new ArrayList<>();
        for (Data.Channel ch : d.mine) ids.add(ch.id);
        List<Data.Channel> now = Api.channels(ids, d.key());
        Data.log(c, now);
        drawAll(c, now);
    }

    static void drawAll(Context c, List<Data.Channel> newer) {
        AppWidgetManager m = AppWidgetManager.getInstance(c);
        for (Class<?> k : ALL) for (int id : m.getAppWidgetIds(new ComponentName(c, k))) draw(c, m, id, newer);
    }

    static void draw(Context c, AppWidgetManager m, int id) { draw(c, m, id, new ArrayList<>()); }

    private static void draw(Context c, AppWidgetManager m, int id, List<Data.Channel> newer) {
        Data d = Data.read(c);
        int max = size(c, id);
        String[] saved = Data.prefs(c).getString("w" + id, "|s").split("\\|", -1);
        List<Data.Channel> list = new ArrayList<>();
        for (String s : saved[0].split(",")) {
            Data.Channel ch = d.channel(s);
            for (Data.Channel n : newer) if (n.id.equals(s)) ch = n;
            if (ch != null && list.size() < max) list.add(ch);
        }
        // Not chosen yet, or removed from the app: the first channels.
        for (Data.Channel ch : d.mine) if (list.size() < max && list.stream().noneMatch(x -> x.id.equals(ch.id)) && (list.isEmpty() || saved[0].isEmpty())) list.add(ch);

        Bundle o = m.getAppWidgetOptions(id);
        float k = c.getResources().getDisplayMetrics().density;
        int w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 160), h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 160);
        if (w <= 0) w = 160;
        if (h <= 0) h = 160;
        k = Math.min(k, 1000f / Math.max(w, h));
        String empty = d.dutch() ? "Voeg een kanaal toe\nin SubCount" : "Add a channel\nin SubCount";
        RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget);
        v.setImageViewBitmap(R.id.card, Card.widget(c, d, list, saved[1].equals("v"), Math.round(w * k), Math.round(h * k), k, empty));
        StringBuilder say = new StringBuilder("SubCount");
        List<String> ids = new ArrayList<>();
        for (Data.Channel ch : list) { ids.add(ch.id); say.append(", ").append(ch.name).append(" ").append(Data.count(saved[1].equals("v") ? (Double) ch.views : ch.subs, d.fmt(), d.dutch())); }
        v.setContentDescription(R.id.card, say);
        Intent i = new Intent(c, MainActivity.class).setAction("widget" + id).putExtra("open", ids.toArray(new String[0]));
        v.setOnClickPendingIntent(R.id.card, PendingIntent.getActivity(c, id, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        m.updateAppWidget(id, v);
    }

    /** Every 15 minutes is the most that Android allows. */
    static void schedule(Context c) {
        JobScheduler s = c.getSystemService(JobScheduler.class);
        if (s.getPendingJob(1) != null) return;
        s.schedule(new JobInfo.Builder(1, new ComponentName(c, RefreshJob.class)).setPeriodic(15 * 60 * 1000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build());
    }
}
