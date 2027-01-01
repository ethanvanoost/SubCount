package com.subcount.viewer;

import android.content.Context;
import android.graphics.*;
import android.util.Base64;
import java.text.DateFormat;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.Random;

/** Draws widgets and share cards, in the look of each channel. */
final class Card {
    private final Context ctx;
    private final Data data;
    private final Canvas c;
    private final float u;   // one dp

    private Card(Context ctx, Data data, Canvas c, float u) { this.ctx = ctx; this.data = data; this.c = c; this.u = u; }

    private String t(String en, String nl) { return data.dutch() ? nl : en; }

    private Typeface face(String font) {
        switch (font) {
            case "sans": return Typeface.create("sans-serif", Typeface.BOLD);
            case "serif": return Typeface.create(Typeface.SERIF, Typeface.BOLD);
            case "mono": return Typeface.create(Typeface.MONOSPACE, Typeface.BOLD);
            case "slim": return Typeface.create("sans-serif-condensed", Typeface.BOLD);
            case "chalk": return Typeface.create("casual", Typeface.BOLD);
            default: try { return Typeface.createFromAsset(ctx.getAssets(), "round.ttf"); } catch (Exception e) { return Typeface.DEFAULT_BOLD; }
        }
    }

    private static int color(String hex, int other) { try { return Color.parseColor(hex); } catch (Exception e) { return other; } }

