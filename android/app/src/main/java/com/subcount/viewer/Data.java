package com.subcount.viewer;

import android.content.Context;
import android.content.SharedPreferences;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.TimeZone;
import org.json.JSONArray;
import org.json.JSONObject;

/** What the page saves, and the parts of it that widgets and share cards need. */
final class Data {
    static final class Channel {
        String id, name, pic;
        Double subs;   // null when the channel hides its count
        double views;

        JSONObject json() throws Exception {
            return new JSONObject().put("id", id).put("name", name).put("pic", pic).put("subs", subs == null ? JSONObject.NULL : subs).put("views", views);
        }

        static Channel from(JSONObject o) {
            Channel c = new Channel();
            c.id = o.optString("id");
            c.name = o.optString("name");
            c.pic = o.optString("pic");
            c.subs = o.isNull("subs") ? null : (Double) o.optDouble("subs");
            c.views = o.optDouble("views", 0);
            return c;
        }
    }

    static final class Look {
        String tint = "", col = "#ffffff", font = "round";
        boolean glow;
    }

    private final JSONObject all;
    final List<Channel> mine = new ArrayList<>();

    private Data(JSONObject o) {
        all = o;
        JSONArray m = o.optJSONArray("mine");
        for (int i = 0; m != null && i < m.length(); i++) if (m.optJSONObject(i) != null) mine.add(Channel.from(m.optJSONObject(i)));
    }

    String key() { return all.optString("key"); }
    String fmt() { return all.optString("fmt", "exact"); }
    boolean dutch() { return "nl".equals(all.optString("lang")); }
    Channel channel(String id) { for (Channel c : mine) if (c.id.equals(id)) return c; return null; }

    Look look(String id) {
        Look l = new Look();
        JSONObject looks = all.optJSONObject("looks"), own = looks == null ? null : looks.optJSONObject(id), theme = all.optJSONObject("theme");
        for (JSONObject o : new JSONObject[] {theme, own}) {
            if (o == null) continue;
            if (o.has("col")) l.col = o.optString("col");
            if (o.has("font")) l.font = o.optString("font");
        }
        if (own != null) { l.tint = own.optString("tint"); l.glow = own.optBoolean("glow"); }
        return l;
    }

    /** What makes a widget look different. */
    String sign() {
        StringBuilder s = new StringBuilder(key() + fmt() + dutch());
        for (Channel c : mine) { Look l = look(c.id); s.append(c.id).append(c.name).append(c.pic).append(c.subs).append(c.views).append(l.tint).append(l.col).append(l.font).append(l.glow); }
        return s.toString();
    }

    // ---- storage

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("subcount", Context.MODE_PRIVATE); }

    static Data read(Context c) {
        try { return new Data(new JSONObject(prefs(c).getString("state", "{}"))); } catch (Exception e) { return new Data(new JSONObject()); }
    }

    static double rev(String json) {
        try { return new JSONObject(json).optDouble("rev", 0); } catch (Exception e) { return -1; }
    }

    static boolean valid(String id) { return id != null && id.matches("UC[A-Za-z0-9_-]{22}"); }

    private static File photo(Context c, String id) {
        File d = new File(c.getFilesDir(), "photos");
        d.mkdirs();
        return new File(d, id);
    }

    static void savePhoto(Context c, String id, String data) {
        if (!valid(id)) return;
        File f = photo(c, id);
        if (data.isEmpty()) { f.delete(); return; }
        try (FileOutputStream o = new FileOutputStream(f)) { o.write(data.getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    /** A data address, or null. */
    static String photoOf(Context c, String id) {
        File f = photo(c, id);
        if (!valid(id) || !f.exists()) return null;
        try { return new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8); } catch (Exception e) { return null; }
    }

    static String[] photoIds(Context c) {
        String[] l = new File(c.getFilesDir(), "photos").list();
        return l == null ? new String[0] : l;
    }

    /** Notes a reading for today, in the same form as the page's history: {id: [[day, subs, views, seconds], ...]}. */
    static synchronized void log(Context c, List<Channel> list) {
        try {
            JSONObject all = new JSONObject(prefs(c).getString("log", "{}"));
            long now = System.currentTimeMillis(), day = Math.floorDiv(now + TimeZone.getDefault().getOffset(now), 86400000L);
            for (Channel ch : list) {
                JSONArray old = all.optJSONArray(ch.id), out = new JSONArray();
                int from = old == null ? 0 : Math.max(0, old.length() - 59);
                for (int i = from; old != null && i < old.length(); i++) if (old.getJSONArray(i).optLong(0) != day) out.put(old.get(i));
                out.put(new JSONArray().put(day).put(ch.subs == null ? JSONObject.NULL : ch.subs).put(ch.views).put(now / 1000));
                all.put(ch.id, out);
            }
            prefs(c).edit().putString("log", all.toString()).apply();
        } catch (Exception ignored) { }
    }

    // ---- text

    static String count(Double v, String fmt, boolean dutch) {
        if (v == null) return dutch ? "Verborgen" : "Hidden";
        long n = v.longValue();
        if (fmt.equals("short")) {
            long[] units = {1000000000L, 1000000L, 1000L};
            String[] names = {"B", "M", "K"};
            for (int i = 0; i < 3; i++) if (n >= units[i]) {
                long h = (long) Math.floor(v * 100 / units[i]), r = h % 100;
                return h / 100 + (r == 0 ? "" : r % 10 == 0 ? "." + r / 10 : (r < 10 ? ".0" : ".") + r) + names[i];
            }
            return "" + n;
        }
        return String.format(java.util.Locale.US, "%,d", n).replace(',', '.');
    }
}
