package build.didi.ankr;

import android.app.Activity;
import android.app.KeyguardManager;
import android.app.PendingIntent;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.format.DateFormat;
import android.text.style.ForegroundColorSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.window.OnBackInvokedDispatcher;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextClock;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Date;
import java.util.List;

/**
 * A nudge full screen, like an alarm (ADR 0026; design locked by Didi 2026-12-17, canvas rows
 * "R5Rope" and "R6Bubbles"). It shows over the lock screen when a nudge rings on a locked phone,
 * and over other apps when "Display over other apps" is on for Ankr.
 *
 * Top, on white: Ankr and the time, the nudge's title, the live gap since the last log ("3h 12m
 * since breakfast") and its rail. Bottom: Sea glass water with an anchor on a rope
 * ({@link AnchorDrop}); dropping the anchor logs food. On the water: In 30 min (or Going to bed)
 * and Not now, which stops the ringing and leaves the nudge as a quiet notification.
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
        root.addView(top, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT));

        water = new AnchorDrop.WaterView(this, reduceMotion());
        root.addView(water, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        controls = new FrameLayout(this);
        View hint = hint();
        FrameLayout.LayoutParams hintLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP | Gravity.END);
        hintLp.rightMargin = dp(28);
        controls.addView(hint, hintLp);
        FrameLayout.LayoutParams buttonsLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, dp(56), Gravity.BOTTOM);
        buttonsLp.leftMargin = dp(28);
        buttonsLp.rightMargin = dp(28);
        buttonsLp.bottomMargin = dp(36);
        controls.addView(buttons(), buttonsLp);
        root.addView(controls, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        AnchorDrop.KnobView knob = new AnchorDrop.KnobView(this);
        root.addView(knob, new FrameLayout.LayoutParams(dp(84), dp(84)));
        water.attach(knob, new AnchorDrop.Listener() {
            @Override
            public void onProgress(float progress) {
                float fade = Math.max(0, 1 - progress / 0.4f);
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
            top.setPadding(dp(28), dp(40) + statusBar(insets), 0, 0);
            int bottom = dp(36) + navigationBar(insets);
            if (buttonsLp.bottomMargin != bottom) {
                buttonsLp.bottomMargin = bottom;
                controls.getChildAt(1).setLayoutParams(buttonsLp);
            }
            return insets;
        });

        // Place what follows the design's proportions once the screen's size is known: the text
        // column stays left of the rope, the hint sits just under the anchor.
        root.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            int width = r - l;
            int height = b - t;
            if (width == 0 || height == 0) return;
            int column = Math.round(width * 328f / 390f) - dp(28) - dp(20);
            int hintTop = Math.round(height * 548f / 844f);
            v.post(() -> {
                setColumnWidth(top, column);
                if (hintLp.topMargin != hintTop) {
                    hintLp.topMargin = hintTop;
                    hint.setLayoutParams(hintLp);
                }
            });
        });
        return root;
    }

    private LinearLayout topColumn() {
        LinearLayout column = new LinearLayout(this);
        column.setOrientation(LinearLayout.VERTICAL);
        column.setPadding(dp(28), dp(40), 0, 0);

        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);
        ImageView mark = new ImageView(this);
        Drawable anchor = getDrawable(R.drawable.ic_nudge).mutate();
        anchor.setTint(AnchorDrop.ACCENT_DARK);
        mark.setImageDrawable(anchor);
        mark.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        header.addView(mark, new LinearLayout.LayoutParams(dp(18), dp(18)));
        TextView name = text("Ankr", 15, 700, AnchorDrop.ACCENT_DARK);
        name.setPadding(dp(8), 0, 0, 0);
        header.addView(name, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        TextClock clock = new TextClock(this);
        clock.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        clock.setTextColor(MUTED);
        clock.setTypeface(weight(600));
        header.addView(clock);
        column.addView(header, matchWidth(0));

        TextView title = text(nudge.title, 40, 800, INK);
        title.setLetterSpacing(-0.03f);
        title.setLineSpacing(0, 1.05f);
        column.addView(title, matchWidth(dp(36)));

        if (nudge.hasSince()) {
            gap = text("", 64, 800, INK);
            gap.setLetterSpacing(-0.04f);
            gap.setIncludeFontPadding(false);
            column.addView(gap, matchWidth(dp(18)));
            TextView since = text("since " + nudge.sinceName.toLowerCase(java.util.Locale.ROOT),
                    18, 600, SOFT_INK);
            column.addView(since, matchWidth(dp(6)));
            rail = new RailView(this, nudge.sinceAt);
            column.addView(rail, matchWidthHeight(dp(22), dp(44)));
        }
        // The morning nudge comes before any log, so it says its words instead of a gap. The test
        // nudge also shows its body: the fetch log Didi checks.
        boolean test = nudge.id.endsWith(":test");
        if (!nudge.hasSince() || test) {
            TextView body = text(nudge.body, test ? 12 : 18, 600, SOFT_INK);
            if (test) body.setMaxLines(14);
            column.addView(body, matchWidth(dp(16)));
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

    /** The hint under the anchor: two down chevrons and "Drop anchor / to log food". */
    private View hint() {
        LinearLayout hint = new LinearLayout(this);
        hint.setOrientation(LinearLayout.VERTICAL);
        hint.setGravity(Gravity.END);
        hint.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        ChevronsView chevrons = new ChevronsView(this);
        LinearLayout.LayoutParams chevronsLp = new LinearLayout.LayoutParams(dp(22), dp(33));
        chevronsLp.rightMargin = dp(31);
        hint.addView(chevrons, chevronsLp);
        TextView words = text("Drop anchor\nto log food", 16, 700, AnchorDrop.ON_WATER);
        words.setGravity(Gravity.END);
        LinearLayout.LayoutParams wordsLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        wordsLp.topMargin = dp(8);
        hint.addView(words, wordsLp);
        return hint;
    }

    /** In 30 min (or Going to bed), then Not now: side by side on the water. */
    private View buttons() {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        List<View> buttons = new ArrayList<>();
        for (String action : nudge.actions) {
            if (Nudge.LOG.equals(action)) continue; // Dropping the anchor logs food.
            final PendingIntent pi = NudgeAlarms.buttonIntent(this, nudge, action);
            if (pi == null) continue;
            buttons.add(button(NudgeAlarms.label(action), true, () -> tap(pi)));
        }
        buttons.add(button("Not now", false, this::notNow));
        for (int i = 0; i < buttons.size(); i++) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    0, LinearLayout.LayoutParams.MATCH_PARENT, 1);
            if (i > 0) lp.leftMargin = dp(12);
            row.addView(buttons.get(i), lp);
        }
        return row;
    }

    private Button button(String label, boolean outlined, Runnable onTap) {
        Button b = new Button(this);
        b.setText(label);
        b.setAllCaps(false);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 17);
        b.setTypeface(weight(600));
        b.setTextColor(AnchorDrop.ON_WATER);
        b.setStateListAnimator(null);
        GradientDrawable shape = new GradientDrawable();
        shape.setCornerRadius(dp(28));
        if (outlined) {
            shape.setColor(Color.argb(56, 255, 255, 255));
            shape.setStroke(Math.round(1.5f * density()), Color.argb(89, 4, 47, 43));
        } else {
            shape.setColor(Color.TRANSPARENT);
        }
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
        long hours = minutes / 60;
        String mins = (minutes % 60) + "m";
        SpannableStringBuilder s = new SpannableStringBuilder();
        if (hours > 0) s.append(hours + "h ");
        int from = s.length();
        s.append(mins);
        s.setSpan(new ForegroundColorSpan(AnchorDrop.ACCENT_DARK), from, s.length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        gap.setText(s);
        gap.setContentDescription(
                (hours > 0 ? hours + " hours " : "") + (minutes % 60) + " minutes");
        if (rail != null) rail.invalidate();
    }

    /** Android's "Remove animations": the drop then skips the drift, bob and bubbles. */
    private boolean reduceMotion() {
        return Settings.Global.getFloat(getContentResolver(),
                Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f;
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

    private static void setColumnWidth(LinearLayout column, int width) {
        for (int i = 0; i < column.getChildCount(); i++) {
            View child = column.getChildAt(i);
            LinearLayout.LayoutParams lp = (LinearLayout.LayoutParams) child.getLayoutParams();
            if (lp.width != width) {
                lp.width = width;
                child.setLayoutParams(lp);
            }
        }
    }

    private LinearLayout.LayoutParams matchWidth(int topMargin) {
        return matchWidthHeight(topMargin, LinearLayout.LayoutParams.WRAP_CONTENT);
    }

    private LinearLayout.LayoutParams matchWidthHeight(int topMargin, int height) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(250), height);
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
     * The gap's rail: a grey track, a black dot at the last log (its time under it) and Sea glass
     * filling to a "now" dot. Full width is four hours, the follow-up nudge.
     */
    static final class RailView extends View {
        private static final long SPAN_MS = 4 * 60 * 60 * 1000L;
        private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint halo = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final long sinceAt;
        private final String sinceLabel;
        private final float density;

        RailView(Context context, long sinceAt) {
            super(context);
            this.sinceAt = sinceAt;
            density = getResources().getDisplayMetrics().density;
            track.setColor(Color.parseColor("#E2E2DE"));
            track.setStrokeWidth(3 * density);
            track.setStrokeCap(Paint.Cap.ROUND);
            fill.setColor(AnchorDrop.WATER);
            fill.setStrokeWidth(3 * density);
            fill.setStrokeCap(Paint.Cap.ROUND);
            halo.setColor(Color.parseColor("#D5F5F1"));
            label.setTextSize(13 * getResources().getDisplayMetrics().scaledDensity);
            label.setTypeface(weight(700));
            label.setTextAlign(Paint.Align.CENTER);
            String pattern = DateFormat.is24HourFormat(context) ? "H:mm" : "h:mm";
            sinceLabel = DateFormat.format(pattern, new Date(sinceAt)).toString();
            setContentDescription("Last log at " + DateFormat.getTimeFormat(context)
                    .format(new Date(sinceAt)));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float lineY = 11.5f * density;
            float from = 0.08f * w;
            float gap = Math.max(0, System.currentTimeMillis() - sinceAt);
            float now = from + 0.84f * w * Math.min(1f, gap / SPAN_MS);
            canvas.drawLine(1.5f * density, lineY, w - 1.5f * density, lineY, track);
            canvas.drawLine(from, lineY, now, lineY, fill);
            dot.setColor(INK);
            canvas.drawCircle(from, lineY, 6.5f * density, dot);
            canvas.drawCircle(now, lineY, 15.5f * density, halo);
            dot.setColor(AnchorDrop.WATER);
            canvas.drawCircle(now, lineY, 9.5f * density, dot);
            float textY = 26 * density - label.ascent();
            label.setColor(INK);
            canvas.drawText(sinceLabel, from, textY, label);
            label.setColor(AnchorDrop.ACCENT_DARK);
            canvas.drawText("now", now, textY, label);
        }
    }

    /** Two down chevrons, the first faint: "pull down". */
    static final class ChevronsView extends View {
        private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float density;

        ChevronsView(Context context) {
            super(context);
            density = getResources().getDisplayMetrics().density;
            stroke.setColor(AnchorDrop.ON_WATER);
            stroke.setStyle(Paint.Style.STROKE);
            stroke.setStrokeWidth(2.2f * 22f / 24f * density);
            stroke.setStrokeCap(Paint.Cap.ROUND);
            stroke.setStrokeJoin(Paint.Join.ROUND);
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float s = 22f / 24f * density;
            stroke.setAlpha(Math.round(255 * 0.45f));
            chevron(canvas, 0, s);
            stroke.setAlpha(255);
            chevron(canvas, 11 * density, s);
        }

        private void chevron(Canvas canvas, float top, float s) {
            canvas.drawLine(6 * s, top + 9 * s, 12 * s, top + 15 * s, stroke);
            canvas.drawLine(12 * s, top + 15 * s, 18 * s, top + 9 * s, stroke);
        }
    }
}
