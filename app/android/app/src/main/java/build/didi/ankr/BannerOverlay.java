package build.didi.ankr;

import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.ValueAnimator;
import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewTreeObserver;
import android.view.ViewOutlineProvider;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.animation.DecelerateInterpolator;
import android.view.animation.OvershootInterpolator;
import android.view.animation.PathInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.List;

/**
 * The large banner (spec section 3, board P_Nudge "In use", design F; locked by Didi 2026-12-17):
 * an alarm nudge while the phone is in use, drawn over the app Didi is in ("Display over other
 * apps"). It replaces Android's pop-up.
 *
 * A white card over the dimmed app: "Ankr · now", the title, the live gap and "since breakfast".
 * Sea glass water fills its lower part, with a slowly drifting wave. A rope hangs from the card's
 * top edge to the anchor knob, with a knot for each log today (spaced by time; the anchor is now),
 * "Drop anchor to log" beside it and a bobbing down arrow under it.
 *
 * - Drag down anywhere on the banner: the rope stretches (harder the further), the water rises.
 *   Let go past the log point and the water floods the screen, then Log food opens. Before it,
 *   the anchor snaps back with a small overshoot.
 * - Swipe up or sideways: snooze.
 * - A tap does nothing, and there is no way to dismiss it without acting.
 *
 * Reduce motion: no drift, bob or bubbles. TalkBack: the banner offers Log food and Snooze.
 * One banner at a time; a new nudge, a log, a snooze or Ankr opening takes it away.
 */
final class BannerOverlay {
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static BannerView showing;

    private BannerOverlay() {}

    /** How long after its first frame the banner's surface takes to show on screen. */
    private static final long SHOW_SETTLE_MS = 500;
    /** The most the alarm waits for the banner's first frame before letting go anyway. */
    private static final long SHOW_LIMIT_MS = 5_000;

    /**
     * Shows the banner for {@code nudge}, replacing any. Safe from any thread. {@code shown} runs
     * once the banner is on screen (or failed, or {@link #SHOW_LIMIT_MS} passed). Until then the
     * caller keeps the app awake: once a window over other apps is on screen, Android counts the
     * app as in use and no longer freezes it, but a frozen app never draws that first frame.
     */
    static void show(Context context, Nudge nudge, int snoozeMinutes, List<Long> logs,
            Runnable shown) {
        Context app = context.getApplicationContext();
        List<Long> knots = new ArrayList<>(logs);
        MAIN.postDelayed(shown, SHOW_LIMIT_MS);
        MAIN.post(() -> {
            try {
                removeNow(app);
                BannerView view = new BannerView(app, nudge, snoozeMinutes, knots);
                long added = SystemClock.uptimeMillis();
                whenDrawn(view, () -> {
                    new NudgeStore(app).saveLink("banner drawn ("
                            + (SystemClock.uptimeMillis() - added) + " ms)");
                    MAIN.removeCallbacks(shown);
                    MAIN.postDelayed(shown, SHOW_SETTLE_MS);
                });
                app.getSystemService(WindowManager.class).addView(view, params());
                showing = view;
                AlarmViews.lightScreen(app, "ankr:nudge-banner");
            } catch (RuntimeException e) {
                // No permission any more, or the window was refused: the notification still rang.
                CrashLog.save(app, e);
                new NudgeStore(app).saveLink("banner failed: " + e);
                MAIN.removeCallbacks(shown);
                shown.run();
            }
        });
    }

    /** Runs {@code then} once, after {@code view}'s first frame is drawn. */
    private static void whenDrawn(View view, Runnable then) {
        ViewTreeObserver.OnDrawListener[] listener = new ViewTreeObserver.OnDrawListener[1];
        listener[0] = () -> {
            then.run();
            // Listeners can't be removed while the draw is running them.
            MAIN.post(() -> {
                ViewTreeObserver observer = view.getViewTreeObserver();
                if (observer.isAlive()) observer.removeOnDrawListener(listener[0]);
            });
        };
        view.getViewTreeObserver().addOnDrawListener(listener[0]);
    }

    static boolean isShowing() {
        return showing != null;
    }

