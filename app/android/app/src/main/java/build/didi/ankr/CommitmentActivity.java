package build.didi.ankr;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.ForegroundColorSpan;
import android.text.style.StyleSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.animation.DecelerateInterpolator;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;


/**
 * A commitment alarm full screen (board screen 2, locked by Didi 2026-12-20): over the lock
 * screen through the full-screen intent, or over other apps. "TIME TO GET READY", the minutes
 * until the commitment, big, and what's spare (or short, in red); the get-ready tasks with their
 * ~times in risk colours; "Swipe to start" (opens the checklist), and "In 5 min" while it still
 * leaves time for every task. "Not starting yet" opens the checklist too, with no time counting
 * (ADR 0052).
 *
 * Opened with {@link CommitmentAlarms#EXTRA_START} (the notification's Start), it starts at once;
 * the same for {@link CommitmentAlarms#EXTRA_NOT_YET}.
 */
public class CommitmentActivity extends Activity {
    private static final long TICK_MS = 15_000;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private FrameLayout root;
    private int insetTop;
    private int insetBottom;
    private SwipeToStart swipe;

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            render();
            handler.postDelayed(this, TICK_MS);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        if (startsNow(getIntent())) return;
        showOverLockScreen();
        root = new FrameLayout(this);
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            int top = topInset(insets);
            int bottom = bottomInset(insets);
            if (top != insetTop || bottom != insetBottom) {
                insetTop = top;
                insetBottom = bottom;
                render();
            }
            return insets;
        });
        setContentView(root);
        drawUnderSystemBars();
        render();
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        if (!startsNow(intent)) render();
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

    private boolean startsNow(Intent intent) {
        if (intent == null) return false;
        if (intent.getBooleanExtra(CommitmentAlarms.EXTRA_NOT_YET, false)) {
            CommitmentAlarms.notYet(this, false);
        } else if (intent.getBooleanExtra(CommitmentAlarms.EXTRA_START, false)) {
            CommitmentAlarms.start(this);
        } else {
            return false;
        }
        finish();
        return true;
    }

    private void render() {
        CommitmentRun run = CommitmentAlarms.run(this);
        if (run == null || run.phase == CommitmentRun.Phase.STARTED
                || run.phase == CommitmentRun.Phase.DONE) {
            finish();
            return;
        }
        // Never redrawn under a finger.
        if (swipe != null && swipe.busy()) return;
        root.removeAllViews();
        try {
            root.addView(screen(run), new FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        } catch (RuntimeException e) {
            CrashLog.save(this, e);
            CommitmentAlarms.log(this, "screen: drawing failed, plain one shown: " + e);
            root.removeAllViews();
            Button start = AlarmViews.button(this, "Start", 17, AlarmViews.ON, AlarmViews.SEA, 14, 0);
            start.setOnClickListener(v -> startChecklist());
            FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT, dp(52), Gravity.CENTER);
            lp.leftMargin = dp(20);
            lp.rightMargin = dp(20);
            root.addView(start, lp);
        }
    }

    private View screen(CommitmentRun run) {
        long now = System.currentTimeMillis();
        int left = CommitmentText.left(run, now);
        int[] minutes = run.taskMinutes();
        int spare = CommitmentText.spare(run, left);

        FrameLayout screen = new FrameLayout(this);
        GradientDrawable sky = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                new int[] {Color.parseColor("#CFF3EE"), Color.parseColor("#F2FBF9"), Color.WHITE});
        screen.setBackground(sky);

        LinearLayout top = new LinearLayout(this);
        top.setOrientation(LinearLayout.VERTICAL);
        top.setPadding(dp(28), insetTop + dp(40), dp(28), 0);
        top.addView(AlarmViews.kick(this,
                run.onlyName() ? run.name().toUpperCase(java.util.Locale.ROOT)
                        : "TIME TO GET READY"));
        LinearLayout big = new LinearLayout(this);
        big.setGravity(Gravity.BOTTOM);
        TextView number = AlarmViews.text(this, 
                String.valueOf(CommitmentText.bigNumber(run, left)), 96, 800, AlarmViews.ON);
        number.setLetterSpacing(-0.03f);
        number.setIncludeFontPadding(false);
        big.addView(number);
        TextView unit = AlarmViews.text(this, 
                "min\n" + CommitmentText.bigUnit(run, left), 22, 700, AlarmViews.ON);
        unit.setPadding(dp(10), 0, 0, dp(12));
        big.addView(unit);
        top.addView(big);
        top.addView(AlarmViews.text(this, spareLine(spare, run), 16, 400, AlarmViews.ON));
        String home = CommitmentBanner.homeBy(this, run);
        if (home != null) {
            top.addView(AlarmViews.text(this, home, 16, 700, AlarmViews.ON), withTop(dp(6)));
        }
        if (minutes.length > 0) top.addView(tasks(run, left), withTop(dp(24)));
        screen.addView(top, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT));

        LinearLayout bottom = new LinearLayout(this);
        bottom.setOrientation(LinearLayout.VERTICAL);
        swipe = new SwipeToStart(this, this::startChecklist);
        bottom.addView(swipe, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(68)));
        LinearLayout others = new LinearLayout(this);
        if (run.phase == CommitmentRun.Phase.RINGING
                && run.canSnooze(now)) {
            addOther(others, "In 5 min", () -> CommitmentAlarms.snooze(this));
        }
        if (!run.onlyName()) {
            addOther(others, CommitmentAlarms.NOT_YET, () -> CommitmentAlarms.notYet(this, false))
                    .setContentDescription(CommitmentAlarms.NOT_YET + ", show my list");
        }
        if (others.getChildCount() > 0) bottom.addView(others, withTop(dp(12)));
        FrameLayout.LayoutParams bottomLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM);
        bottomLp.leftMargin = dp(20);
        bottomLp.rightMargin = dp(20);
        bottomLp.bottomMargin = insetBottom + dp(30);
        screen.addView(bottom, bottomLp);
        return screen;
    }

    /** A quieter choice under Start, sharing its row evenly. */
    private Button addOther(LinearLayout row, String label, Runnable action) {
        Button button = AlarmViews.button(this, label, 15, AlarmViews.ON,
                Color.argb(191, 255, 255, 255), 999, AlarmViews.EDGE);
        button.setOnClickListener(v -> {
            action.run();
            finish();
        });
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, dp(48), 1);
        if (row.getChildCount() > 0) lp.leftMargin = dp(10);
        row.addView(button, lp);
        return button;
    }

    /** "**5 min** to spare · gym at 8:30"; short is red. */
    private CharSequence spareLine(int spare, CommitmentRun run) {
        SpannableStringBuilder s = new SpannableStringBuilder();
        String where = CommitmentBanner.where(this, run);
        String at = where != null ? where
                : run.inLine() + " at " + WakeAlarms.clock(this, run.startAt());
        if (!run.countdown() || run.onlyName()) return s.append(at);
        String head = spare > 0 ? spare + " min" : spare == 0 ? "No time" : -spare + " min short";
        s.append(head);
        s.setSpan(new StyleSpan(android.graphics.Typeface.BOLD), 0, head.length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        if (spare < 0) {
            s.setSpan(new ForegroundColorSpan(CommitmentText.RED), 0, head.length(),
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        } else {
            s.append(" to spare");
        }
        return s.append(" · ").append(at);
    }

    /** The get-ready tasks still to do, the first in bold, each "~N min" in its risk colour. */
    private View tasks(CommitmentRun run, int left) {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(16), dp(6), dp(16), dp(6));
        card.setBackground(AlarmViews.rounded(this, Color.argb(204, 255, 255, 255), 18, 0));
        int[] risks = CommitmentText.risks(run.taskMinutes(), left);
        int i = 0;
        for (CommitmentRun.Task t : run.tasks) {
            if (!t.open()) continue;
            if (i > 0) {
                View line = new View(this);
                line.setBackgroundColor(AlarmViews.LINE);
                card.addView(line, new LinearLayout.LayoutParams(
                        LinearLayout.LayoutParams.MATCH_PARENT, dp(1)));
            }
            LinearLayout row = new LinearLayout(this);
            row.setPadding(0, dp(8), 0, dp(8));
            row.addView(AlarmViews.text(this, t.name, 15, i == 0 ? 800 : 400,
                    AlarmViews.INK), new LinearLayout.LayoutParams(0,
                    LinearLayout.LayoutParams.WRAP_CONTENT, 1));
            int risk = run.countdown() ? risks[i] : CommitmentText.FITS;
            int color = risk == CommitmentText.WONT_FINISH ? CommitmentText.GOLD
                    : risk == CommitmentText.WONT_REACH ? CommitmentText.RED : AlarmViews.MUTED;
            row.addView(AlarmViews.text(this, "~" + t.minutes + " min", 14,
                    risk == CommitmentText.FITS ? 400 : 800, color));
            card.addView(row);
            i++;
        }
        return card;
    }

    private void startChecklist() {
        CommitmentAlarms.start(this);
        finish();
    }

    private LinearLayout.LayoutParams withTop(int margin) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = margin;
        return lp;
    }

    private int dp(float value) {
        return AlarmViews.dp(this, value);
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

    @SuppressWarnings("deprecation")
    private void drawUnderSystemBars() {
        try {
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
                getWindow().getDecorView().setSystemUiVisibility(
                        View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                                | View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR);
            }
        } catch (RuntimeException e) {
            CrashLog.save(this, e);
        }
    }

    /**
     * "Swipe to start": a pale sea track with the knob at its left; drag it most of the way
     * right to start. TalkBack: a double tap ("Start") does the same.
     */
    static final class SwipeToStart extends View {
        private final Runnable onStart;
        private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint knob = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint arrow = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float density;
        private float slide;
        private float downX = -1;
        private boolean done;
        private ValueAnimator animator;

        SwipeToStart(Context context, Runnable onStart) {
            super(context);
            this.onStart = onStart;
            density = context.getResources().getDisplayMetrics().density;
            track.setColor(Color.argb(46, 20, 184, 166));
            edge.setColor(AlarmViews.EDGE);
            edge.setStyle(Paint.Style.STROKE);
            edge.setStrokeWidth(density);
            knob.setColor(AlarmViews.SEA);
            arrow.setColor(AlarmViews.ON);
            arrow.setStyle(Paint.Style.STROKE);
            arrow.setStrokeWidth(2.6f * density);
            arrow.setStrokeCap(Paint.Cap.ROUND);
            arrow.setStrokeJoin(Paint.Join.ROUND);
            label.setColor(AlarmViews.ON);
            label.setTextAlign(Paint.Align.CENTER);
            label.setTypeface(AlarmActivity.weight(800));
            label.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 16,
                    context.getResources().getDisplayMetrics()));
            setFocusable(true);
            setClickable(true);
            setContentDescription("Swipe to start getting ready");
        }

        /** Being dragged, or already sliding home. */
        boolean busy() {
            return downX >= 0 || done;
        }

        private float travel() {
            return getWidth() - getHeight();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float h = getHeight();
            float r = h / 2f;
            RectF box = new RectF(density / 2, density / 2, getWidth() - density / 2,
                    h - density / 2);
            canvas.drawRoundRect(box, r, r, track);
            canvas.drawRoundRect(box, r, r, edge);
            float baseline = h / 2f - (label.descent() + label.ascent()) / 2f;
            canvas.drawText("Swipe to start", getWidth() / 2f, baseline, label);
            float cx = r + slide;
            canvas.drawCircle(cx, r, r - 6 * density, knob);
            Path p = new Path();
            p.moveTo(cx - 3 * density, r - 6 * density);
            p.lineTo(cx + 3 * density, r);
            p.lineTo(cx - 3 * density, r + 6 * density);
            canvas.drawPath(p, arrow);
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (done) return true;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    if (e.getX() > getHeight() + slide) return false;
                    if (animator != null) animator.cancel();
                    downX = e.getX() - slide;
                    getParent().requestDisallowInterceptTouchEvent(true);
                    return true;
                case MotionEvent.ACTION_MOVE:
                    if (downX < 0) return false;
                    slide = Math.max(0, Math.min(travel(), e.getX() - downX));
                    invalidate();
                    return true;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    if (downX < 0) return false;
                    downX = -1;
                    if (slide > travel() * 0.6f) {
                        finishSlide();
                    } else {
                        animateTo(0, null);
                    }
                    return true;
                default:
                    return false;
            }
        }

        @Override
        public boolean performClick() {
            super.performClick();
            if (!done) finishSlide();
            return true;
        }

        @Override
        public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                    AccessibilityNodeInfo.ACTION_CLICK, "Start"));
        }

        private void finishSlide() {
            done = true;
            animateTo(travel(), onStart);
        }

        private void animateTo(float target, Runnable then) {
            if (animator != null) animator.cancel();
            animator = ValueAnimator.ofFloat(slide, target);
            animator.setDuration(250);
            animator.setInterpolator(new DecelerateInterpolator(2f));
            animator.addUpdateListener(a -> {
                slide = (float) a.getAnimatedValue();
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
