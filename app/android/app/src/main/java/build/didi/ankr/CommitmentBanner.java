package build.didi.ankr;

import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.StyleSpan;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

/**
 * A commitment alarm while the phone is in use (board screen 3, locked by Didi 2026-12-20): a
 * card that drops in at the top, over the app, instead of taking the screen. "ANKR · TIME TO GET
 * READY", the minutes until the commitment and what's spare, the first task, and [In 5 min]
 * [Start]. The app below stays usable; the alarm rings until one is chosen (or it times out).
 * Drawn the way the nudge banner is ({@link BannerOverlay}: Display over other apps).
 */
final class CommitmentBanner {
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final long TICK_MS = 15_000;
    private static FrameLayout showing;

    private CommitmentBanner() {}

    /** Shows the banner for {@code run}, replacing any. Safe from any thread. */
    static void show(Context context, CommitmentRun run) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> {
            try {
                removeNow(app);
                FrameLayout view = new FrameLayout(app);
                fill(app, view, run);
                app.getSystemService(WindowManager.class).addView(view, params());
                showing = view;
                lightScreen(app);
                MAIN.postDelayed(new Runnable() {
                    @Override
                    public void run() {
                        if (showing != view) return;
                        CommitmentRun now = CommitmentAlarms.run(app);
                        if (now == null || now.phase != CommitmentRun.Phase.RINGING) {
                            removeNow(app);
                            return;
                        }
                        fill(app, view, now);
                        MAIN.postDelayed(this, TICK_MS);
                    }
                }, TICK_MS);
            } catch (RuntimeException e) {
                // No permission any more, or the window was refused: the notification still rang.
                CrashLog.save(app, e);
                CommitmentAlarms.log(app, "banner failed: " + e);
            }
        });
    }

    /**
     * A dimmed screen (Didi, 2026-12-20: the alarm sounded but the banner only showed after a
     * tap) counts as in use, so the banner is drawn but can't be seen: light the screen up for a
     * moment, and the window's keep-screen-on flag holds it while the banner shows.
     */
    @SuppressWarnings("deprecation")
    private static void lightScreen(Context app) {
        try {
            PowerManager power = app.getSystemService(PowerManager.class);
            if (power == null) return;
            PowerManager.WakeLock wake = power.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP,
                    "ankr:commitment-banner");
            wake.acquire(3_000);
        } catch (RuntimeException e) {
            CommitmentAlarms.log(app, "screen not lit: " + e);
        }
    }

    /** Takes the banner away, if one shows. Safe from any thread. */
    static void hide(Context context) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> removeNow(app));
    }

    private static void removeNow(Context app) {
        if (showing == null) return;
        View view = showing;
        showing = null;
        try {
            app.getSystemService(WindowManager.class).removeView(view);
        } catch (RuntimeException ignored) {
            // Already gone.
        }
    }

    /** The card, at the top, as wide as the screen less a margin; only it takes touches. */
    @SuppressWarnings("deprecation")
    private static WindowManager.LayoutParams params() {
        int type = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP;
        lp.windowAnimations = android.R.style.Animation_Toast;
        lp.setTitle("Ankr commitment alarm");
        return lp;
    }

    private static void fill(Context c, FrameLayout frame, CommitmentRun run) {
        frame.removeAllViews();
        long now = System.currentTimeMillis();
        int left = CommitmentText.minutesLeft(run.startAt(), now);
        int[] minutes = run.taskMinutes();
        int spare = CommitmentText.spare(left, minutes);

        LinearLayout card = new LinearLayout(c);
        card.setOrientation(LinearLayout.VERTICAL);
        int pad = AlarmViews.dp(c, 16);
        card.setPadding(pad, AlarmViews.dp(c, 14), pad, AlarmViews.dp(c, 14));
        GradientDrawable bg = AlarmViews.rounded(c, Color.WHITE, 22, 0);
        card.setBackground(bg);
        card.setElevation(AlarmViews.dp(c, 12));
        // A tap on the card (not its buttons) opens the full-screen alarm; it keeps ringing there.
        card.setOnClickListener(v -> {
            try {
                c.startActivity(CommitmentAlarms.screen(c));
                removeNow(c);
            } catch (RuntimeException e) {
                CommitmentAlarms.log(c, "screen not opened: " + e);
            }
        });

        LinearLayout head = new LinearLayout(c);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.addView(AlarmViews.kick(c, "ANKR · TIME TO GET READY"), new LinearLayout.LayoutParams(
                0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        View dot = new View(c);
        GradientDrawable round = new GradientDrawable();
        round.setShape(GradientDrawable.OVAL);
        round.setColor(AlarmViews.SEA);
        dot.setBackground(round);
        int d = AlarmViews.dp(c, 10);
        head.addView(dot, new LinearLayout.LayoutParams(d, d));
        card.addView(head);

        LinearLayout big = new LinearLayout(c);
        big.setGravity(Gravity.BOTTOM);
        TextView number = AlarmViews.text(c, String.valueOf(left), 44, 800, AlarmViews.INK);
        number.setIncludeFontPadding(false);
        big.addView(number);
        TextView unit = AlarmViews.text(c, "min until " + WakeText.inLine(run.name()), 16, 700,
                AlarmViews.INK);
        unit.setPadding(AlarmViews.dp(c, 8), 0, 0, AlarmViews.dp(c, 6));
        big.addView(unit, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        TextView spareText = AlarmViews.text(c, CommitmentText.spareText(spare), 13,
                spare < 0 ? 800 : 400, spare < 0 ? CommitmentText.RED : AlarmViews.MUTED);
        spareText.setPadding(0, 0, 0, AlarmViews.dp(c, 6));
        big.addView(spareText);
        LinearLayout.LayoutParams bigLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        bigLp.topMargin = AlarmViews.dp(c, 6);
        card.addView(big, bigLp);

        CharSequence first = firstTask(run, left);
        if (first != null) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.topMargin = AlarmViews.dp(c, 6);
            card.addView(AlarmViews.text(c, first, 15, 400, AlarmViews.INK), lp);
        }

        LinearLayout buttons = new LinearLayout(c);
        if (CommitmentText.canSnooze(left, minutes)) {
            Button later = AlarmViews.button(c, "In 5 min", 15, AlarmViews.ON, AlarmViews.GROUND,
                    14, 0);
            later.setOnClickListener(v -> CommitmentAlarms.snooze(c));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0,
                    AlarmViews.dp(c, 48), 1);
            lp.rightMargin = AlarmViews.dp(c, 8);
            buttons.addView(later, lp);
        }
        Button start = AlarmViews.button(c, "Start", 17, AlarmViews.ON, AlarmViews.SEA, 14, 0);
        start.setOnClickListener(v -> CommitmentAlarms.start(c, true));
        buttons.addView(start, new LinearLayout.LayoutParams(0, AlarmViews.dp(c, 48), 2));
        LinearLayout.LayoutParams buttonsLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        buttonsLp.topMargin = AlarmViews.dp(c, 10);
        card.addView(buttons, buttonsLp);

        FrameLayout.LayoutParams cardLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT);
        int margin = AlarmViews.dp(c, 12);
        cardLp.setMargins(margin, AlarmViews.dp(c, 8), margin, margin);
        frame.addView(card, cardLp);
    }

    /** "First: **Brush my teeth** ~3 min", or null with no tasks. */
    private static CharSequence firstTask(CommitmentRun run, int left) {
        JSONArray tasks = run.alarm.optJSONArray("tasks");
        JSONObject t = tasks == null ? null : tasks.optJSONObject(0);
        if (t == null) return null;
        SpannableStringBuilder s = new SpannableStringBuilder("First: ");
        int at = s.length();
        s.append(t.optString("name"));
        s.setSpan(new StyleSpan(android.graphics.Typeface.BOLD), at, s.length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        s.append("  ~").append(String.valueOf(t.optInt("minutes"))).append(" min");
        return s;
    }
}
