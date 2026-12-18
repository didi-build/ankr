package build.didi.ankr;

import android.app.Activity;
import android.app.KeyguardManager;
import android.app.PendingIntent;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.format.DateFormat;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.window.OnBackInvokedDispatcher;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Date;
import java.util.List;

/**
 * The full anchor screen (spec section 4, board P_Nudge "Locked"; locked by Didi 2026-12-17): an
 * alarm nudge when the phone is locked, shown over the lock screen through the full-screen intent.
 * While the phone is in use the large banner shows instead ({@link BannerOverlay}).
 *
 * Top, on white: the nudge's title, the live gap since the last log ("3h 12m", "since breakfast")
 * and its rail. Bottom: Sea glass water with the anchor on its rope ({@link AnchorDrop}); pulling
 * anywhere on the water drops it and logs food. On the water, stacked: In 30 min (or Going to bed)
 * and Not now, which stops the ringing and leaves the nudge in the bar (or pinned).
 */
public class AlarmActivity extends Activity {
    private static final int PAGE = Color.WHITE;
    private static final int INK = Color.parseColor("#0D0D0D");
    private static final int MUTED = Color.parseColor("#6B6B65");
    private static final int SOFT_INK = Color.parseColor("#45453F");
    private static final long TICK_MS = 15_000;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private Nudge nudge;
    private TextView gap;
    private RailView rail;
    private FrameLayout controls;
    private AnchorDrop.WaterView water;
    private boolean done;

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            updateGap();
            handler.postDelayed(this, TICK_MS);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        nudge = Nudge.parse(getIntent().getStringExtra(NudgeAlarms.EXTRA_NUDGE));
        if (nudge == null) {
            finish();
            return;
        }
        NudgeStore steps = new NudgeStore(this);
        steps.saveLink("alarm screen opening");
        try {
            showOverLockScreen();
        } catch (RuntimeException e) {
            CrashLog.save(this, e);
            steps.saveLink("alarm screen: lock screen setup failed: " + e);
        }
        View screen;
        try {
            screen = layout();
        } catch (RuntimeException e) {
            // Never lose a nudge to a drawing bug: log it (Developer log) and show a plain one.
            CrashLog.save(this, e);
            steps.saveLink("alarm screen: anchor screen failed, plain one shown: " + e);
            screen = plainLayout();
        }
        setContentView(screen);
        try {
            drawUnderSystemBars();
        } catch (RuntimeException e) {
            CrashLog.save(this, e);
            steps.saveLink("alarm screen: system bar setup failed: " + e);
        }
        steps.saveLink("alarm screen built");
        getWindow().getDecorView().post(() -> steps.saveLink("alarm screen drawn"));
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // Android 13+ (predictive back) no longer calls onBackPressed.
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::notNow);
        }
        // Like an alarm left alone: the screen may sleep once the nudge has gone quiet.
        handler.postDelayed(() -> getWindow().clearFlags(
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON), NudgeAlarms.RING_MS);
    }

    @Override
    protected void onResume() {
        super.onResume();
        handler.post(tick);
    }

    @Override
    protected void onPause() {
        handler.removeCallbacks(tick);
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        handler.removeCallbacksAndMessages(null);
        super.onDestroy();
    }

    /** Back is Not now. */
    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        notNow();
    }

    @SuppressWarnings("deprecation")
    private void showOverLockScreen() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true);
            setTurnScreenOn(true);
        } else {
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
                    | WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON);
        }
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    /**
     * Must run after setContentView: before it the window has no decor view yet, and
     * getInsetsController() throws a NullPointerException (Didi's phone, v15 to v17).
     */
    private void drawUnderSystemBars() {
        // The screen draws behind the status and navigation bars (white page on top, water below,
        // as Android 15+ requires anyway); dark status icons on the white.
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            getWindow().setDecorFitsSystemWindows(false);
            WindowInsetsController bars = getWindow().getInsetsController();
            if (bars != null) {
                bars.setSystemBarsAppearance(
                        WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS,
                        WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS);
            }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    | View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR);
        }
    }

    private View layout() {
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(PAGE);

        LinearLayout top = topColumn();
        FrameLayout.LayoutParams topLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT);
        root.addView(top, topLp);

        water = new AnchorDrop.WaterView(this, AnchorDrop.reduceMotion(this));
        root.addView(water, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        // The buttons, stacked at the bottom; the water around them still pulls the anchor.
        LinearLayout buttons = buttons();
        controls = new FrameLayout(this);
        FrameLayout.LayoutParams buttonsLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM);
        buttonsLp.leftMargin = dp(22);
        buttonsLp.rightMargin = dp(22);
        buttonsLp.bottomMargin = dp(30);
        controls.addView(buttons, buttonsLp);
        root.addView(controls, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        water.setListener(new AnchorDrop.Listener() {
            @Override
            public void onProgress(float progress) {
                float fade = Math.max(0, 1 - progress);
                controls.setAlpha(fade);
                controls.setVisibility(fade == 0 ? View.INVISIBLE : View.VISIBLE);
            }

            @Override
            public void onDropped() {
                logFood();
            }
        });

        // Keep the text below the status bar and the buttons above the navigation bar.
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            top.setPadding(dp(22), dp(46) + statusBar(insets), dp(22), 0);
            int bottom = dp(30) + navigationBar(insets);
            if (buttonsLp.bottomMargin != bottom) {
                buttonsLp.bottomMargin = bottom;
                buttons.setLayoutParams(buttonsLp);
            }
            return insets;
        });
        return root;
    }

    /** The white top: the title, the live gap, "since breakfast" and the rail. */
    private LinearLayout topColumn() {
        LinearLayout column = new LinearLayout(this);
        column.setOrientation(LinearLayout.VERTICAL);
        column.setPadding(dp(22), dp(46), dp(22), 0);

        TextView title = text(nudge.title, 20, 800, INK);
        column.addView(title, wrap(0));

        if (nudge.hasSince()) {
            gap = text("", 52, 800, INK);
            gap.setLetterSpacing(-0.02f);
            gap.setIncludeFontPadding(false);
            gap.setSingleLine(true);
            column.addView(gap, wrap(dp(8)));
            TextView since = text("since " + nudge.sinceName.toLowerCase(java.util.Locale.ROOT),
                    14, 400, MUTED);
            column.addView(since, wrap(dp(8)));
            rail = new RailView(this, nudge.sinceAt, nudge.sinceName);
            LinearLayout.LayoutParams railLp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, dp(40));
            railLp.topMargin = dp(22);
            railLp.rightMargin = dp(56);
            column.addView(rail, railLp);
        } else {
            // The morning nudge comes before any log, so it says its words instead of a gap.
            TextView body = text(nudge.body, 16, 400, SOFT_INK);
            LinearLayout.LayoutParams bodyLp = wrap(dp(12));
            bodyLp.rightMargin = dp(56);
            column.addView(body, bodyLp);
        }
        return column;
    }

    /** The fallback screen: the title, Log food and Not now. */
    private View plainLayout() {
        LinearLayout plain = new LinearLayout(this);
        plain.setOrientation(LinearLayout.VERTICAL);
        plain.setGravity(Gravity.CENTER_VERTICAL);
        plain.setBackgroundColor(PAGE);
        plain.setPadding(dp(28), dp(28), dp(28), dp(28));
        plain.addView(text(nudge.title, 34, 800, INK));
        Button log = button("Log food", true, this::logFood);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(56));
        lp.topMargin = dp(24);
        plain.addView(log, lp);
        LinearLayout.LayoutParams lp2 = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(56));
        lp2.topMargin = dp(12);
        plain.addView(button("Not now", false, this::notNow), lp2);
        return plain;
    }

    /** In 30 min (or Going to bed), then Not now: stacked pill outlines on the water. */
    private LinearLayout buttons() {
        LinearLayout column = new LinearLayout(this);
        column.setOrientation(LinearLayout.VERTICAL);
        List<View> buttons = new ArrayList<>();
        int snoozeMinutes = NudgeAlarms.alerts(this).snoozeMinutes;
        for (String action : nudge.actions) {
            if (Nudge.LOG.equals(action)) continue; // Dropping the anchor logs food.
            final PendingIntent pi = NudgeAlarms.buttonIntent(this, nudge, action);
            if (pi == null) continue;
            buttons.add(button(NudgeAlarms.label(action, snoozeMinutes), true, () -> tap(pi)));
        }
        buttons.add(button("Not now", true, this::notNow));
        for (int i = 0; i < buttons.size(); i++) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, dp(48));
            if (i > 0) lp.topMargin = dp(8);
            column.addView(buttons.get(i), lp);
        }
        return column;
    }

    private Button button(String label, boolean outlined, Runnable onTap) {
        Button b = new Button(this);
        b.setText(label);
        b.setAllCaps(false);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        b.setTypeface(weight(700));
        b.setTextColor(AnchorDrop.ON_WATER);
        b.setStateListAnimator(null);
        GradientDrawable shape = new GradientDrawable();
        shape.setCornerRadius(dp(24));
        shape.setColor(Color.TRANSPARENT);
        if (outlined) shape.setStroke(Math.round(1.5f * density()), Color.argb(89, 4, 47, 43));
        b.setBackground(shape);
        b.setOnClickListener(v -> onTap.run());
        return b;
    }

    // What the screen does.

    private void logFood() {
        PendingIntent pi = NudgeAlarms.buttonIntent(this, nudge, Nudge.LOG);
        if (pi == null) {
            finish();
            return;
        }
        tap(pi);
    }

    /** Stops the ringing; the nudge stays as a quiet notification (like a swipe, but kept). */
    private void notNow() {
        if (done) return;
        done = true;
        NudgeAlarms.quiet(this, nudge);
        finish();
    }

    /** Unlocks first (the page can't show over the lock screen), then does what the button does. */
    private void tap(PendingIntent pi) {
        if (done) return;
        done = true;
        KeyguardManager keyguard = getSystemService(KeyguardManager.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard.isKeyguardLocked()) {
            keyguard.requestDismissKeyguard(this, new KeyguardManager.KeyguardDismissCallback() {
                @Override
                public void onDismissSucceeded() {
                    send(pi);
                }

                @Override
                public void onDismissCancelled() {
                    // Unlock cancelled: keep the nudge, quiet, rather than lose it.
                    NudgeAlarms.quiet(AlarmActivity.this, nudge);
                    finish();
                }
            });
        } else {
            send(pi);
        }
    }

    private void send(PendingIntent pi) {
        try {
            pi.send();
        } catch (PendingIntent.CanceledException ignored) {
            // The nudge was replaced meanwhile; nothing to do.
        }
        finish();
    }

    private void updateGap() {
        if (gap == null) return;
        long minutes = Math.max(0, (System.currentTimeMillis() - nudge.sinceAt) / 60_000);
        gap.setText(NudgeAlarms.gap(nudge.sinceAt, System.currentTimeMillis()));
        gap.setContentDescription(
                (minutes >= 60 ? minutes / 60 + " hours " : "") + (minutes % 60) + " minutes");
        if (rail != null) rail.invalidate();
    }

    // Small helpers.

    @SuppressWarnings("deprecation")
    private static int statusBar(WindowInsets insets) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return insets.getInsets(WindowInsets.Type.statusBars()).top;
        }
        return insets.getSystemWindowInsetTop();
    }

    @SuppressWarnings("deprecation")
    private static int navigationBar(WindowInsets insets) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return insets.getInsets(WindowInsets.Type.navigationBars()).bottom;
        }
        return insets.getSystemWindowInsetBottom();
    }

    private LinearLayout.LayoutParams wrap(int topMargin) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = topMargin;
        return lp;
    }

    private TextView text(String value, int sp, int weight, int color) {
        TextView t = new TextView(this);
        t.setText(value);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTypeface(weight(weight));
        t.setTextColor(color);
        return t;
    }

    /** The system sans at a weight (Android 9+); bold or regular before that. */
    static Typeface weight(int weight) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return Typeface.create(Typeface.SANS_SERIF, weight, false);
        }
        return weight >= 600 ? Typeface.DEFAULT_BOLD : Typeface.DEFAULT;
    }

    private float density() {
        return getResources().getDisplayMetrics().density;
    }

    private int dp(int value) {
        return Math.round(value * density());
    }

    /**
     * The gap's rail (board P_Nudge): a grey track, a Sea glass dot at the last log and Sea glass
     * filling to a white "now" dot, "Breakfast 9:40" and "Now 12:52" under its ends. Full width
     * is four hours, the soft reminder.
     */
    static final class RailView extends View {
        private static final long SPAN_MS = 4 * 60 * 60 * 1000L;
        private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final long sinceAt;
        private final String sinceLabel;
        private final java.text.DateFormat clock;
        private final float density;

        RailView(Context context, long sinceAt, String sinceName) {
            super(context);
            this.sinceAt = sinceAt;
            density = getResources().getDisplayMetrics().density;
            track.setColor(Color.parseColor("#D6D6D1"));
            track.setStrokeWidth(2 * density);
            fill.setColor(AnchorDrop.WATER);
            fill.setStrokeWidth(2 * density);
            label.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 11.5f,
                    getResources().getDisplayMetrics()));
            label.setColor(MUTED);
            label.setTypeface(weight(400));
            String pattern = DateFormat.is24HourFormat(context) ? "H:mm" : "h:mm";
            clock = new java.text.SimpleDateFormat(pattern, java.util.Locale.getDefault());
            sinceLabel = sinceName + " " + clock.format(new Date(sinceAt));
            setContentDescription(sinceName + " at "
                    + DateFormat.getTimeFormat(context).format(new Date(sinceAt)));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float lineY = 8 * density;
            float from = 6 * density;
            float to = w - 6 * density;
            long nowMs = System.currentTimeMillis();
            float gap = Math.max(0, nowMs - sinceAt);
            float now = from + (to - from) * Math.min(1f, gap / SPAN_MS);
            canvas.drawLine(from, lineY, to, lineY, track);
            canvas.drawLine(from, lineY, now, lineY, fill);
            dot.setStyle(Paint.Style.FILL);
            dot.setColor(AnchorDrop.WATER);
            canvas.drawCircle(from, lineY, 6 * density, dot);
            dot.setColor(Color.WHITE);
            canvas.drawCircle(now, lineY, 8 * density, dot);
            dot.setStyle(Paint.Style.STROKE);
            dot.setStrokeWidth(3 * density);
            dot.setColor(AnchorDrop.WATER);
            canvas.drawCircle(now, lineY, 6.5f * density, dot);
            float textY = 22 * density - label.ascent();
            label.setTextAlign(Paint.Align.LEFT);
            canvas.drawText(sinceLabel, 0, textY, label);
            label.setTextAlign(Paint.Align.RIGHT);
            canvas.drawText("Now " + clock.format(new Date(nowMs)), w, textY, label);
        }
    }
}
