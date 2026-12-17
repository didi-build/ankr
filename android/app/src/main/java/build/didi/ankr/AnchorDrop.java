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
import android.graphics.drawable.Drawable;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.view.animation.AccelerateDecelerateInterpolator;

/**
 * The bottom of the full-screen nudge (design locked by Didi 2026-12-17, canvas "R5Rope" and
 * "R6Bubbles"): Sea glass water whose wavy top drifts sideways, a rope hanging from the top of the
 * screen to a round anchor knob that bobs on the waterline.
 *
 * Dragging the knob down drops the anchor: the rope plays out and the water rises with it. Let go
 * past {@link #COMMIT_AT} (or flick down) and it sinks the rest of the way, the water fills the
 * screen, white ring bubbles rise from where it sank, and then {@link Listener#onDropped()} runs
 * (log food). Let go earlier and it floats back up.
 *
 * Reduce motion (Android's "Remove animations"): no drift, bob or bubbles; a drop fills the water
 * quickly and logs. TalkBack: the knob is a button, "Drop anchor to log food".
 *
 * Geometry follows the 390 x 844 design, scaled to the screen: the waterline sits at 470/844 of
 * the height, the rope at 328/390 of the width.
 */
final class AnchorDrop {
    interface Listener {
        /** How far the anchor has dropped, 0 (floating) to 1 (gone): the caller fades its buttons. */
        void onProgress(float progress);

        /** The anchor has sunk and the bubbles are done: log food. */
        void onDropped();
    }

    static final int WATER = Color.parseColor("#14B8A6");
    static final int ACCENT_DARK = Color.parseColor("#0F766E");
    static final int ON_WATER = Color.parseColor("#042F2B");

    /** Let go this far down (of the whole drop) and the anchor sinks; less floats back. */
    private static final float COMMIT_AT = 0.3f;
    private static final float FLICK_DP_PER_S = 900;
    private static final long SINK_MS = 900;
    private static final long REDUCED_SINK_MS = 180;
    private static final long BOB_MS = 2400;
    private static final long DRIFT_MS = 6000;
    /** When the first bubble starts after the drop begins; the rest follow BUBBLE_GAP_MS apart. */
    private static final long BUBBLES_AFTER_MS = 350;
    private static final long BUBBLE_GAP_MS = 120;
    private static final long BUBBLE_MS = 1400;

    // The design's bubbles: centre x relative to the rope, start y, diameter (390 x 844 units).
    private static final float[] BUBBLE_DX = {-12, 17.5f, 2, -27, 13, -8};
    private static final float[] BUBBLE_Y = {627, 664.5f, 709, 744, 766, 805};
    private static final float[] BUBBLE_SIZE = {14, 9, 18, 8, 12, 10};

    private AnchorDrop() {}

    /** Water, rope and bubbles, drawn behind the knob. Takes no touches. */
    static final class WaterView extends View {
        private final Paint water = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint rope = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint bubble = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path wave = new Path();
        private final float density;
        private final boolean reduceMotion;
        private final long start = SystemClock.uptimeMillis();

        private KnobView knob;
        private Listener listener;
        private float drag;
        private float progress;
        private boolean dragging;
        private boolean sinking;
        private long sinkStart;
        private ValueAnimator settle;

        WaterView(Context context, boolean reduceMotion) {
            super(context);
            this.reduceMotion = reduceMotion;
            density = getResources().getDisplayMetrics().density;
            water.setColor(WATER);
            rope.setColor(ON_WATER);
            rope.setAlpha(Math.round(255 * 0.55f));
            rope.setStrokeWidth(2 * density);
            bubble.setColor(Color.WHITE);
            bubble.setStyle(Paint.Style.STROKE);
            bubble.setStrokeWidth(2 * density);
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        }

        void attach(KnobView knob, Listener listener) {
            this.knob = knob;
            this.listener = listener;
            knob.water = this;
        }

        /** Where the waterline rests, px from the top. */
        float restWaterline() {
            return getHeight() * 470f / 844f;
        }

        float ropeX() {
            return getWidth() * 328f / 390f + density;
        }

