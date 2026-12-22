package build.didi.ankr;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.LinearGradient;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.animation.DecelerateInterpolator;
import android.window.OnBackInvokedDispatcher;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONObject;

import java.util.Date;

/**
 * The wake alarm's screen, "First light" (board screen 1, locked by Didi 2026-12-20). Light sky,
 * the time, and cards for what's coming up today (min until the gym, time until breakfast), each
 * with a bar that drains from the planned ring. Slide the sun up over the horizon to stop it; a
 * slide it down into the sea to snooze while the ladder lasts. Each answer is acknowledged on the
 * spot (a check that draws itself, a line, then the screen closes): no page of its own (Didi,
 * 2026-12-22). Five minutes after the slide, "Still up?". Over the lock screen through the
 * full-screen intent, and over other apps.
 *
 * Shows whatever the morning's run is at ({@link WakeRun.Phase}), and follows it: Snooze from the
 * notification closes it, "Still up?" brings it back.
 */
public class WakeActivity extends Activity {
    private static final int ON = Color.parseColor("#042F2B");
    private static final int SEA = Color.parseColor("#14B8A6");
    private static final int SEA_TEXT = Color.parseColor("#0F766E");
    private static final int MUTED = Color.parseColor("#5F5F59");
    private static final int DAY_TEXT = Color.parseColor("#2F4F4B");
    private static final int EDGE = Color.parseColor("#9FDCD3");
    private static final long TICK_MS = 1_000;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private WakeRun.Phase showing;
    private FrameLayout root;
    private int insetTop;
    private int insetBottom;
    /** Live parts of the ringing screen, brought up to date each tick. */
    private TextView time;
    private LinearLayout cards;
    /** An answer is being acknowledged: the screen closes when it ends, whatever the run does. */
    private boolean acknowledging;

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            follow();
            handler.postDelayed(this, TICK_MS);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        try {
            showOverLockScreen();
        } catch (RuntimeException e) {
            CrashLog.save(this, e);
            WakeAlarms.log(this, "screen: lock screen setup failed: " + e);
        }
        root = new FrameLayout(this);
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            int top = topInset(insets);
            int bottom = bottomInset(insets);
            if (top != insetTop || bottom != insetBottom) {
                insetTop = top;
                insetBottom = bottom;
                if (showing != null) render(showing);
            }
            return insets;
        });
        setContentView(root);
        try {
            drawUnderSystemBars();
        } catch (RuntimeException e) {
            CrashLog.save(this, e);
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
        }
        follow();
    }

    @Override
    protected void onNewIntent(android.content.Intent intent) {
        super.onNewIntent(intent);
        follow();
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

    /** Back never stops a ringing alarm; otherwise it closes the screen. */
    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        back();
    }

    private void back() {
        if (showing != WakeRun.Phase.RINGING) finish();
    }

    /** Shows the run's phase; brings the ringing screen's time and cards up to date. */
    private void follow() {
        if (acknowledging) return;
        WakeRun run = WakeAlarms.run(this);
        WakeRun.Phase phase = run == null ? WakeRun.Phase.DONE : run.phase;
        if (phase == WakeRun.Phase.SNOOZED || phase == WakeRun.Phase.DONE
                || phase == WakeRun.Phase.UP) {
            finish();
            return;
        }
        if (phase != showing) {
            showing = phase;
            render(phase);
        } else if (phase == WakeRun.Phase.RINGING) {
            update(run);
        }
    }

    private void render(WakeRun.Phase phase) {
        WakeRun run = WakeAlarms.run(this);
        if (run == null) return;
        root.removeAllViews();
        time = null;
        cards = null;
        try {
            if (phase == WakeRun.Phase.RINGING) {
                root.addView(ringing(run), match());
                update(run);
            } else if (phase == WakeRun.Phase.ASKING) {
                root.addView(check(), match());
            }
        } catch (RuntimeException e) {
            // Never lose the alarm to a drawing bug: log it and show plain buttons.
            CrashLog.save(this, e);
            WakeAlarms.log(this, "screen: drawing failed, plain one shown: " + e);
            root.removeAllViews();
            root.addView(plain(run), match());
        }
    }

    // --- Ringing ---------------------------------------------------------------------------

    private View ringing(WakeRun run) {
        FrameLayout screen = new FrameLayout(this);
        int snooze = run.snoozeMinutes();
        SunSky sky = new SunSky(this, snooze, () -> {
            WakeAlarms.up(this);
            acknowledgeUp();
        }, () -> {
            WakeAlarms.snooze(this);
            WakeRun after = WakeAlarms.run(this);
            acknowledge(false, "Snoozed",
                    after != null && after.nextAt > 0
                            ? "Rings again at " + WakeAlarms.clock(this, after.nextAt) + "."
                            : null);
        });
        screen.addView(sky, match());

        LinearLayout top = new LinearLayout(this);
        top.setOrientation(LinearLayout.VERTICAL);
        top.setPadding(dp(28), insetTop + dp(44), dp(28), 0);
        top.addView(text(run.ring == 0 ? "WAKE UP" : "WAKE UP · RING " + (run.ring + 1), 12,
                700, SEA_TEXT, 0.12f));
        time = text("", 84, 800, ON, -0.03f);
        time.setIncludeFontPadding(false);
        top.addView(time);
        top.addView(text(WakeText.dayLine(this, run, System.currentTimeMillis()), 15, 400, DAY_TEXT, 0));
        cards = new LinearLayout(this);
        cards.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams cardsLp = wrap();
        cardsLp.topMargin = dp(12);
        top.addView(cards, cardsLp);
        screen.addView(top, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT));

        return screen;
    }

    /** The time now and the cards, each tick. */
    private void update(WakeRun run) {
        if (time == null || cards == null) return;
        long now = System.currentTimeMillis();
        boolean h24 = android.text.format.DateFormat.is24HourFormat(this);
        time.setText(android.text.format.DateFormat.format(h24 ? "H:mm" : "h:mm", new Date(now)));
        cards.removeAllViews();
        JSONObject next = WakeText.nextCommitment(this, run, now);
        if (next != null) {
            long at = next.optLong("at");
            cards.addView(card(WakeText.duration(at - now) + " until "
                    + WakeText.inLine(next.optString("name")), 24, at,
                    WakeText.left(run.plannedAt, at, now)));
        }
        long breakfast = WakeText.breakfastAt(run, now);
        if (breakfast > 0) {
            View card = card(WakeText.duration(breakfast - now) + " until breakfast", 20,
                    breakfast, WakeText.left(run.plannedAt, breakfast, now));
            if (cards.getChildCount() > 0) {
                ((LinearLayout.LayoutParams) card.getLayoutParams()).topMargin = dp(10);
            }
            cards.addView(card);
        }
    }

    /** "45 min until gym · 8:30" over a bar. */
    private View card(String title, int size, long at, float left) {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(14), dp(12), dp(14), dp(12));
        card.setBackground(rounded(Color.argb(191, 255, 255, 255), dp(16), 0));
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.BOTTOM);
        TextView name = text(title, size, 800, ON, 0);
        row.addView(name, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        row.addView(text(WakeAlarms.clock(this, at), 13, 400, ON, 0));
        card.addView(row);
        Bar bar = new Bar(this, left);
        LinearLayout.LayoutParams barLp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(8));
        barLp.topMargin = dp(8);
        card.addView(bar, barLp);
        card.setLayoutParams(wrap());
        return card;
    }

    // --- After the slide ---------------------------------------------------------------------

    /** The sun is up: "You're up", and when Ankr checks in. */
    private void acknowledgeUp() {
        WakeRun run = WakeAlarms.run(this);
        String line = null;
        if (run != null && run.upAt > 0) {
            line = "Up at " + WakeAlarms.clock(this, run.upAt) + ".";
            if (run.phase == WakeRun.Phase.UP && run.nextAt > 0) {
                line += " Ankr checks in at " + WakeAlarms.clock(this, run.nextAt) + ".";
            }
        }
        acknowledge(true, "You're up", line);
    }

    /**
     * Acknowledges an answer over whatever shows (a check that draws itself when {@code check},
     * a title, a line), then closes the screen. Read out by TalkBack.
     */
    private void acknowledge(boolean check, String title, String line) {
        acknowledging = true;
        handler.removeCallbacks(tick);
        boolean still = AnchorDrop.reduceMotion(this);
        Ack ack = new Ack(this, check, title, line, still);
        root.addView(ack, match());
        ack.announceForAccessibility(line == null ? title : title + ". " + line);
        handler.postDelayed(this::finish, still ? 1_400 : 1_700);
    }

    private View check() {
        LinearLayout page = page(Color.WHITE, Color.WHITE);
        page.addView(text("STILL UP?", 12, 700, SEA_TEXT, 0.12f));
        page.addView(title("Just checking you didn't drift off."));
        WakeRun run = WakeAlarms.run(this);
        int wait = run == null ? 2 : run.stillUpWaitMinutes;
        page.addView(text("No answer in " + wait + " min and the alarm comes back.", 16, 400,
                MUTED, 0));
        addBottom(page, cta("I'm up", v -> {
            WakeAlarms.stillUp(this);
            WakeRun done = WakeAlarms.run(this);
            acknowledge(true, "Day started", done != null && done.upAt > 0
                    ? "Up at " + WakeAlarms.clock(this, done.upAt) + "." : null);
        }));
        return page;
    }

    /** If the drawn screen fails: the same choices as plain buttons. */
    private View plain(WakeRun run) {
        LinearLayout page = page(Color.WHITE, Color.WHITE);
        if (run.phase == WakeRun.Phase.ASKING) {
            page.addView(title("Still up?"));
            addBottom(page, cta("I'm up", v -> {
                WakeAlarms.stillUp(this);
                finish();
            }));
            return page;
        }
        page.addView(title("Wake up"));
        LinearLayout buttons = new LinearLayout(this);
        buttons.setOrientation(LinearLayout.VERTICAL);
        buttons.addView(cta("I'm up", v -> {
            WakeAlarms.up(this);
            follow();
        }));
        if (run.snoozeMinutes() > 0) {
            Button snooze = pill("Snooze · " + run.snoozeMinutes() + " min");
            snooze.setOnClickListener(v -> {
                WakeAlarms.snooze(this);
                finish();
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, dp(52));
            lp.topMargin = dp(10);
            buttons.addView(snooze, lp);
        }
        addBottom(page, buttons);
        return page;
    }

    // --- Pieces --------------------------------------------------------------------------------

    private LinearLayout page(int top, int bottom) {
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        page.setPadding(dp(28), insetTop + dp(60), dp(28), insetBottom + dp(28));
        page.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                new int[] {top, bottom}));
        return page;
    }

    private void addBottom(LinearLayout page, View view) {
        View space = new View(this);
        page.addView(space, new LinearLayout.LayoutParams(1, 0, 1));
        page.addView(view, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));
    }

    private TextView title(String s) {
        TextView t = text(s, 36, 800, Color.parseColor("#0D0D0D"), -0.01f);
        t.setLineSpacing(0, 1.05f);
        t.setPadding(0, dp(12), 0, dp(12));
        return t;
    }

    private Button cta(String label, View.OnClickListener click) {
        Button b = button(label, 17, ON);
        b.setBackground(rounded(SEA, dp(14), 0));
        b.setMinHeight(dp(52));
        b.setOnClickListener(click);
        return b;
    }

    /** The light pill button on the sky (Snooze). */
    private Button pill(String label) {
        Button b = button(label, 16, ON);
        b.setBackground(rounded(Color.argb(191, 255, 255, 255), dp(999), EDGE));
        return b;
    }

    private Button button(String label, int sp, int color) {
        Button b = new Button(this);
        b.setText(label);
        b.setAllCaps(false);
        b.setTextColor(color);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        b.setTypeface(AlarmActivity.weight(800));
        b.setStateListAnimator(null);
        return b;
    }

    private TextView text(String s, float sp, int weight, int color, float spacing) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTypeface(AlarmActivity.weight(weight));
        t.setTextColor(color);
        if (spacing != 0) t.setLetterSpacing(spacing);
        t.setFontFeatureSettings("tnum");
        return t;
    }

    private GradientDrawable rounded(int fill, int radius, int stroke) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(fill);
        d.setCornerRadius(radius);
        if (stroke != 0) d.setStroke(dp(1), stroke);
        return d;
    }

    private static FrameLayout.LayoutParams match() {
        return new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT);
    }

    private static LinearLayout.LayoutParams wrap() {
        return new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    @SuppressWarnings("deprecation")
    private static int topInset(WindowInsets insets) {
        return insets.getSystemWindowInsetTop();
    }

    @SuppressWarnings("deprecation")
    private static int bottomInset(WindowInsets insets) {
        return insets.getSystemWindowInsetBottom();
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

    /** After setContentView, as AlarmActivity learned: before it there is no decor view. */
    @SuppressWarnings("deprecation")
    private void drawUnderSystemBars() {
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            getWindow().setDecorFitsSystemWindows(false);
            WindowInsetsController bars = getWindow().getInsetsController();
            if (bars != null) {
                int light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                        | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                bars.setSystemBarsAppearance(light, light);
            }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    | View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR);
        }
    }

    /** A card's time bar: dark ink on pale sea, full at the planned ring. */
    static final class Bar extends View {
        private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float left;

        Bar(Context context, float left) {
            super(context);
            this.left = left;
            track.setColor(Color.parseColor("#C9ECE7"));
            fill.setColor(ON);
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float r = getHeight() / 2f;
            canvas.drawRoundRect(new RectF(0, 0, getWidth(), getHeight()), r, r, track);
            if (left > 0) {
                canvas.drawRoundRect(new RectF(0, 0, getWidth() * left, getHeight()), r, r, fill);
            }
        }
    }

    /**
     * The sky, the sea and the sun. Drag the sun up over the horizon; most of the way, and it
     * rises the rest and the alarm stops. The sky lightens as it rises. TalkBack: a double tap
     * ("I'm up") does the same.
     */
    /**
     * The sun on the horizon, moved only by swiping (Didi, 2026-12-21: no buttons): up over the
     * horizon to stop the alarm, down into the sea to snooze while the ladder lasts.
     */
    /**
     * The acknowledgement: the screen fades to white, a sea circle pops in and its check draws
     * itself, then the title and line. Still under reduced motion.
     */
    static final class Ack extends View {
        private final Paint scrim = new Paint();
        private final Paint circle = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint tick = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint big = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint small = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final boolean check;
        private final String title;
        private final String line;
        private final float density;
        private float t;

        Ack(Context context, boolean check, String title, String line, boolean still) {
            super(context);
            this.check = check;
            this.title = title;
            this.line = line;
            density = context.getResources().getDisplayMetrics().density;
            scrim.setColor(Color.WHITE);
            circle.setColor(SEA);
            tick.setColor(Color.WHITE);
            tick.setStyle(Paint.Style.STROKE);
            tick.setStrokeWidth(5 * density);
            tick.setStrokeCap(Paint.Cap.ROUND);
            tick.setStrokeJoin(Paint.Join.ROUND);
            float sp = context.getResources().getDisplayMetrics().scaledDensity;
            big.setColor(ON);
            big.setTextAlign(Paint.Align.CENTER);
            big.setTypeface(AlarmActivity.weight(800));
            big.setTextSize(30 * sp);
            small.setColor(MUTED);
            small.setTextAlign(Paint.Align.CENTER);
            small.setTypeface(AlarmActivity.weight(400));
            small.setTextSize(16 * sp);
            setClickable(true); // The screen under it takes no more touches.
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
            if (still) {
                t = 1;
                return;
            }
            ValueAnimator a = ValueAnimator.ofFloat(0, 1);
            a.setDuration(700);
            a.setInterpolator(new DecelerateInterpolator(1.5f));
            a.addUpdateListener(v -> {
                t = (float) v.getAnimatedValue();
                invalidate();
            });
            a.start();
        }

        private static float part(float t, float from, float to) {
            return Math.max(0, Math.min(1, (t - from) / (to - from)));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float cx = w / 2f;
            float cy = getHeight() * 0.42f;
            scrim.setAlpha(Math.round(240 * part(t, 0, 0.35f)));
            canvas.drawRect(0, 0, w, getHeight(), scrim);
            float textTop = cy;
            if (check) {
                float pop = part(t, 0.1f, 0.55f);
                float r = 44 * density * (0.95f + 0.05f * pop);
                circle.setAlpha(Math.round(255 * pop));
                canvas.drawCircle(cx, cy, r, circle);
                float draw = part(t, 0.45f, 1f);
                if (draw > 0) {
                    float s = density;
                    float x0 = cx - 17 * s, y0 = cy + 1 * s;
                    float x1 = cx - 5 * s, y1 = cy + 13 * s;
                    float x2 = cx + 19 * s, y2 = cy - 12 * s;
                    float first = Math.min(1, draw / 0.4f);
                    canvas.drawLine(x0, y0, x0 + (x1 - x0) * first, y0 + (y1 - y0) * first, tick);
                    if (draw > 0.4f) {
                        float second = (draw - 0.4f) / 0.6f;
                        canvas.drawLine(x1, y1, x1 + (x2 - x1) * second,
                                y1 + (y2 - y1) * second, tick);
                    }
                }
                textTop = cy + r + 52 * density;
            }
            float words = part(t, check ? 0.35f : 0.15f, check ? 0.8f : 0.6f);
            big.setAlpha(Math.round(255 * words));
            small.setAlpha(Math.round(255 * words));
            float rise = (1 - words) * 8 * density;
            canvas.drawText(title, cx, textTop + rise, big);
            if (line != null) {
                drawWrapped(canvas, line, cx, textTop + rise + 34 * density, w - 56 * density);
            }
        }

        /** The line, wrapped on words to fit {@code width}. */
        private void drawWrapped(Canvas canvas, String text, float cx, float y, float width) {
            StringBuilder row = new StringBuilder();
            for (String word : text.split(" ")) {
                String next = row.length() == 0 ? word : row + " " + word;
                if (small.measureText(next) > width && row.length() > 0) {
                    canvas.drawText(row.toString(), cx, y, small);
                    y += 22 * density;
                    row = new StringBuilder(word);
                } else {
                    row = new StringBuilder(next);
                }
            }
            if (row.length() > 0) canvas.drawText(row.toString(), cx, y, small);
        }
    }

    static final class SunSky extends View {
        private final Runnable onUp;
        private final Runnable onSnooze;
        private final int snoozeMinutes;
        private final Paint hint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint sky = new Paint();
        private final Paint glow = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint sun = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint sea = new Paint();
        private final Paint edge = new Paint();
        private final Paint chevron = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float density;
        private float lift;
        private float downY = -1;
        private float downLift;
        private boolean done;
        private ValueAnimator animator;

        SunSky(Context context, int snoozeMinutes, Runnable onUp, Runnable onSnooze) {
            super(context);
            this.onUp = onUp;
            this.onSnooze = onSnooze;
            this.snoozeMinutes = snoozeMinutes;
            density = context.getResources().getDisplayMetrics().density;
            sun.setColor(SEA);
            sea.setColor(Color.parseColor("#F3FBFA"));
            edge.setColor(EDGE);
            chevron.setColor(ON);
            chevron.setStyle(Paint.Style.STROKE);
            chevron.setStrokeWidth(2.6f * density);
            chevron.setStrokeCap(Paint.Cap.ROUND);
            chevron.setStrokeJoin(Paint.Join.ROUND);
            label.setColor(ON);
            label.setTextAlign(Paint.Align.CENTER);
            label.setTypeface(AlarmActivity.weight(700));
            label.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 16,
                    context.getResources().getDisplayMetrics()));
            hint.setColor(MUTED);
            hint.setTextAlign(Paint.Align.CENTER);
            hint.setTypeface(AlarmActivity.weight(500));
            hint.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 14,
                    context.getResources().getDisplayMetrics()));
            setFocusable(true);
            setClickable(true);
            setContentDescription(snoozeMinutes > 0
                    ? "Sun on the horizon. Slide it up to stop the alarm, or down to snooze "
                            + snoozeMinutes + " minutes."
                    : "Sun on the horizon. Slide it up to stop the alarm.");
        }

        /** How far the sun can sink: well under the sea. 0 once snoozing is over. */
        private float sink() {
            return snoozeMinutes > 0 ? 2 * radius() + 40 * density : 0;
        }

        /** How far down a slide has to go to snooze: the sun's top at the horizon. */
        private float snoozeAt() {
            return radius() - 15 * density;
        }

        private float horizon() {
            return getHeight() * 0.70f;
        }

        private float path() {
            return getHeight() * 0.39f;
        }

        private float radius() {
            return 85 * density;
        }

        private float centerY() {
            return horizon() + 15 * density - lift;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float hz = horizon();
            float k = path() > 0 ? lift / path() : 0;
            sky.setShader(new LinearGradient(0, 0, 0, hz,
                    Color.rgb(Math.round(200 + k * 55), Math.round(232 + k * 23),
                            Math.round(228 + k * 27)),
                    Color.rgb(Math.round(150 + k * 90), Math.round(222 + k * 28),
                            Math.round(212 + k * 33)),
                    Shader.TileMode.CLAMP));
            canvas.drawRect(0, 0, w, hz, sky);
            float cx = w / 2f;
            float cy = centerY();
            float r = radius();
            float halo = r + 80 * density;
            glow.setShader(new RadialGradient(cx, cy, halo,
                    new int[] {Color.argb(64, 20, 184, 166), Color.argb(0, 20, 184, 166)},
                    new float[] {r / halo, 1f}, Shader.TileMode.CLAMP));
            canvas.drawCircle(cx, cy, halo, glow);
            canvas.drawCircle(cx, cy, r, sun);
            // Two chevrons at the top of the sun: up.
            float top = cy - r + 22 * density;
            float s = density;
            Path p = new Path();
            p.moveTo(cx - 9 * s, top + 18 * s);
            p.lineTo(cx, top + 9 * s);
            p.lineTo(cx + 9 * s, top + 18 * s);
            p.moveTo(cx - 9 * s, top + 32 * s);
            p.lineTo(cx, top + 23 * s);
            p.lineTo(cx + 9 * s, top + 32 * s);
            if (snooze()) {
                // Two chevrons just above the horizon: down.
                float low = Math.min(cy + r, hz) - 36 * s;
                p.moveTo(cx - 9 * s, low);
                p.lineTo(cx, low + 9 * s);
                p.lineTo(cx + 9 * s, low);
                p.moveTo(cx - 9 * s, low + 14 * s);
                p.lineTo(cx, low + 23 * s);
                p.lineTo(cx + 9 * s, low + 14 * s);
            }
            canvas.drawPath(p, chevron);
            canvas.drawRect(0, hz, w, getHeight(), sea);
            canvas.drawRect(0, hz, w, hz + 2 * density, edge);
            canvas.drawText("Slide the sun up · I'm up", cx, hz + 66 * density, label);
            if (snooze()) {
                canvas.drawText("Slide it down · Snooze " + snoozeMinutes + " min", cx,
                        hz + 94 * density, hint);
            }
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (done) return true;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: {
                    float dx = e.getX() - getWidth() / 2f;
                    float dy = e.getY() - centerY();
                    float reach = radius() + 16 * density;
                    if (dx * dx + dy * dy > reach * reach) return false;
                    if (animator != null) animator.cancel();
                    downY = e.getY();
                    downLift = lift;
                    getParent().requestDisallowInterceptTouchEvent(true);
                    return true;
                }
                case MotionEvent.ACTION_MOVE:
                    if (downY < 0) return false;
                    lift = Math.max(-sink(), Math.min(path(), downLift + downY - e.getY()));
                    invalidate();
                    return true;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    if (downY < 0) return false;
                    downY = -1;
                    if (lift >= path() * 0.9f) {
                        rise();
                    } else if (snooze() && lift <= -snoozeAt()) {
                        set();
                    } else {
                        animateTo(0, 350, null);
                    }
                    return true;
                default:
                    return false;
            }
        }

        @Override
        public boolean performClick() {
            super.performClick();
            if (!done) rise();
            return true;
        }

        @Override
        public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                    AccessibilityNodeInfo.ACTION_CLICK, "I'm up"));
            if (snooze()) {
                info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                        R.id.wake_snooze, "Snooze " + snoozeMinutes + " minutes"));
            }
        }

        @Override
        public boolean performAccessibilityAction(int action, android.os.Bundle args) {
            if (action == R.id.wake_snooze && snooze() && !done) {
                set();
                return true;
            }
            return super.performAccessibilityAction(action, args);
        }

        private boolean snooze() {
            return snoozeMinutes > 0;
        }

        private void rise() {
            done = true;
            animateTo(path(), 250, onUp);
        }

        /** Down into the sea, slowly enough to watch it go and the sky dim: snooze. */
        private void set() {
            done = true;
            animateTo(-sink(), 650, onSnooze);
        }

        private void animateTo(float target, long ms, Runnable then) {
            if (animator != null) animator.cancel();
            animator = ValueAnimator.ofFloat(lift, target);
            animator.setDuration(ms);
            animator.setInterpolator(new DecelerateInterpolator(2f));
            animator.addUpdateListener(a -> {
                lift = (float) a.getAnimatedValue();
                invalidate();
            });
            if (then != null) {
                animator.addListener(new android.animation.AnimatorListenerAdapter() {
                    @Override
                    public void onAnimationEnd(android.animation.Animator a) {
                        then.run();
                    }
                });
            }
            animator.start();
        }
    }
}
