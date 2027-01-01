package com.subcount.viewer;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.content.res.AssetFileDescriptor;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.webkit.RenderProcessGoneDetail;
import android.widget.FrameLayout;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.json.JSONObject;

/** Shows the page that the iPhone app also uses, and does for it what a page can't do itself. */
public class MainActivity extends Activity {
    private static final String HOME = "https://subcount.invalid/";
    private static final List<String> ICONS = Arrays.asList("Red", "Midnight", "Ocean", "Gold", "Grape", "Forest", "Candy", "Snow", "Sunset", "Neon", "Pixel", "Plus");
    private FrameLayout root;
    private WebView web;
    private boolean loaded, clean, light;
    private String pending, shown = "", insets = "";
    private MediaPlayer player;
    private String playing = "";
    private ValueCallback<Uri[]> chooser;
    private long refused;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        root = new FrameLayout(this);
        root.setBackgroundColor(0xff08080a);
        setContentView(root);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= 29) getWindow().setNavigationBarContrastEnforced(false);
        root.setOnApplyWindowInsetsListener((v, i) -> { measure(i); return i; });
        bars();
        if (b == null) take(getIntent());
        load();
        Widgets.schedule(this);
    }

    /** Tells the page how much room the system bars need. The keyboard makes the page smaller instead. */
    private void measure(WindowInsets i) {
        float k = getResources().getDisplayMetrics().density;
        int t, b, l, r, keys = 0;
        if (Build.VERSION.SDK_INT >= 30) {
            Insets s = i.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            keys = i.getInsets(WindowInsets.Type.ime()).bottom;
            t = s.top; b = s.bottom; l = s.left; r = s.right;
        } else {
            t = i.getSystemWindowInsetTop(); b = i.getStableInsetBottom(); l = i.getSystemWindowInsetLeft(); r = i.getSystemWindowInsetRight();
            if (i.getSystemWindowInsetBottom() > b + 100 * k) keys = i.getSystemWindowInsetBottom();
        }
        root.setPadding(0, 0, 0, keys);
        insets = "insets(" + Math.round(t / k) + "," + (keys > 0 ? 0 : Math.round(b / k)) + "," + Math.round(l / k) + "," + Math.round(r / k) + ")";
        run(insets);
    }

    private void run(String js) { if (loaded) web.evaluateJavascript(js, null); }

    @SuppressWarnings("deprecation")
    private void bars() {
        int f = View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION;
        if (light) f |= View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
        if (clean) f |= View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY;
        getWindow().getDecorView().setSystemUiVisibility(f);
    }

    private String asset(String name) throws Exception {
        try (InputStream in = getAssets().open(name); java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream()) {
            byte[] b = new byte[65536];
            for (int n; (n = in.read(b)) > 0; ) out.write(b, 0, n);
            return new String(out.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    /** What the page knows from its first moment, always read again so that it is the newest. */
    private String start() {
        StringBuilder s = new StringBuilder("window.__android=true;window.webkit={messageHandlers:{app:{postMessage:m=>SubCountApp.post(m.a,String(m.v))}}};");
        for (String[] n : new String[][] {{"__saved", "state"}, {"__hist", "hist"}, {"__log", "log"}}) {
            String v = Data.prefs(this).getString(n[1], null);
            if (v != null) s.append("window.").append(n[0]).append("=").append(JSONObject.quote(v)).append(";");
        }
        s.append("window.__photos={};");
        for (String id : Data.photoIds(this)) {
            String p = Data.photoOf(this, id);
            if (p != null) s.append("__photos[").append(JSONObject.quote(id)).append("]=").append(JSONObject.quote(p)).append(";");
        }
        return s.toString().replace("</", "<\\/");
    }

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    private void load() {
        loaded = false;
        if (web != null) { root.removeView(web); web.destroy(); }
        web = new WebView(this);
        web.setBackgroundColor(0xff08080a);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setTextZoom(100);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        web.addJavascriptInterface(new Bridge(web), "SubCountApp");
        web.setWebViewClient(new WebViewClient() {
            // The page never leads anywhere else.
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                if (!r.getUrl().toString().equals(HOME + "round.ttf")) return null;
                try { return new WebResourceResponse("font/ttf", null, 200, "OK", java.util.Collections.singletonMap("Access-Control-Allow-Origin", "*"), getAssets().open("round.ttf")); } catch (Exception e) { return null; }
            }
            @Override public void onPageFinished(WebView v, String u) {
                if (loaded || v != web) return;
                loaded = true;
                run(insets);
                run("setLinked(true)");
                openPending();
            }
            @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
                if (v == web) load();
                return true;
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
                if (chooser != null) chooser.onReceiveValue(null);
                chooser = cb;
                try {
                    startActivityForResult(new Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*"), 1);
                } catch (Exception e) { chooser = null; return false; }
                return true;
            }
        });
        root.addView(web, 0, new FrameLayout.LayoutParams(-1, -1));
        try {
            web.loadDataWithBaseURL(HOME, asset("index.html").replaceFirst("<head>", Matcher.quoteReplacement("<head><script>" + start() + "</script>")), "text/html", "utf-8", null);
        } catch (Exception e) { throw new RuntimeException(e); }
    }

    @Override protected void onActivityResult(int q, int r, Intent d) {
        super.onActivityResult(q, r, d);
        if (q != 1 || chooser == null) return;
        chooser.onReceiveValue(r == RESULT_OK && d != null && d.getData() != null ? new Uri[] {d.getData()} : null);
        chooser = null;
    }

    // ---- links from widgets, the app icon and other apps

    @Override protected void onNewIntent(Intent i) { super.onNewIntent(i); setIntent(i); take(i); openPending(); }

    private void take(Intent i) {
        if (i == null) return;
        if (Intent.ACTION_SEND.equals(i.getAction())) {
            String t = i.getStringExtra(Intent.EXTRA_TEXT);
            Matcher m = Pattern.compile("(https?://)?([a-z]+\\.)?(youtube\\.com|youtu\\.be)/\\S+", Pattern.CASE_INSENSITIVE).matcher(t == null ? "" : t);
            if (m.find()) pending = "openShared(" + JSONObject.quote(m.group()) + ")";
            return;
        }
        List<String> ids = new ArrayList<>();
        String[] open = i.getStringArrayExtra("open");
        if (open != null) for (String s : open) if (Data.valid(s)) ids.add(s);
        if (ids.size() == 1) pending = "openFromWidget('" + ids.get(0) + "')";
        else if (ids.size() == 2) pending = "openVersus('" + ids.get(0) + "','" + ids.get(1) + "')";
        else if (ids.size() > 2) pending = "openGrid(['" + String.join("','", ids) + "'])";
    }

    private void openPending() {
        if (!loaded || pending == null) return;
        run(pending);
        pending = null;
    }

    @Override public void onBackPressed() {
        if (!loaded) { super.onBackPressed(); return; }
        web.evaluateJavascript("androidBack()", r -> { if (!"true".equals(r)) moveTaskToBack(true); });
    }

    @Override protected void onResume() {
        super.onResume();
        web.onResume();
        bars();
        String log = Data.prefs(this).getString("log", null);
        if (log != null) run("mergeLog(JSON.parse(" + JSONObject.quote(log) + "))");
    }

    @Override protected void onPause() { web.onPause(); super.onPause(); }

    @Override protected void onDestroy() {
        root.removeView(web);
        web.destroy();
        if (player != null) player.release();
        super.onDestroy();
    }

    // ---- what the page asks for

    private final class Bridge {
        private final WebView from;
        Bridge(WebView w) { from = w; }
        @JavascriptInterface public void post(String a, String v) { runOnUiThread(() -> { if (from == web && !isDestroyed()) handle(a, v); }); }
    }

    private void handle(String a, String v) {
        switch (a) {
            case "save": save(v); break;
            case "hist": Data.prefs(this).edit().putString("hist", v).apply(); break;
            case "awake":
                if (v.equals("1")) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                break;
            case "clean": clean = v.equals("1"); bars(); break;
            case "light": light = v.equals("1"); bars(); break;
            case "land": setRequestedOrientation(v.equals("1") ? ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE : ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED); break;
            case "tap": web.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY); break;
            case "win": {
                Vibrator x = getSystemService(Vibrator.class);
                if (x != null) x.vibrate(VibrationEffect.createWaveform(new long[] {0, 40, 90, 70}, -1));
                break;
            }
            case "ding": play(v); break;
            case "icon": icon(v.isEmpty() ? "Red" : v); break;
            case "photo":
                try { JSONObject o = new JSONObject(v); Data.savePhoto(this, o.getString("id"), o.getString("data")); } catch (Exception ignored) { }
                redraw();
                break;
            case "share": share(v); break;
            case "open":
                try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://console.cloud.google.com/apis/library/youtube.googleapis.com"))); } catch (Exception ignored) { }
                break;
            default: break;
        }
    }

    private void save(String v) {
        String old = Data.prefs(this).getString("state", null);
        if (old != null && Data.rev(v) <= Data.rev(old)) {
            // An outdated page must not replace newer data.
            if (System.currentTimeMillis() - refused > 5000) { refused = System.currentTimeMillis(); load(); }
            return;
        }
        Data.prefs(this).edit().putString("state", v).apply();
        Data d = Data.read(this);
        String sign = d.sign();
        if (sign.equals(shown)) return;
        shown = sign;
        quick(d);
        redraw();
    }

    private void redraw() {
        android.content.Context c = getApplicationContext();
        new Thread(() -> Widgets.drawAll(c, new ArrayList<>())).start();
    }

    /** The first four channels, shown when you hold the app icon. */
    private void quick(Data d) {
        try {
            ShortcutManager m = getSystemService(ShortcutManager.class);
            List<ShortcutInfo> l = new ArrayList<>();
            for (Data.Channel c : d.mine) if (l.size() < Math.min(4, m.getMaxShortcutCountPerActivity()) && !c.name.isEmpty())
                l.add(new ShortcutInfo.Builder(this, c.id).setShortLabel(c.name).setRank(l.size()).setIcon(Icon.createWithResource(this, R.mipmap.icon_red))
                    .setIntent(new Intent(this, MainActivity.class).setAction("shortcut").putExtra("open", new String[] {c.id})).build());
            m.setDynamicShortcuts(l);
        } catch (Exception ignored) { }
    }

    /** "coin", or "coin|quiet" to let silent mode mute it. */
    private void play(String ask) {
        String name = ask.split("\\|")[0];
        if (!Arrays.asList("pop", "coin", "drum", "horn", "win").contains(name)) name = "ding";
        if (ask.endsWith("|quiet") && getSystemService(AudioManager.class).getRingerMode() != AudioManager.RINGER_MODE_NORMAL) return;
        try {
            // A goal is often reached together with a new subscriber: the fanfare goes first.
            if (player != null && player.isPlaying() && playing.equals("win") && !name.equals("win")) return;
            if (player != null) player.release();
            player = new MediaPlayer();
            player.setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build());
            try (AssetFileDescriptor f = getAssets().openFd(name + ".wav")) { player.setDataSource(f.getFileDescriptor(), f.getStartOffset(), f.getLength()); }
            player.prepare();
            player.start();
            playing = name;
        } catch (Exception e) { player = null; }
    }

    private void icon(String name) {
        if (!ICONS.contains(name)) return;
        PackageManager m = getPackageManager();
        for (String n : ICONS) m.setComponentEnabledSetting(new ComponentName(this, getPackageName() + ".Icon" + n),
            n.equals(name) ? PackageManager.COMPONENT_ENABLED_STATE_ENABLED : PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP);
    }

    private void share(String json) {
        new Thread(() -> {
            try {
                JSONObject o = new JSONObject(json);
                Bitmap b = Card.share(this, Data.read(this), Data.Channel.from(o.getJSONObject("c")), o.optString("m").equals("views"), o.optString("f", "exact"), o.optDouble("g", 0));
                try (FileOutputStream f = new FileOutputStream(CardProvider.file(this))) { b.compress(Bitmap.CompressFormat.PNG, 100, f); }
                Intent i = new Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, CardProvider.CARD).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                i.setClipData(android.content.ClipData.newRawUri("SubCount", CardProvider.CARD));
                runOnUiThread(() -> { if (!isDestroyed()) startActivity(Intent.createChooser(i, null)); });
            } catch (Exception ignored) { }
        }).start();
    }
}