        /** How far the knob travels from floating to gone. */
        private float dropDistance() {
            return getHeight() * 520f / 844f;
        }

        private float amplitude() {
            return 6 * density;
        }

        // Drag from the knob.

        void dragTo(float dy) {
            if (sinking) return;
            cancelSettle();
            dragging = true;
            drag = Math.max(0, Math.min(dy, dropDistance()));
            setProgress(drag / dropDistance());
        }

        void release(float velocityDpPerS) {
            if (sinking) return;
            dragging = false;
            if (progress >= COMMIT_AT || (progress >= 0.08f && velocityDpPerS >= FLICK_DP_PER_S)) {
                sink();
            } else {
                settleTo(0, 260, null);
            }
        }

        /** Drops the anchor the rest of the way: from a drag, or TalkBack's click on the knob. */
        void sink() {
            if (sinking) return;
            sinking = true;
            sinkStart = SystemClock.uptimeMillis();
            long ms = reduceMotion ? REDUCED_SINK_MS
                    : Math.max(250, Math.round(SINK_MS * (1 - progress)));
            settleTo(1, ms, () -> {
                long elapsed = SystemClock.uptimeMillis() - sinkStart;
                long wait = reduceMotion ? 0 : Math.max(0, bubblesEndMs() - elapsed);
                postDelayed(() -> listener.onDropped(), wait);
            });
        }

        private long bubblesEndMs() {
            return BUBBLES_AFTER_MS + (BUBBLE_DX.length - 1) * BUBBLE_GAP_MS + BUBBLE_MS;
        }

        private void settleTo(float to, long ms, Runnable done) {
            cancelSettle();
            settle = ValueAnimator.ofFloat(progress, to);
            settle.setDuration(ms);
            settle.setInterpolator(new AccelerateDecelerateInterpolator());
            settle.addUpdateListener(a -> setProgress((float) a.getAnimatedValue()));
            settle.addListener(new AnimatorListenerAdapter() {
                private boolean cancelled;

                @Override
                public void onAnimationCancel(Animator animation) {
                    cancelled = true;
                }

                @Override
                public void onAnimationEnd(Animator animation) {
                    if (cancelled) return;
                    setProgress(to);
                    if (done != null) done.run();
                }
            });
            settle.start();
        }

        private void cancelSettle() {
            if (settle != null) settle.cancel();
            settle = null;
        }

        private void setProgress(float p) {
            progress = p;
            drag = p * dropDistance();
            listener.onProgress(p);
            invalidate();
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
            float knobY = restWaterline() + 2 * density + drag + bob(now);

            // The rope, from the top of the screen to the knob; the water covers it below the line.
            canvas.drawLine(ropeX, 0, ropeX, knobY, rope);

            // The water rises as far as the anchor has dropped, until it fills the screen.
            float line = restWaterline() - progress * (restWaterline() + 2 * amplitude());
            float shift = reduceMotion ? 0 : ((now - start) % DRIFT_MS) / (float) DRIFT_MS;
            float wavelength = w / 2f;
            wave.reset();
            wave.moveTo(0, h);
            for (int x = 0; x <= w; x += Math.max(1, Math.round(4 * density))) {
                double angle = 2 * Math.PI * (x / wavelength + shift);
                wave.lineTo(x, line + (float) (amplitude() * Math.sin(angle)));
            }
            wave.lineTo(w, line + (float) (amplitude() * Math.sin(2 * Math.PI * (w / wavelength + shift))));
            wave.lineTo(w, h);
            wave.close();
            canvas.drawPath(wave, water);

            if (sinking && !reduceMotion) drawBubbles(canvas, now - sinkStart, ropeX);

            if (knob != null) {
                knob.setTranslationX(ropeX - knob.getWidth() / 2f);
                knob.setTranslationY(knobY - knob.getHeight() / 2f);
            }
            // Keep drawing while anything moves: drift and bob, or the bubbles after a drop.
            if (!reduceMotion || dragging || settle != null) postInvalidateOnAnimation();
        }

