package com.subcount.viewer;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.os.Bundle;
import android.widget.ImageView;
import java.util.List;

/** Only in test builds: every widget size and share card in one picture. */
public class DrawActivity extends Activity {
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        ImageView v = new ImageView(this);
        v.setBackgroundColor(0xff8899aa);
        setContentView(v);
        new Thread(() -> {
            Data d = Data.read(this);
            List<Data.Channel> m = d.mine;
            float k = 2.6f;
            Bitmap all = Bitmap.createBitmap(1080, 2200, Bitmap.Config.ARGB_8888);
            Canvas c = new Canvas(all);
            Object[][] w = {{m.subList(0, 1), 160, 160, 20, 130}, {m.subList(1, 2), 215, 100, 480, 130}, {m.subList(2, 3), 215, 52, 480, 420}, {m.subList(0, 2), 380, 150, 20, 590}, {m, 190, 230, 20, 1010}, {m.subList(0, 3), 190, 230, 550, 1010}};
            for (Object[] x : w) {
                @SuppressWarnings("unchecked") List<Data.Channel> l = (List<Data.Channel>) x[0];
                c.drawBitmap(Card.widget(this, d, l, false, (int) ((int) x[1] * k), (int) ((int) x[2] * k), k, ""), (int) x[3], (int) x[4], null);
            }
            c.drawBitmap(Bitmap.createScaledBitmap(Card.share(this, d, m.get(0), false, "exact", 0), 400, 500, true), 60, 1640, null);
            c.drawBitmap(Bitmap.createScaledBitmap(Card.share(this, d, m.get(1), false, "exact", 2000), 400, 500, true), 560, 1640, null);
            runOnUiThread(() -> v.setImageBitmap(all));
        }).start();
    }
}
