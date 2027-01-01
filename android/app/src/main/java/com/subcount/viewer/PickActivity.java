package com.subcount.viewer;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.List;

/** Chooses which channels a widget shows. */
public class PickActivity extends Activity {
    private int id;
    private int max;
    private boolean views;
    private final List<String> chosen = new ArrayList<>();
    private Data data;
    private float u;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        id = getIntent().getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0);
        setResult(RESULT_CANCELED, new Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id));
        if (id == 0) { finish(); return; }
        u = getResources().getDisplayMetrics().density;
        data = Data.read(this);
        max = Widgets.size(this, id);
        String[] saved = Data.prefs(this).getString("w" + id, "|s").split("\\|", -1);
        views = saved[1].equals("v");
        for (String s : saved[0].split(",")) if (data.channel(s) != null) chosen.add(s);
        for (Data.Channel c : data.mine) if (saved[0].isEmpty() && chosen.size() < max) chosen.add(c.id);
        draw();
    }

    private String t(String en, String nl) { return data.dutch() ? nl : en; }

    private TextView text(String s, float size, int color, boolean bold) {
        TextView v = new TextView(this);
        v.setText(s);
        v.setTextSize(size);
        v.setTextColor(color);
        if (bold) v.setTypeface(android.graphics.Typeface.create("sans-serif-medium", 0));
        return v;
    }

    private TextView button(String s, boolean on, View.OnClickListener l) {
        TextView v = text(s, 17, on ? Color.BLACK : Color.WHITE, true);
        GradientDrawable g = new GradientDrawable();
        g.setColor(on ? Color.WHITE : 0xff242428);
        g.setCornerRadius(22 * u);
        v.setBackground(g);
        v.setPadding((int) (20 * u), (int) (15 * u), (int) (20 * u), (int) (15 * u));
        v.setOnClickListener(l);
        v.setSelected(on);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = (int) (9 * u);
        v.setLayoutParams(p);
        return v;
    }

    private void draw() {
        LinearLayout all = new LinearLayout(this);
        all.setOrientation(LinearLayout.VERTICAL);
        int pad = (int) (20 * u);
        all.setPadding(pad, pad, pad, pad);
        if (data.mine.isEmpty()) {
            all.addView(text(t("Add a channel in SubCount first.", "Voeg eerst een kanaal toe in SubCount."), 22, Color.WHITE, true));
            all.addView(button(t("Open SubCount", "Open SubCount"), true, v -> { startActivity(new Intent(this, MainActivity.class)); finish(); }));
        } else {
            all.addView(text(max == 1 ? t("Choose a channel", "Kies een kanaal") : t("Choose up to ", "Kies maximaal ") + max + t(" channels", " kanalen"), 26, Color.WHITE, true));
            for (Data.Channel c : data.mine) all.addView(button(c.name, chosen.contains(c.id), v -> {
                if (!chosen.remove(c.id)) { chosen.add(c.id); if (chosen.size() > max) chosen.remove(0); }
                draw();
            }));
            TextView h = text(t("Show", "Toon"), 20, Color.WHITE, true);
            h.setPadding(0, (int) (26 * u), 0, 0);
            all.addView(h);
            all.addView(button(t("Subscribers", "Abonnees"), !views, v -> { views = false; draw(); }));
            all.addView(button(t("Total views", "Totaal weergaven"), views, v -> { views = true; draw(); }));
            TextView ok = button(t("Done", "Klaar"), true, v -> done());
            ((LinearLayout.LayoutParams) ok.getLayoutParams()).topMargin = (int) (30 * u);
            ok.setGravity(android.view.Gravity.CENTER);
            ok.setEnabled(!chosen.isEmpty());
            ok.setAlpha(chosen.isEmpty() ? .4f : 1);
            all.addView(ok);
        }
        ScrollView old = (ScrollView) findViewById(android.R.id.custom), s = new ScrollView(this);
        int y = old == null ? 0 : old.getScrollY();
        s.setId(android.R.id.custom);
        s.setBackgroundColor(0xff0b0b0d);
        s.setClipToPadding(false);
        s.setOnApplyWindowInsetsListener((v, i) -> { v.setPadding(i.getSystemWindowInsetLeft(), i.getSystemWindowInsetTop(), i.getSystemWindowInsetRight(), i.getSystemWindowInsetBottom()); return i; });
        s.addView(all);
        setContentView(s);
        s.post(() -> s.scrollTo(0, y));
    }

    private void done() {
        Widgets.set(this, id, chosen, views);
        Widgets.schedule(this);
        android.content.Context c = getApplicationContext();
        new Thread(() -> Widgets.draw(c, AppWidgetManager.getInstance(c), id)).start();
        setResult(RESULT_OK, new Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id));
        finish();
    }
}
