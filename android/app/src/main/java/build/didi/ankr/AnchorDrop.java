package build.didi.ankr;

import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.TimeInterpolator;
import android.animation.ValueAnimator;
import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import android.os.Bundle;
import android.os.SystemClock;
import android.provider.Settings;
import android.util.TypedValue;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.animation.OvershootInterpolator;
import android.view.animation.PathInterpolator;

/**
 * The water and the anchor (designs locked by Didi 2026-12-17: canvas rows "R5Rope" and
 * "R6Bubbles", then spec section 4, board P_Nudge "Locked"), and the pieces the large banner
 * ({@link BannerOverlay}) shares: the drifting wave, the bobbing down arrow and the bubbles.
 *
 * {@link WaterView} is the bottom of the full anchor screen: Sea glass water with a drifting wave,
 * a rope from the top of the screen to a 56 dp anchor knob in the upper middle of the water, two
 * soft ripple rings behind it, "DROP ANCHOR" and "TO LOG" curved over it, and a bobbing double
 * arrow under it. Drag down anywhere on the water (only the buttons are taps): the rope stretches
 * elastically and the water rises with it. Let go past the log point and the water floods the
 * screen, white ring bubbles rise, then {@link Listener#onDropped()} runs (log food). Let go
 * earlier and it snaps back with a small overshoot.
 *
 * Reduce motion (Android's "Remove animations"): no drift, bob, ripples or bubbles. TalkBack: the
 * water is a button, "Drop anchor to log food".
 */
final class AnchorDrop {
    interface Listener {
        /** How far the anchor is pulled, 0 (resting) to 1 (log point and beyond). */
        void onProgress(float progress);

        /** The water has flooded the screen and the bubbles are done: log food. */
        void onDropped();
    }

    static final int WATER = Color.parseColor("#14B8A6");
    static final int ACCENT_DARK = Color.parseColor("#0F766E");
    static final int ON_WATER = Color.parseColor("#042F2B");
    static final int INK = Color.parseColor("#0D0D0D");

    private static final long DRIFT_MS = 9_000;
    private static final long BOB_MS = 1_400;
    private static final long RIPPLE_MS = 2_400;
    /** How far the rope hangs in from the right edge, dp: room for the ripples and the label. */
    private static final float ROPE_INSET_DP = 62;
    /** How much the ripples grow past the knob (1.1 = to 2.1x its radius), kept on screen. */
    private static final float RIPPLE_GROWTH = 1.1f;
    private static final long FLOOD_MS = 700;
    private static final long REDUCED_FLOOD_MS = 180;
    /** When the first bubble starts after the drop; the rest follow BUBBLE_GAP_MS apart. */
    private static final long BUBBLES_AFTER_MS = 200;
    private static final long BUBBLE_GAP_MS = 100;
    private static final long BUBBLE_MS = 1_100;

    // The design's bubbles: centre x relative to the rope, distance up from the bottom, size
    // (P_Nudge, 320 x 660 units).
    private static final float[] BUBBLE_DX = {-203, -143, -53, -13, -173, -83};
    private static final float[] BUBBLE_UP = {27, 64, 19, 94, 125, 44};
    private static final float[] BUBBLE_SIZE = {14, 9, 18, 8, 11, 7};

    private AnchorDrop() {}

