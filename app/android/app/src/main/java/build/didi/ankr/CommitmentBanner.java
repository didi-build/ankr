package build.didi.ankr;

import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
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


/**
 * A commitment alarm while the phone is in use (board screen 3, locked by Didi 2026-12-20): a
 * card that drops in at the top, over the app, instead of taking the screen. "ANKR · TIME TO GET
 * READY", the minutes until the commitment and what's spare, the first task, and [In 5 min]
 * [Start], then [Not starting yet] (the checklist, with no time counting; ADR 0052). The app below stays usable; the alarm rings until one is chosen (or it times out).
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
                AlarmViews.lightScreen(app, "ankr:commitment-banner");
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
        int left = CommitmentText.left(run, now);
        int spare = CommitmentText.spare(run, left);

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
        head.addView(AlarmViews.kick(c, run.onlyName() ? "ANKR · COMING UP"
                : "ANKR · TIME TO GET READY"), new LinearLayout.LayoutParams(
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
        TextView number = AlarmViews.text(c,
                String.valueOf(CommitmentText.bigNumber(run, left)), 44, 800, AlarmViews.INK);
        number.setIncludeFontPadding(false);
        big.addView(number);
        TextView unit = AlarmViews.text(c, "min " + CommitmentText.bigUnit(run, left), 16, 700,
                AlarmViews.INK);
        unit.setPadding(AlarmViews.dp(c, 8), 0, 0, AlarmViews.dp(c, 6));
        big.addView(unit, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        // Only getting ready for a start can be short of time.
        boolean race = run.countdown() && !run.onlyName();
        boolean tight = race && spare < 0;
        TextView spareText = AlarmViews.text(c, race ? CommitmentText.spareText(spare)
                : "at " + WakeAlarms.clock(c, run.startAt()), 13,
                tight ? 800 : 400, tight ? CommitmentText.RED : AlarmViews.MUTED);
        spareText.setPadding(0, 0, 0, AlarmViews.dp(c, 6));
        big.addView(spareText);
        LinearLayout.LayoutParams bigLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        bigLp.topMargin = AlarmViews.dp(c, 6);
        card.addView(big, bigLp);

        String where = where(c, run);
        if (where != null) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.topMargin = AlarmViews.dp(c, 4);
            card.addView(AlarmViews.text(c, where, 15, 700, AlarmViews.INK), lp);
        }

        CharSequence first = firstTask(run);
        if (first != null) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.topMargin = AlarmViews.dp(c, 6);
            card.addView(AlarmViews.text(c, first, 15, 400, AlarmViews.INK), lp);
        }

        String home = homeBy(c, run);
        if (home != null) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.topMargin = AlarmViews.dp(c, 6);
            card.addView(AlarmViews.text(c, home, 14, 700, AlarmViews.SEA_TEXT), lp);
        }

        LinearLayout buttons = new LinearLayout(c);
        if (run.canSnooze(now)) {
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
        if (!run.onlyName()) {
            Button notYet = AlarmViews.button(c, CommitmentAlarms.NOT_YET, 15, AlarmViews.ON,
                    AlarmViews.GROUND, 14, 0);
            notYet.setContentDescription(CommitmentAlarms.NOT_YET + ", show my list");
            notYet.setOnClickListener(v -> CommitmentAlarms.notYet(c, true));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, AlarmViews.dp(c, 48));
            lp.topMargin = AlarmViews.dp(c, 8);
            card.addView(notYet, lp);
        }

        FrameLayout.LayoutParams cardLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT);
        int margin = AlarmViews.dp(c, 12);
        cardLp.setMargins(margin, AlarmViews.dp(c, 8), margin, margin);
        frame.addView(card, cardLp);
    }

    /**
     * "Movie at 3:00 · head out at 2:25", where the minutes don't already say it (ADR 0043); null
     * for a usual place with no trip.
     */
    static String where(Context c, CommitmentRun run) {
        if (!run.trip() && !run.oneTime()) return null;
        String at = run.name() + " at " + WakeAlarms.clock(c, run.startAt());
        return run.trip() ? at + " · head out at " + WakeAlarms.clock(c, run.leaveAt()) : at;
    }

    /** "If you go, be home by 2:15 for Movie.", with something set just once later that day. */
    static String homeBy(Context c, CommitmentRun run) {
        org.json.JSONObject after = run.homeBy();
        if (after == null) return null;
        return "If you go, be home by " + WakeAlarms.clock(c, after.optLong("at")) + " for "
                + after.optString("name") + ".";
    }

    /** "First: **Brush my teeth** ~3 min", or null with none left. */
    private static CharSequence firstTask(CommitmentRun run) {
        CommitmentRun.Task t = null;
        for (CommitmentRun.Task task : run.tasks) {
            if (t == null && task.open()) t = task;
        }
        if (t == null) return null;
        SpannableStringBuilder s = new SpannableStringBuilder("First: ");
        int at = s.length();
        s.append(t.name);
        s.setSpan(new StyleSpan(android.graphics.Typeface.BOLD), at, s.length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        s.append("  ~").append(String.valueOf(t.minutes)).append(" min");
        return s;
    }
}