    /** Takes the banner away, if one shows. Safe from any thread. */
    static void hide(Context context) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> removeNow(app));
    }

    private static void removeNow(Context app) {
        if (showing == null) return;
        BannerView view = showing;
        showing = null;
        view.stop();
        try {
            app.getSystemService(WindowManager.class).removeView(view);
        } catch (RuntimeException ignored) {
            // Already gone.
        }
    }

    @SuppressWarnings("deprecation")
    private static WindowManager.LayoutParams params() {
        int type = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
                type,
                // Not focusable: the keyboard and Back stay with the app underneath. Every touch
                // on the overlay is the banner's, so the app can't be used until Didi acts.
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.setTitle("Ankr nudge");
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            lp.layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) lp.setFitInsetsTypes(0);
        return lp;
    }

    /** The whole overlay: the dim, the card, and the scene drawn over it. */
    @SuppressLint("ViewConstructor")
    static final class BannerView extends FrameLayout {
        private static final int DIM = Color.argb(71, 13, 13, 13);
        private static final int INK = Color.parseColor("#0D0D0D");
        private static final int MUTED = Color.parseColor("#6B6B65");
        private static final long TICK_MS = 15_000;
        /** The wave drifts one card width every 9 s. */
        private static final long DRIFT_MS = 9_000;
        private static final long BOB_MS = 1_400;

        private final Nudge nudge;
        private final int snoozeMinutes;
        private final List<Long> logs;
        private final float density;
        private final boolean reduceMotion;
        private final long start = SystemClock.uptimeMillis();
        private final LinearLayout card;
        private final LinearLayout words;
        private final TextView gap;
        private final TextView hint;
        private final Scene scene;
        private final Runnable tick = new Runnable() {
            @Override
            public void run() {
                updateGap();
                postDelayed(this, TICK_MS);
            }
        };

        private int top;
        /** How far the anchor is pulled, px (after the rope's stretch). */
        private float pull;
        /** 0 to 1: the water flooding the screen after a drop. */
        private float flood;
        private long floodStart;
        private boolean done;
        private ValueAnimator animator;

        BannerView(Context context, Nudge nudge, int snoozeMinutes, List<Long> logs) {
            super(context);
            this.nudge = nudge;
            this.snoozeMinutes = snoozeMinutes;
            this.logs = logs;
            density = getResources().getDisplayMetrics().density;
            reduceMotion = AnchorDrop.reduceMotion(context);
            setBackgroundColor(DIM);
            setClipChildren(false);

            card = new LinearLayout(context);
            card.setOrientation(LinearLayout.VERTICAL);
            GradientDrawable white = new GradientDrawable();
            white.setColor(Color.WHITE);
            white.setCornerRadius(dp(26));
            card.setBackground(white);
            card.setElevation(dp(12));
            card.setClipToOutline(true);
            card.setOutlineProvider(new ViewOutlineProvider() {
                @Override
                public void getOutline(View view, Outline outline) {
                    outline.setRoundRect(0, 0, view.getWidth(), view.getHeight(), dp(26));
                }
            });
            words = new LinearLayout(context);
            words.setOrientation(LinearLayout.VERTICAL);
            words.setPadding(dp(18), dp(16), dp(18), dp(14));
            LinearLayout header = new LinearLayout(context);
            header.setGravity(Gravity.CENTER_VERTICAL);
            ImageView mark = new ImageView(context);
            Drawable anchor = context.getDrawable(R.drawable.ic_nudge).mutate();
            anchor.setTint(MUTED);
            mark.setImageDrawable(anchor);
            header.addView(mark, new LinearLayout.LayoutParams(dp(14), dp(14)));
            TextView now = text("Ankr · now", 11.5f, 600, MUTED);
            now.setPadding(dp(6), 0, 0, 0);
            header.addView(now);
            words.addView(header);
            words.addView(text(nudge.title, 20, 800, INK), gapAbove(4));
            if (nudge.hasSince()) {
                gap = text("", 44, 800, INK);
                gap.setLetterSpacing(-0.02f);
                gap.setIncludeFontPadding(false);
                gap.setSingleLine(true);
                words.addView(gap, gapAbove(4));
                words.addView(text("since " + nudge.sinceName.toLowerCase(java.util.Locale.ROOT),
                        14, 400, MUTED), gapAbove(4));
            } else {
                gap = null;
                TextView body = text(nudge.body, 14, 400, MUTED);
                body.setMaxLines(3);
                body.setEllipsize(TextUtils.TruncateAt.END);
                words.addView(body, gapAbove(4));
            }
            card.addView(words, new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));
            // The water's own room under the words.
            card.addView(new View(context), new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT, dp(112)));
            LayoutParams cardLp = new LayoutParams(LayoutParams.MATCH_PARENT,
                    LayoutParams.WRAP_CONTENT, Gravity.TOP);
            cardLp.leftMargin = dp(8);
            cardLp.rightMargin = dp(8);
            addView(card, cardLp);

            hint = text("Swipe up or sideways to snooze "
                    + NudgeAlarms.label(Nudge.SNOOZE, snoozeMinutes).substring(3), 12, 600,
                    Color.WHITE);
            hint.setShadowLayer(3 * density, 0, density, Color.argb(128, 0, 0, 0));
            hint.setGravity(Gravity.CENTER_HORIZONTAL);
            hint.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
            addView(hint, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT,
                    Gravity.TOP));

            scene = new Scene(context);
            scene.setElevation(dp(13));
            scene.setOutlineProvider(null);
            addView(scene, new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));

            setOnApplyWindowInsetsListener((v, insets) -> {
                int status = statusBar(insets);
                if (status != top) {
                    top = status;
                    cardLp.topMargin = top + dp(4);
                    card.setLayoutParams(cardLp);
                }
                return insets;
            });
            card.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
                LayoutParams lp = (LayoutParams) hint.getLayoutParams();
                int hintTop = b + dp(50);
                if (lp.topMargin != hintTop) {
                    lp.topMargin = hintTop;
                    v.post(() -> hint.setLayoutParams(lp));
                }
            });
            setContentDescription(nudge.title + ". "
                    + NudgeAlarms.gapText(nudge, System.currentTimeMillis())
                    + ". Drop the anchor to log food, or swipe to snooze.");
            setAccessibilityDelegate(new AccessibilityDelegate() {
                @Override
                public void onInitializeAccessibilityNodeInfo(View host,
                        AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                            R_LOG, "Log food"));
                    info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                            R_SNOOZE, NudgeAlarms.label(Nudge.SNOOZE, snoozeMinutes)));
                }

                @Override
                public boolean performAccessibilityAction(View host, int action, Bundle args) {
                    if (action == R_LOG) {
                        drop();
                        return true;
                    }
                    if (action == R_SNOOZE) {
                        snooze();
                        return true;
                    }
                    return super.performAccessibilityAction(host, action, args);
                }
            });
            updateGap();
        }

        // Ids for TalkBack's actions (any ids not Android's own).
        private static final int R_LOG = 0x7f0a0101;
        private static final int R_SNOOZE = 0x7f0a0102;

        @Override
        protected void onAttachedToWindow() {
            super.onAttachedToWindow();
            post(tick);
            // Slides down from the top, the app dims. Driven frame by frame, not by an animator:
            // Android pauses an app's animators while its own screens are in the background,
            // and a banner over another app then sat invisible (alpha 0, above the top) until a
            // touch woke them. A last step puts it in place even if no frame comes.
            if (reduceMotion) {
                setAlpha(1);
                card.setTranslationY(0);
                return;
            }
            setAlpha(0);
            card.setTranslationY(-dp(320));
            PathInterpolator ease = new PathInterpolator(0.23f, 1f, 0.32f, 1f);
            long start = SystemClock.uptimeMillis();
            Choreographer.FrameCallback[] step = new Choreographer.FrameCallback[1];
            step[0] = frameNanos -> {
                if (!isAttachedToWindow() || done || mode != UNDECIDED) return;
                long t = SystemClock.uptimeMillis() - start;
                setAlpha(Math.min(1f, t / 250f));
                card.setTranslationY(-dp(320) * (1 - ease.getInterpolation(Math.min(1f, t / 340f))));
                scene.invalidate();
                if (t < 340) Choreographer.getInstance().postFrameCallback(step[0]);
            };
            Choreographer.getInstance().postFrameCallback(step[0]);
            MAIN.postDelayed(() -> {
                if (!isAttachedToWindow() || done || mode != UNDECIDED) return;
                setAlpha(1);
                card.setTranslationY(0);
                scene.invalidate();
            }, 600);
        }

        void stop() {
            removeCallbacks(tick);
            if (animator != null) animator.cancel();
        }

        private void updateGap() {
            if (gap != null) gap.setText(NudgeAlarms.gap(nudge.sinceAt, System.currentTimeMillis()));
            scene.invalidate();
        }

        // Touch: one gesture, its direction decided after 6 dp.

        private static final int UNDECIDED = 0;
        private static final int PULLING = 1;
        private static final int SWIPING = 2;
        private int mode;
        private float downX;
        private float downY;
        private boolean onBanner;

        @SuppressLint("ClickableViewAccessibility")
        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (done) return true;
            float dx = e.getRawX() - downX;
            float dy = e.getRawY() - downY;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downX = e.getRawX();
                    downY = e.getRawY();
                    mode = UNDECIDED;
                    // On the card, or on the anchor and rope hanging below it.
                    onBanner = e.getY() <= card.getBottom() + dp(8)
                            || scene.knobHit(e.getX(), e.getY());
                    if (animator != null) animator.cancel();
                    return true;
                case MotionEvent.ACTION_MOVE:
                    if (!onBanner) return true;
                    if (mode == UNDECIDED && Math.hypot(dx, dy) > dp(6)) {
                        mode = dy > 0 && dy > Math.abs(dx) ? PULLING : SWIPING;
                    }
                    if (mode == PULLING) {
                        setPull(stretch(Math.max(0, dy)));
                    } else if (mode == SWIPING) {
                        boolean sideways = Math.abs(dx) > Math.abs(dy);
                        card.setTranslationX(sideways ? dx : 0);
                        card.setTranslationY(sideways ? 0 : Math.min(0, dy));
                        scene.invalidate();
                    }
                    return true;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    boolean up = e.getActionMasked() == MotionEvent.ACTION_UP;
                    if (mode == PULLING) {
                        if (up && dy > dp(70)) {
                            drop();
                        } else {
                            springBack();
                        }
                    } else if (mode == SWIPING) {
                        boolean side = Math.abs(dx) > dp(70) && Math.abs(dx) > Math.abs(dy);
                        boolean upward = dy < -dp(45) && Math.abs(dy) >= Math.abs(dx);
                        if (up && (side || upward)) {
                            flyOff(side ? Math.signum(dx) * getWidth() : 0,
                                    upward ? -(card.getBottom() + dp(40)) : 0);
                        } else {
                            card.animate().translationX(0).translationY(0).setDuration(260)
                                    .setInterpolator(new DecelerateInterpolator())
                                    .setUpdateListener(a -> scene.invalidate()).start();
                        }
                    }
                    mode = UNDECIDED;
                    return true;
                default:
                    return true;
            }
        }

        /** The rope's elastic stretch: the further you pull, the harder it gets. */
        private float stretch(float dy) {
            float k = dp(170);
            return (float) (k * (1 - Math.exp(-dy / k)));
        }

        private void setPull(float value) {
            pull = value;
            float fade = Math.max(0, 1 - pull / dp(45));
            hint.setAlpha(fade);
            scene.invalidate();
        }

        private void springBack() {
            tween(pull, 0, reduceMotion ? 0 : 550, new OvershootInterpolator(1.5f),
                    this::setPull, null);
        }

        private void flyOff(float x, float y) {
            done = true;
            card.animate().translationX(x).translationY(y).setDuration(260)
                    .setInterpolator(new PathInterpolator(0.23f, 1f, 0.32f, 1f))
                    .setUpdateListener(a -> scene.invalidate())
                    .withEndAction(this::snooze).start();
        }

        private void snooze() {
            done = true;
            NudgeAlarms.snooze(getContext(), nudge);
        }

        /** Drops the anchor: the water floods the screen, bubbles rise, then Log food opens. */
        private void drop() {
            if (flood > 0) return;
            done = true;
            hint.setAlpha(0);
            floodStart = SystemClock.uptimeMillis();
            tween(pull, Math.max(pull, dp(150)), reduceMotion ? 0 : 500,
                    new PathInterpolator(0.23f, 1f, 0.32f, 1f), this::setPull, null);
            ValueAnimator rise = ValueAnimator.ofFloat(0, 1);
            rise.setDuration(reduceMotion ? 180 : 700);
            rise.setStartDelay(reduceMotion ? 0 : 30);
            rise.setInterpolator(new PathInterpolator(0.77f, 0f, 0.175f, 1f));
            rise.addUpdateListener(a -> {
                flood = (float) a.getAnimatedValue();
                scene.invalidate();
            });
            rise.start();
            postDelayed(this::openLogFood, reduceMotion ? 250 : 950);
        }

        private void openLogFood() {
            Context context = getContext();
            new NudgeStore(context).saveLink("dropped the anchor on the banner: log food");
            context.startActivity(AppLinks.open(context, AppLinks.page(context, "/add")));
            // Stay a moment, so the water hands over to Log food rather than flashing the app.
            postDelayed(() -> hide(context), 600);
        }

        private void tween(float from, float to, long ms, android.animation.TimeInterpolator
                interpolator, FloatSink sink, Runnable end) {
            if (animator != null) animator.cancel();
            animator = ValueAnimator.ofFloat(from, to);
            animator.setDuration(ms);
            animator.setInterpolator(interpolator);
            animator.addUpdateListener(a -> sink.set((float) a.getAnimatedValue()));
            if (end != null) {
                animator.addListener(new AnimatorListenerAdapter() {
                    @Override
                    public void onAnimationEnd(Animator animation) {
                        end.run();
                    }
                });
            }
            animator.start();
        }

        private interface FloatSink {
            void set(float value);
        }

        // Helpers.

        private TextView text(String value, float sp, int weight, int color) {
            TextView t = new TextView(getContext());
            t.setText(value);
            t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
            t.setTypeface(AlarmActivity.weight(weight));
            t.setTextColor(color);
            return t;
        }

        private LinearLayout.LayoutParams gapAbove(int top) {
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.topMargin = dp(top);
            return lp;
        }

        private int dp(float value) {
            return Math.round(value * density);
        }

        @SuppressWarnings("deprecation")
        private static int statusBar(WindowInsets insets) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                return insets.getInsets(WindowInsets.Type.statusBars()).top;
            }
            return insets.getSystemWindowInsetTop();
        }

        /**
         * Everything drawn over the card: its water, the rope with its knots, the anchor knob,
         * the label and the arrow, and at the end the flood and its bubbles. Takes no touches.
         */
        private final class Scene extends View {
            private final Paint water = new Paint(Paint.ANTI_ALIAS_FLAG);
            private final Paint ink = new Paint(Paint.ANTI_ALIAS_FLAG);
            private final Paint white = new Paint(Paint.ANTI_ALIAS_FLAG);
            private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
            private final Paint shadow = new Paint(Paint.ANTI_ALIAS_FLAG);
            private final Path wave = new Path();
            private final Path clip = new Path();
            private final RectF rect = new RectF();
            private final Drawable anchor;
            private final AnchorDrop.Chevrons chevrons;

            Scene(Context context) {
                super(context);
                water.setColor(AnchorDrop.WATER);
                ink.setColor(INK);
                ink.setStrokeWidth(dp(2));
                white.setColor(Color.WHITE);
                label.setColor(AnchorDrop.ON_WATER);
                label.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 14,
                        getResources().getDisplayMetrics()));
                label.setTypeface(AlarmActivity.weight(700));
                label.setTextAlign(Paint.Align.RIGHT);
                shadow.setColor(Color.argb(46, 0, 0, 0));
                anchor = context.getDrawable(R.drawable.ic_nudge).mutate();
                anchor.setTint(INK);
                chevrons = new AnchorDrop.Chevrons(density, dp(20));
                setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
            }

            private float cardLeft() {
                return card.getLeft() + card.getTranslationX();
            }

            private float cardTop() {
                return card.getTop() + card.getTranslationY();
            }

            private float ropeX() {
                return cardLeft() + card.getWidth() - dp(39);
            }

            /** The knob's top, px from the top of the screen, at rest plus the pull. */
            private float knobTop() {
                return cardTop() + words.getHeight() + dp(27) + pull;
            }

            boolean knobHit(float x, float y) {
                float k = knobTop();
                return Math.abs(x - ropeX()) < dp(30) && y > k - dp(10) && y < k + dp(48);
            }

            @Override
            protected void onDraw(Canvas canvas) {
                if (card.getWidth() == 0) return;
                long now = SystemClock.uptimeMillis();
                float left = cardLeft();
                float top = cardTop();
                float w = card.getWidth();
                float h = card.getHeight();

                // The card's water, clipped to its rounded corners; it rises with the pull.
                float layer = dp(112) + pull * 1.05f;
                float line = top + h - layer + dp(10);
                float shift = reduceMotion ? 0 : ((now - start) % DRIFT_MS) / (float) DRIFT_MS;
                canvas.save();
                rect.set(left, top, left + w, top + h);
                clip.reset();
                clip.addRoundRect(rect, dp(26), dp(26), Path.Direction.CW);
                canvas.clipPath(clip);
                AnchorDrop.wave(wave, left, left + w, line, top + h, dp(5), w / 2f, shift * 2);
                canvas.drawPath(wave, water);
                canvas.restore();

                float ropeX = ropeX();
                float knobTop = knobTop();
                float knob = dp(38);
                float fade = Math.max(0, 1 - pull / dp(45));

                // The rope, flush from the card's top edge to the knob, then today's knots.
                canvas.drawLine(ropeX, top, ropeX, knobTop + knob / 2, ink);
                drawKnots(canvas, ropeX, top, knobTop);

                // "Drop anchor to log": right-aligned beside the knob, on the icon's bottom line.
                label.setAlpha(Math.round(255 * fade));
                canvas.drawText("Drop anchor to log", left + w - dp(66), knobTop + dp(27), label);

                // The knob: white, an ink ring and a small shadow, the anchor inside.
                float cx = ropeX;
                float cy = knobTop + knob / 2;
                canvas.drawCircle(cx, cy + dp(2), knob / 2 + dp(1), shadow);
                canvas.drawCircle(cx, cy, knob / 2, white);
                ink.setStyle(Paint.Style.STROKE);
                canvas.drawCircle(cx, cy, knob / 2 - dp(1), ink);
                ink.setStyle(Paint.Style.FILL);
                int icon = dp(16);
                anchor.setBounds(Math.round(cx - icon / 2f), Math.round(cy - icon / 2f),
                        Math.round(cx + icon / 2f), Math.round(cy + icon / 2f));
                anchor.draw(canvas);

                // The arrow under the knob: bobs 4 dp, fades as the pull starts.
                float bob = reduceMotion ? 0 : AnchorDrop.bob(now - start, BOB_MS) * dp(4);
                chevrons.draw(canvas, cx, knobTop + knob + dp(4) + bob, fade);

                if (flood > 0) drawFlood(canvas, now);
                boolean moving = !reduceMotion || animator != null && animator.isRunning()
                        || flood > 0;
                if (moving) postInvalidateOnAnimation();
            }

            /**
             * One 10 dp ink dot per log today: the first log at the top of the rope, the anchor
             * now, the rest in between by time.
             */
            private void drawKnots(Canvas canvas, float x, float top, float knobTop) {
                if (logs.isEmpty()) return;
                long nowMs = System.currentTimeMillis();
                long first = logs.get(0);
                float from = top + dp(9);
                float to = knobTop - dp(12);
                if (to <= from) return;
                for (long at : logs) {
                    if (at > nowMs) continue;
                    float u = nowMs <= first ? 0 : (at - first) / (float) (nowMs - first);
                    canvas.drawCircle(x, from + u * (to - from), dp(5), ink);
                }
            }

            /** The water rising over the whole screen, with white ring bubbles. */
            private void drawFlood(Canvas canvas, long now) {
                float h = getHeight();
                canvas.drawRect(0, h * (1 - flood), getWidth(), h, water);
                if (reduceMotion) return;
                AnchorDrop.drawBubbles(canvas, now - floodStart, getWidth(), h, ropeX(),
                        density);
            }
        }
    }
}
