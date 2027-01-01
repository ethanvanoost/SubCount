package com.subcount.viewer;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.ArrayList;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;

/** YouTube's Data API. Never call this on the main thread. */
final class Api {
    private static byte[] get(String address) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(address).openConnection();
        c.setConnectTimeout(8000);
        c.setReadTimeout(8000);
        try (InputStream in = c.getInputStream(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            byte[] b = new byte[16384];
            for (int n; (n = in.read(b)) > 0; ) out.write(b, 0, n);
            return out.toByteArray();
        } finally {
            c.disconnect();
        }
    }

    /** Up to 50 channels in one request. Empty when something went wrong. */
    static List<Data.Channel> channels(List<String> ids, String key) {
        List<Data.Channel> out = new ArrayList<>();
        if (key.isEmpty() || ids.isEmpty()) return out;
        try {
            String list = String.join(",", ids.subList(0, Math.min(50, ids.size())));
            String url = "https://www.googleapis.com/youtube/v3/channels?part=snippet,statistics&maxResults=50&id=" + URLEncoder.encode(list, "UTF-8") + "&key=" + URLEncoder.encode(key, "UTF-8");
            JSONArray items = new JSONObject(new String(get(url), "UTF-8")).optJSONArray("items");
            for (int i = 0; items != null && i < items.length(); i++) {
                JSONObject o = items.getJSONObject(i), sn = o.getJSONObject("snippet"), st = o.getJSONObject("statistics"), th = sn.optJSONObject("thumbnails");
                Data.Channel c = new Data.Channel();
                c.id = o.getString("id");
                c.name = sn.optString("title");
                JSONObject p = th == null ? null : th.optJSONObject("medium") != null ? th.optJSONObject("medium") : th.optJSONObject("default");
                c.pic = p == null ? "" : p.optString("url");
                c.subs = st.optBoolean("hiddenSubscriberCount") || !st.has("subscriberCount") ? null : (Double) st.optDouble("subscriberCount");
                c.views = st.optDouble("viewCount", 0);
                out.add(c);
            }
        } catch (Exception ignored) { }
        return out;
    }

    /** A profile picture, kept on disk so that widgets look right without internet. */
    static Bitmap picture(Context c, String address) {
        if (address == null || !address.startsWith("https://")) return null;
        File f = new File(c.getCacheDir(), "pic" + Integer.toHexString(address.hashCode()) + address.length());
        try {
            if (!f.exists()) {
                byte[] d = get(address);
                try (FileOutputStream o = new FileOutputStream(f)) { o.write(d); }
            }
            return BitmapFactory.decodeFile(f.getPath());
        } catch (Exception e) {
            return null;
        }
    }
}
