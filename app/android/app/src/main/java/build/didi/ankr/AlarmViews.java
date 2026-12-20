package build.didi.ankr;

import android.content.Context;
import android.os.PowerManager;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.util.TypedValue;
import android.widget.Button;
import android.widget.TextView;

/** Small view pieces the routine alarm screens share, in the Sea glass look. */
final class AlarmViews {
    /**
     * Lights the screen for a moment as a banner shows. A dimmed screen still counts as in use,
     * so alarms take the banner path, but the banner can't be seen until a tap (Didi,
     * 2026-12-20). The banner's window keeps the screen on after that.
     */
    @SuppressWarnings("deprecation")
    static void lightScreen(Context context, String tag) {
        try {
            PowerManager power = context.getSystemService(PowerManager.class);
            if (power == null) return;
            power.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP,
                    tag).acquire(3_000);
        } catch (RuntimeException ignored) {
            // Refused: the banner still shows, and the sound still plays.
        }
    }

    static final int ON = Color.parseColor("#042F2B");
    static final int SEA = Color.parseColor("#14B8A6");
    static final int SEA_TEXT = Color.parseColor("#0F766E");
    static final int INK = Color.parseColor("#0D0D0D");
    static final int MUTED = Color.parseColor("#5F5F59");
    static final int LINE = Color.parseColor("#E2E2DE");
    static final int GROUND = Color.parseColor("#F4F4F2");
    static final int EDGE = Color.parseColor("#9FDCD3");

    private AlarmViews() {}

    static TextView text(Context c, CharSequence s, float sp, int weight, int color) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTypeface(AlarmActivity.weight(weight));
        t.setTextColor(color);
        t.setFontFeatureSettings("tnum");
        return t;
    }

    /** The small capitals over a screen: "TIME TO GET READY". */
    static TextView kick(Context c, String s) {
        TextView t = text(c, s, 12, 700, SEA_TEXT);
        t.setLetterSpacing(0.12f);
        return t;
    }

    static Button button(Context c, String label, float sp, int color, int fill, int radius,
            int stroke) {
        Button b = new Button(c);
        b.setText(label);
        b.setAllCaps(false);
        b.setTextColor(color);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        b.setTypeface(AlarmActivity.weight(800));
        b.setStateListAnimator(null);
        b.setBackground(rounded(c, fill, radius, stroke));
        return b;
    }

    static GradientDrawable rounded(Context c, int fill, int radiusDp, int stroke) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(fill);
        d.setCornerRadius(dp(c, radiusDp));
        if (stroke != 0) d.setStroke(dp(c, 1), stroke);
        return d;
    }

    static int dp(Context c, float value) {
        return Math.round(value * c.getResources().getDisplayMetrics().density);
    }
}