    /** Android's "Remove animations". */
    static boolean reduceMotion(Context context) {
        return Settings.Global.getFloat(context.getContentResolver(),
                Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f;
    }

    /**
     * The water's shape into {@code path}: a sine wave along {@code line} from {@code left} to
     * {@code right}, filled down to {@code bottom}. {@code shift} moves it along, in wavelengths.
     */
    static void wave(Path path, float left, float right, float line, float bottom,
            float amplitude, float wavelength, float shift) {
        path.reset();
        path.moveTo(left, bottom);
        float step = Math.max(1, wavelength / 24);
        for (float x = left; x < right; x += step) {
            path.lineTo(x, waveY(x - left, line, amplitude, wavelength, shift));
        }
        path.lineTo(right, waveY(right - left, line, amplitude, wavelength, shift));
        path.lineTo(right, bottom);
        path.close();
    }

    private static float waveY(float x, float line, float amplitude, float wavelength,
            float shift) {
        return line + (float) (amplitude * Math.sin(2 * Math.PI * (x / wavelength + shift)));
    }

    /** The arrow's bob, 0 (rest) to 1 (lowest) and back, over {@code periodMs}. */
    static float bob(long elapsed, long periodMs) {
        float u = (elapsed % periodMs) / (float) periodMs;
        return (float) (0.5 - 0.5 * Math.cos(2 * Math.PI * u));
    }

    /**
     * The bubbles after a drop: white rings rising from the bottom of a {@code w} x {@code h}
     * screen, around the rope.
     */
    static void drawBubbles(Canvas canvas, long sinceDrop, float w, float h, float ropeX,
            float density) {
        Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
        ring.setColor(Color.WHITE);
        ring.setStyle(Paint.Style.STROKE);
        ring.setStrokeWidth(2 * density);
        float sx = w / 320f;
        float sy = h / 660f;
        float rise = 420 * sy;
        for (int i = 0; i < BUBBLE_DX.length; i++) {
            long t = sinceDrop - BUBBLES_AFTER_MS - i * BUBBLE_GAP_MS;
            if (t < 0 || t > BUBBLE_MS) continue;
            float u = t / (float) BUBBLE_MS;
            float alpha = u < 0.2f ? 0.75f * u / 0.2f : 0.75f * (1 - (u - 0.2f) / 0.8f);
            float y = h - BUBBLE_UP[i] * sy - rise * (1 - (1 - u) * (1 - u));
            ring.setAlpha(Math.round(255 * Math.max(0, alpha)));
            canvas.drawCircle(ropeX + BUBBLE_DX[i] * sx, y, BUBBLE_SIZE[i] * sx / 2f, ring);
        }
    }

    /** How long the bubbles take after a drop. */
    static long bubblesMs() {
        return BUBBLES_AFTER_MS + (BUBBLE_DX.length - 1) * BUBBLE_GAP_MS + BUBBLE_MS;
    }

    /** The down arrow: a small double chevron, the upper one fainter ("pull down"). */
    static final class Chevrons {
        private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float size;

        Chevrons(float density, float size) {
            this.size = size;
            stroke.setColor(ON_WATER);
            stroke.setStyle(Paint.Style.STROKE);
            stroke.setStrokeWidth(2.4f * size / 24f);
            stroke.setStrokeCap(Paint.Cap.ROUND);
            stroke.setStrokeJoin(Paint.Join.ROUND);
        }

        /** Draws it centred on {@code cx}, its box's top at {@code top}. */
        void draw(Canvas canvas, float cx, float top, float alpha) {
            if (alpha <= 0) return;
            float s = size / 24f;
            float left = cx - size / 2;
            stroke.setAlpha(Math.round(255 * 0.5f * alpha));
            chevron(canvas, left, top + 1 * s, s);
            stroke.setAlpha(Math.round(255 * alpha));
            chevron(canvas, left, top + 8 * s, s);
        }

        private void chevron(Canvas canvas, float left, float top, float s) {
            canvas.drawLine(left + 6 * s, top + 5 * s, left + 12 * s, top + 11 * s, stroke);
            canvas.drawLine(left + 12 * s, top + 11 * s, left + 18 * s, top + 5 * s, stroke);
        }
    }

    /**
     * The water half of the anchor screen. Geometry follows the 320 x 660 board, scaled to the
     * screen: the water's top at 285, the knob's top at 380, the rope 50 from the right edge.
     */
    static final class WaterView extends View {
        private final Paint water = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint rope = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint white = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint ripple = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint curved = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path wave = new Path();
        private final Path arc = new Path();
        private final RectF oval = new RectF();
        private final Drawable anchor;
        private final Chevrons chevrons;
        private final float density;
        private final boolean reduceMotion;
        private final long start = SystemClock.uptimeMillis();

        private Listener listener;
        /** How far the anchor is pulled, px, after the rope's stretch. */
        private float pull;
        /** 0 to 1: the water flooding the screen after a drop. */
        private float flood;
        private long floodStart;
        private boolean dragging;
        private boolean dropped;
        private float downY;
        private ValueAnimator settle;

        WaterView(Context context, boolean reduceMotion) {
            super(context);
            this.reduceMotion = reduceMotion;
            density = getResources().getDisplayMetrics().density;
            water.setColor(WATER);
            rope.setColor(INK);
            rope.setStrokeWidth(2 * density);
            white.setColor(Color.WHITE);
            ring.setColor(INK);
            ring.setStyle(Paint.Style.STROKE);
            ring.setStrokeWidth(2 * density);
            ripple.setColor(Color.WHITE);
            curved.setColor(ON_WATER);
            curved.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 11,
                    getResources().getDisplayMetrics()));
            curved.setTypeface(AlarmActivity.weight(700));
            curved.setLetterSpacing(1.6f / 11f);
            anchor = context.getDrawable(R.drawable.ic_nudge).mutate();
            anchor.setTint(INK);
            chevrons = new Chevrons(density, 20 * density);
            setContentDescription("Drop anchor to log food");
            setFocusable(true);
            setAccessibilityDelegate(new AccessibilityDelegate() {
                @Override
                public void onInitializeAccessibilityNodeInfo(View host,
                        AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    info.setClassName("android.widget.Button");
                    info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK);
                }

                @Override
                public boolean performAccessibilityAction(View host, int action, Bundle args) {
                    // TalkBack's double tap drops the anchor; a touch tap never does.
                    if (action == AccessibilityNodeInfo.ACTION_CLICK) {
                        drop();
                        return true;
                    }
                    return super.performAccessibilityAction(host, action, args);
                }
            });
        }

        void setListener(Listener listener) {
            this.listener = listener;
        }

        private float dp(float value) {
            return value * density;
        }

        /** The water's resting top, px. */
        float restWaterTop() {
            return getHeight() * 285f / 660f;
        }

        float ropeX() {
            return getWidth() - dp(ROPE_INSET_DP);
        }

        /** The knob's top, px, at rest plus the pull. */
        float knobTop() {
            return getHeight() * 380f / 660f + pull;
        }

        /** Where the arrow ends, px: the buttons go below it. */
        float arrowBottom() {
            return getHeight() * 380f / 660f + dp(56) + dp(10) + dp(24);
        }

        // Touch: anywhere on the water pulls (the buttons above take their own taps).

        @SuppressLint("ClickableViewAccessibility")
        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (dropped || listener == null) return false;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    if (e.getY() < restWaterTop() - dp(12)) return false;
                    downY = e.getRawY();
                    dragging = true;
                    cancelSettle();
                    getParent().requestDisallowInterceptTouchEvent(true);
                    return true;
                case MotionEvent.ACTION_MOVE:
                    if (!dragging) return false;
                    setPull(stretch(Math.max(0, e.getRawY() - downY)));
                    return true;
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    if (!dragging) return false;
                    dragging = false;
                    float dy = e.getRawY() - downY;
                    if (e.getActionMasked() == MotionEvent.ACTION_UP && dy > dp(70)) {
                        drop();
                    } else {
                        tween(pull, 0, reduceMotion ? 0 : 550, new OvershootInterpolator(1.5f));
                    }
                    return true;
                default:
                    return dragging;
            }
        }

        /** The rope's elastic stretch: the further you pull, the harder it gets. */
        private float stretch(float dy) {
            float k = dp(170);
            return (float) (k * (1 - Math.exp(-dy / k)));
        }

        private void setPull(float value) {
            pull = value;
            if (listener != null) listener.onProgress(Math.min(1, pull / dp(45)));
            invalidate();
        }

        /** Drops the anchor: from a pull past the log point, or TalkBack's double tap. */
        void drop() {
            if (dropped) return;
            dropped = true;
            dragging = false;
            if (listener != null) listener.onProgress(1);
            tween(pull, Math.max(pull, dp(150)), reduceMotion ? 0 : 500,
                    new PathInterpolator(0.23f, 1f, 0.32f, 1f));
            floodStart = SystemClock.uptimeMillis();
            ValueAnimator rise = ValueAnimator.ofFloat(0, 1);
            rise.setDuration(reduceMotion ? REDUCED_FLOOD_MS : FLOOD_MS);
            rise.setInterpolator(new PathInterpolator(0.77f, 0f, 0.175f, 1f));
            rise.addUpdateListener(a -> {
                flood = (float) a.getAnimatedValue();
                invalidate();
            });
            rise.addListener(new AnimatorListenerAdapter() {
                @Override
                public void onAnimationEnd(Animator animation) {
                    long wait = reduceMotion ? 0
                            : Math.max(0, bubblesMs() - (SystemClock.uptimeMillis() - floodStart));
                    postDelayed(() -> {
                        if (listener != null) listener.onDropped();
                    }, Math.min(wait, 400));
                }
            });
            rise.start();
        }

        private void tween(float from, float to, long ms, TimeInterpolator interpolator) {
            cancelSettle();
            settle = ValueAnimator.ofFloat(from, to);
            settle.setDuration(ms);
            settle.setInterpolator(interpolator);
            settle.addUpdateListener(a -> setPull((float) a.getAnimatedValue()));
            settle.start();
        }

        private void cancelSettle() {
            if (settle != null) settle.cancel();
            settle = null;
        }

        @Override
        protected void onDetachedFromWindow() {
            cancelSettle();
            super.onDetachedFromWindow();
        }

        // Drawing.

        @Override
        protected void onDraw(Canvas canvas) {
            int w = getWidth();
            int h = getHeight();
            if (w == 0 || h == 0) return;
            long now = SystemClock.uptimeMillis();
            float ropeX = ropeX();
            float knob = dp(56);
            float knobTop = knobTop();
            float cx = ropeX;
            float cy = knobTop + knob / 2;
            float fade = Math.max(0, 1 - pull / dp(45));

            // The water rises with the pull (twice as fast), then floods the screen.
            float top = restWaterTop() - pull * 2;
            top = top - flood * (top + dp(20));
            float shift = reduceMotion ? 0 : ((now - start) % DRIFT_MS) / (float) DRIFT_MS;
            wave(wave, 0, w, top + dp(10), h, dp(5), w / 2f, shift * 2);
            canvas.drawPath(wave, water);

            // The rope, from the top of the screen to the knob, over the water so it reaches the
            // anchor.
            canvas.drawLine(ropeX, 0, ropeX, cy, rope);

            // Two soft rings pulse out behind the knob, staggered.
            if (!reduceMotion && fade > 0 && flood == 0) {
                for (int i = 0; i < 2; i++) {
                    long t = (now - start + i * RIPPLE_MS / 2) % RIPPLE_MS;
                    float u = t / (float) RIPPLE_MS;
                    float eased = 1 - (1 - u) * (1 - u) * (1 - u);
                    ripple.setAlpha(Math.round(255 * 0.5f * 0.9f * (1 - eased) * fade));
                    canvas.drawCircle(cx, cy, knob / 2 * (1 + RIPPLE_GROWTH * eased), ripple);
                }
            }

            // "DROP ANCHOR" over the top left, "TO LOG" over the top right (radius 44).
            if (fade > 0) drawCurvedLabel(canvas, cx, cy, fade);

            // The knob: white, an ink ring, the anchor (24 dp).
            canvas.drawCircle(cx, cy, knob / 2, white);
            canvas.drawCircle(cx, cy, knob / 2 - dp(1), ring);
            int icon = Math.round(dp(24));
            anchor.setBounds(Math.round(cx - icon / 2f), Math.round(cy - icon / 2f),
                    Math.round(cx + icon / 2f), Math.round(cy + icon / 2f));
            anchor.draw(canvas);

            // The arrow, centred under the knob: bobs 4 dp, fades as the pull starts.
            float bob = reduceMotion ? 0 : AnchorDrop.bob(now - start, BOB_MS) * dp(4);
            chevrons.draw(canvas, cx, knobTop + knob + dp(10) + bob, fade);

            if (flood > 0 && !reduceMotion) {
                drawBubbles(canvas, now - floodStart, w, h, ropeX, density);
            }
            if (!reduceMotion || dragging || settle != null && settle.isRunning() || flood > 0) {
                postInvalidateOnAnimation();
            }
        }

        private void drawCurvedLabel(Canvas canvas, float cx, float cy, float fade) {
            float r = dp(44);
            oval.set(cx - r, cy - r, cx + r, cy + r);
            curved.setAlpha(Math.round(255 * fade));
            // Left: up the left side, ending just left of the rope (clockwise, so the letters
            // stand outward).
            arc.reset();
            arc.addArc(oval, 100, 168);
            // Left-aligned with an explicit offset so the label ends at the arc's end. (With
            // Align.RIGHT, Android already measures from the path's end, so an offset pushed the
            // letters past it and they piled up into one block.)
            curved.setTextAlign(Paint.Align.LEFT);
            String left = "DROP ANCHOR";
            canvas.drawTextOnPath(left, arc, length(r, 168) - curved.measureText(left), 0, curved);
            // Right: from just right of the rope down to three o'clock.
            arc.reset();
            arc.addArc(oval, 278, 82);
            curved.setTextAlign(Paint.Align.LEFT);
            canvas.drawTextOnPath("TO LOG", arc, 0, 0, curved);
        }

        private static float length(float r, float degrees) {
            return (float) (Math.PI * r * degrees / 180);
        }
    }
}