        /** The knob's gentle bob on the waterline, only while it floats. */
        private float bob(long now) {
            if (reduceMotion || dragging || sinking || progress > 0) return 0;
            float u = ((now - start) % BOB_MS) / (float) BOB_MS;
            float depth = 12 * getHeight() / 844f;
            if (u < 0.3f) return depth * ease(u / 0.3f);
            if (u < 0.6f) return depth * (1 - ease((u - 0.3f) / 0.3f));
            return 0;
        }

        private void drawBubbles(Canvas canvas, long sinceDrop, float ropeX) {
            float sx = getWidth() / 390f;
            float sy = getHeight() / 844f;
            float rise = 420 * sy;
            for (int i = 0; i < BUBBLE_DX.length; i++) {
                long t = sinceDrop - BUBBLES_AFTER_MS - i * BUBBLE_GAP_MS;
                if (t < 0 || t > BUBBLE_MS) continue;
                float u = t / (float) BUBBLE_MS;
                float alpha = u < 0.18f ? 0.8f * u / 0.18f : 0.8f * (1 - (u - 0.18f) / 0.82f);
                float y = BUBBLE_Y[i] * sy - rise * easeOut(u);
                float r = BUBBLE_SIZE[i] * sx / 2f;
                bubble.setAlpha(Math.round(255 * Math.max(0, alpha)));
                canvas.drawCircle(ropeX + BUBBLE_DX[i] * sx, y, r, bubble);
            }
        }

        private static float ease(float t) {
            return t < 0.5f ? 4 * t * t * t : 1 - (float) Math.pow(-2 * t + 2, 3) / 2;
        }

        private static float easeOut(float t) {
            return 1 - (1 - t) * (1 - t);
        }
    }

    /**
     * The anchor knob: an 84 dp white circle with the anchor, dragged down to log food. A button
     * for TalkBack ("Drop anchor to log food"); a plain tap does nothing, so a pocket can't log.
     */
    static final class KnobView extends View {
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Drawable anchor;
        private final float density;
        private WaterView water;
        private VelocityTracker velocity;
        private float downY;

        KnobView(Context context) {
            super(context);
            density = getResources().getDisplayMetrics().density;
            fill.setColor(Color.WHITE);
            ring.setColor(ACCENT_DARK);
            ring.setStyle(Paint.Style.STROKE);
            ring.setStrokeWidth(2 * density);
            anchor = context.getDrawable(R.drawable.ic_nudge).mutate();
            anchor.setTint(ACCENT_DARK);
            setContentDescription("Drop anchor to log food");
            setClickable(true);
            setFocusable(true);
            // TalkBack's double tap clicks; touch drags never call performClick.
            setOnClickListener(v -> {
                if (water != null) water.sink();
            });
            setElevation(10 * density);
            setOutlineProvider(new ViewOutlineProvider() {
                @Override
                public void getOutline(View view, Outline outline) {
                    outline.setOval(0, 0, view.getWidth(), view.getHeight());
                }
            });
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float c = getWidth() / 2f;
            float r = c - density;
            canvas.drawCircle(c, c, r, fill);
            canvas.drawCircle(c, c, r, ring);
            int icon = Math.round(36 * density);
            int left = Math.round(c - icon / 2f);
            anchor.setBounds(left, left, left + icon, left + icon);
            anchor.draw(canvas);
        }

        @SuppressLint("ClickableViewAccessibility")
        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (water == null) return false;
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downY = event.getRawY();
                    velocity = VelocityTracker.obtain();
                    velocity.addMovement(event);
                    getParent().requestDisallowInterceptTouchEvent(true);
                    return true;
                case MotionEvent.ACTION_MOVE:
                    if (velocity != null) velocity.addMovement(event);
                    water.dragTo(event.getRawY() - downY);
                    return true;
                case MotionEvent.ACTION_UP:
                    float dpPerS = 0;
                    if (velocity != null) {
                        velocity.addMovement(event);
                        velocity.computeCurrentVelocity(1000);
                        dpPerS = velocity.getYVelocity() / density;
                    }
                    water.release(dpPerS);
                    recycle();
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    water.release(0);
                    recycle();
                    return true;
                default:
                    return true;
            }
        }

        private void recycle() {
            if (velocity != null) velocity.recycle();
            velocity = null;
        }
    }
}