    private static Paint text(float size, int color, boolean bold) {
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG);
        p.setTextSize(size);
        p.setColor(color);
        p.setTypeface(Typeface.create(bold ? "sans-serif-medium" : "sans-serif", Typeface.NORMAL));
        return p;
    }

    /** Draws one line and returns its height. x is the left side, or the middle when centered. */
    private float line(String s, float x, float top, float width, Paint p, boolean center) {
        if (p.measureText(s) > width) {
            int n = s.length();
            while (n > 1 && p.measureText(s.substring(0, n) + "…") > width) n--;
            s = s.substring(0, n) + "…";
        }
        Paint.FontMetrics m = p.getFontMetrics();
        c.drawText(s, center ? x - p.measureText(s) / 2 : x, top - m.ascent, p);
        return m.descent - m.ascent;
    }

    /** The count, as large as fits, in one or two colors. Returns the height. */
    private float number(String s, Data.Look l, float x, float top, float width, float size, boolean center) {
        Paint p = text(size, Color.WHITE, true);
        p.setTypeface(face(l.font));
        p.setTextSize(Math.min(size, size * width / Math.max(1, p.measureText(s))));
        float w = p.measureText(s), left = center ? x - w / 2 : x;
        String[] cols = l.col.split(">");
        int a = color(cols[0], Color.WHITE), b = cols.length > 1 ? color(cols[1], a) : a;
        Rect box = new Rect();
        p.getTextBounds("0123456789", 0, 10, box);
        float base = top - box.top;
        p.setColor(a);
        if (l.glow) {
            Paint g = new Paint(p);
            g.setMaskFilter(new BlurMaskFilter(p.getTextSize() * .16f, BlurMaskFilter.Blur.NORMAL));
            g.setShader(new LinearGradient(left, 0, left + w, 0, a, b, Shader.TileMode.CLAMP));
            c.drawText(s, left, base, g);
        }
        p.setShader(new LinearGradient(left, 0, left + w, 0, a, b, Shader.TileMode.CLAMP));
        c.drawText(s, left, base, p);
        return box.height();
    }

    private void avatar(Bitmap b, float x, float y, float size) {
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        if (b == null) { p.setColor(0x44ffffff); } else {
            BitmapShader s = new BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP);
            Matrix m = new Matrix();
            float k = size / Math.min(b.getWidth(), b.getHeight());
            m.setScale(k, k);
            m.postTranslate(x, y);
            s.setLocalMatrix(m);
            p.setShader(s);
        }
        c.drawCircle(x + size / 2, y + size / 2, size / 2, p);
    }

    private static Bitmap photo(Context ctx, String id) {
        String d = Data.photoOf(ctx, id);
        int k = d == null ? -1 : d.indexOf(',');
        if (k < 0) return null;
        try {
            byte[] b = Base64.decode(d.substring(k + 1), Base64.DEFAULT);
            BitmapFactory.Options o = new BitmapFactory.Options();
            o.inSampleSize = 2;
            return BitmapFactory.decodeByteArray(b, 0, b.length, o);
        } catch (Exception e) { return null; }
    }

    /** The picture, blurred, like in the app. A photo of your own stays sharp. */
    private void backdrop(Data.Channel ch, Bitmap avatar, RectF r) {
        Paint fill = new Paint();
        fill.setColor(0xff1b1b1f);
        c.drawRect(r, fill);
        Bitmap own = photo(ctx, ch.id), b = own != null ? own : avatar;
        if (b != null) {
            if (own == null) {
                // Shrinking to a few dots and stretching them again is a smooth blur.
                Bitmap s = Bitmap.createScaledBitmap(b, 24, 24, true);
                b = Bitmap.createScaledBitmap(Bitmap.createScaledBitmap(s, 5, 5, true), 60, 60, true);
            }
            float k = Math.max(r.width() / b.getWidth(), r.height() / b.getHeight()), w = b.getWidth() * k, h = b.getHeight() * k;
            c.save();
            c.clipRect(r);
            c.drawBitmap(b, null, new RectF(r.centerX() - w / 2, r.centerY() - h / 2, r.centerX() + w / 2, r.centerY() + h / 2), new Paint(Paint.FILTER_BITMAP_FLAG));
            c.restore();
        }
        String tint = data.look(ch.id).tint;
        if (!tint.isEmpty()) { fill.setColor((color(tint, Color.BLACK) & 0xffffff) | 0xb4000000); c.drawRect(r, fill); }
        fill.setColor(0x52000000);
        c.drawRect(r, fill);
    }

    private static final int SOFT = 0xd9ffffff;

    private void cell(Data.Channel ch, boolean views, RectF r, boolean alone) {
        Bitmap av = Api.picture(ctx, ch.pic);
        backdrop(ch, av, r);
        Data.Look l = data.look(ch.id);
        String n = Data.count(views ? (Double) ch.views : ch.subs, data.fmt(), data.dutch());
        String label = views ? t("views", "weergaven") : t("subscribers", "abonnees");
        float pad = Math.min(16 * u, r.width() * .09f), w = r.width() - pad * 2, h = r.height() - pad * 2;
        if (r.width() > r.height() * 1.55f) {
            // wide: the picture on the left
            float a = Math.min(h, Math.min(r.width() * .3f, 84 * u)), x = r.left + pad + a + 13 * u, tw = r.right - pad - x;
            avatar(av, r.left + pad, r.centerY() - a / 2, a);
            boolean two = alone && h > 86 * u;
            float size = Math.min(two ? h * .36f : h * .46f, 56 * u), small = Math.max(10 * u, Math.min(14 * u, h * .19f));
            float all = small * 1.25f + size * .95f + small * 1.2f + (two ? small * 1.35f : 0), y = r.centerY() - all / 2;
            y += line(ch.name, x, y, tw, text(small, Color.WHITE, true), false) + 3 * u;
            y += number(n, l, x, y, tw, size, false) + 4 * u;
            y += line(label, x, y, tw, text(small * .92f, SOFT, false), false);
            if (two) line(views ? Data.count(ch.subs, data.fmt(), data.dutch()) + " " + t("subscribers", "abonnees") : Data.count(ch.views, data.fmt(), data.dutch()) + " " + t("views", "weergaven"), x, y, tw, text(small * .92f, SOFT, false), false);
        } else {
            float a = Math.min(h * .34f, 52 * u), small = Math.max(10 * u, Math.min(14 * u, h * .12f));
            avatar(av, r.left + pad, r.top + pad, a);
            float lh = small * 1.25f, size = Math.min(h * .34f, 52 * u), y = r.bottom - pad - lh;
            line(label, r.left + pad, y, w, text(small * .92f, SOFT, false), false);
            Paint probe = text(size, 0, true);
            probe.setTypeface(face(l.font));
            float real = Math.min(size, size * w / Math.max(1, probe.measureText(n)));
            y -= real * .74f + 4 * u;
            number(n, l, r.left + pad, y, w, size, false);
            line(ch.name, r.left + pad, y - lh - 4 * u, w, text(small, Color.WHITE, true), false);
        }
    }

    /** One, two or four channels next to each other. */
    static Bitmap widget(Context ctx, Data data, List<Data.Channel> list, boolean views, int w, int h, float density, String empty) {
        Bitmap out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(out);
        Path round = new Path();
        round.addRoundRect(new RectF(0, 0, w, h), 24 * density, 24 * density, Path.Direction.CW);
        c.clipPath(round);
        c.drawColor(0xff141417);
        Card k = new Card(ctx, data, c, density);
        int n = list.size();
        if (n == 0) {
            Paint p = text(14 * density, Color.WHITE, true);
            float y = h / 2f - 18 * density;
            for (String s : empty.split("\n")) y += k.line(s, w / 2f, y, w - 24 * density, p, true);
            return out;
        }
        boolean side = w >= h * 1.3f;
        int cols = n == 1 ? 1 : n == 2 ? (side ? 2 : 1) : w >= 150 * density ? 2 : 1, rows = (n + cols - 1) / cols;
        float gap = 2 * density, cw = (w - gap * (cols - 1)) / cols, ch = (h - gap * (rows - 1)) / rows;
        for (int i = 0; i < n; i++) {
            float x = i % cols * (cw + gap), y = i / cols * (ch + gap);
            boolean last = i == n - 1 && n % cols == 1 && cols > 1;   // three channels: the last one is wide
            k.cell(list.get(i), views, new RectF(x, y, last ? w : x + cw, y + ch), n == 1);
        }
        return out;
    }

    /** 1080 by 1350. A goal above zero makes it a milestone card. */
    static Bitmap share(Context ctx, Data data, Data.Channel ch, boolean views, String fmt, double goal) {
        int W = 1080, H = 1350;
        Bitmap out = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(out);
        Card k = new Card(ctx, data, c, 3);
        Bitmap av = Api.picture(ctx, ch.pic);
        k.backdrop(ch, av, new RectF(0, 0, W, H));
        Data.Look l = data.look(ch.id);
        String label = views ? k.t("views", "weergaven") : k.t("subscribers", "abonnees");
        if (goal > 0) {
            Random r = new Random(7);
            int[] cols = {Color.WHITE, 0xffffd60a, 0xff64d2ff, 0xffff375f, 0xff7df9c4, 0xffff9f0a};
            Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
            for (int i = 0; i < 95; i++) {
                float x = r.nextFloat() * W, y = r.nextFloat() * H, a = r.nextFloat() * 180, s = 20 + r.nextFloat() * 24;
                if (Math.abs(x - 540) < 440 && Math.abs(y - 675) < 400) continue;
                p.setColor(cols[i % cols.length]);
                c.save();
                c.rotate(a, x, y);
                c.drawRoundRect(x - s / 2, y - 7, x + s / 2, y + 7, 5, 5, p);
                c.restore();
            }
            Paint top = text(50, Color.WHITE, true), pill = new Paint(Paint.ANTI_ALIAS_FLAG);
            top.setLetterSpacing(.14f);
            String s = k.t("GOAL REACHED", "DOEL BEREIKT");
            float w = top.measureText(s);
            pill.setColor(0x33ffffff);
            c.drawRoundRect(540 - w / 2 - 54, 330, 540 + w / 2 + 54, 440, 55, 55, pill);
            k.line(s, 540, 355, 900, top, true);
            float y = 520;
            y += k.number(Data.count(goal, fmt, data.dutch()), l, 540, y, 930, 270, true) + 36;
            y += k.line(label, 540, y, 900, text(68, Color.WHITE, true), true) + 80;
            Paint name = text(57, Color.WHITE, true);
            float nw = Math.min(640, name.measureText(ch.name)), x = 540 - (nw + 190) / 2;
            k.avatar(av, x, y, 156);
            k.line(ch.name, x + 190, y + 12, 640, name, false);
            k.line(DateFormat.getDateInstance(DateFormat.LONG, data.dutch() ? new Locale("nl") : Locale.ENGLISH).format(new Date()), x + 190, y + 88, 640, text(42, SOFT, false), false);
        } else {
            k.avatar(av, 540 - 150, 260, 300);
            k.line(ch.name, 540, 600, 920, text(66, Color.WHITE, true), true);
            float y = 740;
            y += k.number(Data.count(views ? (Double) ch.views : ch.subs, fmt, data.dutch()), l, 540, y, 940, 270, true) + 40;
            k.line(label, 540, y, 900, text(64, SOFT, false), true);
        }
        k.line("SubCount", 540, 1230, 800, text(45, 0xb3ffffff, true), true);
        return out;
    }
}
