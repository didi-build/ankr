package build.didi.ankr;

import android.animation.ValueAnimator;
import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.animation.PathInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.Locale;

/**
 * The get-ready checklist floating over other apps (board screen 4, locked by Didi 2026-12-20;
 * ADR 0031 decision 8). When the app goes to the background with the checklist open, a card stays
 * on top of whatever comes next (TikTok, music): minutes until the commitment, done count and
 * pace, the current item as a band to swipe (right = done, left = skip, as in the app), and what
 * comes after. "—" shrinks it to a pill at the side, which drags anywhere on the screen (it
 * stays where it's left); a tap on the pill opens it again, a tap on
 * the card's head goes back to the checklist in the app. After "I'm at the gym" it says so for a
 * moment and goes away.
 *
 * It reads and changes the same checklist the app does ({@link CommitmentAlarms#readyAct}), so
 * either can carry on where the other stopped. Drawn with Display over other apps, like the
 * banners; without that permission it just doesn't show.
 */
final class ReadyFloat {
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final long TICK_MS = 15_000;
    private static final long DONE_SHOWS_MS = 2_500;
    private static final int BAND_TINT = Color.parseColor("#E6F6F3");
    private static final int SKIP_GREY = Color.parseColor("#D9D9D4");

    private static FrameLayout showing;
    private static String runId;
    private static boolean small;
    /** Where the pill was left: from the right edge and from the top, in px; -1 = not moved yet. */
    private static int pillX = 0;
    private static int pillY = -1;

    private ReadyFloat() {}

    /** Floats run {@code id}'s checklist over other apps, if it is the current, unfinished one. */
    static void show(Context context, String id) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> {
            CommitmentRun run = CommitmentAlarms.run(app);
            if (run == null || !run.id.equals(id) || run.phase != CommitmentRun.Phase.STARTED) {
                return;
            }
            if (!Settings.canDrawOverlays(app)) {
                CommitmentAlarms.log(app, "floating checklist not shown: no Display over apps");
                return;
            }
            try {
                removeNow(app);
                FrameLayout view = new FrameLayout(app);
                showing = view;
                runId = id;
                small = false;
                app.getSystemService(WindowManager.class).addView(view, params(app, false));
                draw(app);
                MAIN.postDelayed(new Runnable() {
                    @Override
                    public void run() {
                        if (showing != view) return;
                        draw(app);
                        MAIN.postDelayed(this, TICK_MS);
                    }
                }, TICK_MS);
            } catch (RuntimeException e) {
                showing = null;
                CrashLog.save(app, e);
                CommitmentAlarms.log(app, "floating checklist failed: " + e);
            }
        });
    }

    /** Takes the floating checklist away (the app is back in front). Safe from any thread. */
    static void hide(Context context) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> removeNow(app));
    }

    private static void removeNow(Context app) {
        if (showing == null) return;
        View view = showing;
        showing = null;
        runId = null;
        try {
            app.getSystemService(WindowManager.class).removeView(view);
        } catch (RuntimeException ignored) {
            // Already gone.
        }
    }

    /** The card along the top (Didi, 2026-12-20), or the pill at the right; only it takes touches. */
    @SuppressWarnings("deprecation")
    private static WindowManager.LayoutParams params(Context c, boolean pill) {
        int type = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                pill ? WindowManager.LayoutParams.WRAP_CONTENT
                        : WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        if (pill) {
            lp.gravity = Gravity.END | Gravity.TOP;
            if (pillY < 0) pillY = c.getResources().getDisplayMetrics().heightPixels / 2;
            lp.x = pillX;
            lp.y = pillY;
        } else {
            lp.gravity = Gravity.TOP;
        }
        lp.windowAnimations = android.R.style.Animation_Toast;
        lp.setTitle("Ankr get ready checklist");
        return lp;
    }

    /** Draws the card or the pill for the checklist as it is now; closes it once it's over. */
    private static void draw(Context c) {
        FrameLayout frame = showing;
        if (frame == null) return;
        CommitmentRun run = CommitmentAlarms.run(c);
        if (run == null || !run.id.equals(runId) || run.phase != CommitmentRun.Phase.STARTED) {
            removeNow(c);
            return;
        }
        frame.removeAllViews();
        long now = System.currentTimeMillis();
        int left = CommitmentText.minutesLeft(run.startAt(), now);
        if (small) {
            frame.addView(pill(c, run, left));
        } else {
            FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT);
            int margin = AlarmViews.dp(c, 12);
            lp.setMargins(margin, AlarmViews.dp(c, 8), margin, margin);
            frame.addView(card(c, run, left), lp);
        }
    }

    private static void resize(Context c, boolean pill) {
        small = pill;
        try {
            c.getSystemService(WindowManager.class).updateViewLayout(showing, params(c, pill));
        } catch (RuntimeException e) {
            CommitmentAlarms.log(c, "floating checklist resize failed: " + e);
        }
        draw(c);
    }

    // --- The card ---------------------------------------------------------------------------

    private static View card(Context c, CommitmentRun run, int left) {
        LinearLayout card = new LinearLayout(c);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(AlarmViews.rounded(c, Color.WHITE, 22, AlarmViews.LINE));
        card.setElevation(AlarmViews.dp(c, 12));
        card.setClipToOutline(true);
        int pad = AlarmViews.dp(c, 16);

        // Head: "22 min until gym" / "2 of 5 done · 4 min ahead", and the shrink button.
        LinearLayout head = new LinearLayout(c);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(pad, AlarmViews.dp(c, 12), AlarmViews.dp(c, 6), AlarmViews.dp(c, 10));
        LinearLayout words = new LinearLayout(c);
        words.setOrientation(LinearLayout.VERTICAL);
        words.addView(AlarmViews.text(c, left + " min until " + WakeText.inLine(run.name()), 17,
                800, AlarmViews.INK));
        int pace = CommitmentText.spare(left, run.taskMinutes());
        String paceText = pace >= 0 ? pace + " min ahead" : -pace + " min behind";
        words.addView(AlarmViews.text(c, run.doneCount() + " of " + run.tasks.size()
                + " done · " + paceText, 13, pace < 0 ? 700 : 400,
                pace < 0 ? CommitmentText.RED : AlarmViews.MUTED));
        head.addView(words, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        head.setOnClickListener(v -> openApp(c, run));
        head.setContentDescription(left + " minutes until " + run.name() + ". Open the checklist");
        TextView shrink = AlarmViews.text(c, "—", 20, 700, AlarmViews.MUTED);
        shrink.setGravity(Gravity.CENTER);
        shrink.setContentDescription("Make smaller");
        shrink.setOnClickListener(v -> resize(c, true));
        int touch = AlarmViews.dp(c, 44);
        head.addView(shrink, new LinearLayout.LayoutParams(touch, touch));
        card.addView(head);

        // The current item, to swipe.
        String current = run.current();
        if (current != null) card.addView(band(c, run, current, left));

        // What comes after it.
        String then = thenLine(run, current);
        if (then != null) {
            TextView t = AlarmViews.text(c, then, 13, 400, AlarmViews.MUTED);
            t.setPadding(pad, AlarmViews.dp(c, 10), pad, AlarmViews.dp(c, 12));
            card.addView(t);
        } else {
            View gap = new View(c);
            card.addView(gap, new LinearLayout.LayoutParams(1, AlarmViews.dp(c, 10)));
        }
        return card;
    }

    /** "Then: Water bottle ~2 min", "Then: I'm at the gym", or null when nothing follows. */
    private static String thenLine(CommitmentRun run, String current) {
        if (current == null || CommitmentRun.ARRIVAL.equals(current)) return null;
        for (CommitmentRun.Task t : run.tasks) {
            if (t.open() && !t.id.equals(current)) {
                return "Then: " + t.name + "  ~" + t.minutes + " min";
            }
        }
        return "Then: " + arrivalLabel(run);
    }

    private static String arrivalLabel(CommitmentRun run) {
        return "I'm at the " + WakeText.inLine(run.name());
    }

    /** The band: NOW, the item, its ~minutes in its risk colour; DONE and SKIP underneath. */
    private static View band(Context c, CommitmentRun run, String current, int left) {
        boolean arriving = CommitmentRun.ARRIVAL.equals(current);
        CommitmentRun.Task task = null;
        if (!arriving) {
            for (CommitmentRun.Task t : run.tasks) if (t.id.equals(current)) task = t;
        }
        String name = arriving ? arrivalLabel(run) : task == null ? "" : task.name;

        SwipeBand band = new SwipeBand(c);
        band.addView(strip(c, "DONE", AlarmViews.SEA, AlarmViews.ON, Gravity.START),
                new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT));
        String skip = arriving ? ("NO " + run.name()).toUpperCase(Locale.ROOT) : "SKIP";
        band.addView(strip(c, skip, SKIP_GREY, AlarmViews.MUTED, Gravity.END),
                new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT));

        LinearLayout front = new LinearLayout(c);
        front.setGravity(Gravity.CENTER_VERTICAL);
        front.setBackgroundColor(BAND_TINT);
        int pad = AlarmViews.dp(c, 16);
        front.setPadding(pad, AlarmViews.dp(c, 14), pad, AlarmViews.dp(c, 14));
        LinearLayout words = new LinearLayout(c);
        words.setOrientation(LinearLayout.VERTICAL);
        words.addView(AlarmViews.kick(c, "NOW"));
        TextView title = AlarmViews.text(c, name, 18, 800, AlarmViews.INK);
        title.setMaxLines(2);
        words.addView(title);
        if (task != null) {
            // Its small items, one a line: "· Grab a protein bar".
            for (String item : task.items) {
                TextView line = AlarmViews.text(c, "· " + item, 14, 400, AlarmViews.MUTED);
                line.setMaxLines(1);
                line.setEllipsize(android.text.TextUtils.TruncateAt.END);
                words.addView(line);
            }
        }
        front.addView(words, new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        if (task != null) {
            int risk = risk(run, task, left);
            TextView mins = AlarmViews.text(c, "~" + task.minutes + " min", 14,
                    risk == CommitmentText.FITS ? 400 : 800,
                    risk == CommitmentText.WONT_REACH ? CommitmentText.RED
                            : risk == CommitmentText.WONT_FINISH ? CommitmentText.GOLD
                            : AlarmViews.MUTED);
            front.addView(mins);
        }
        band.setFront(front, task == null || task.items.isEmpty() ? name
                : name + ". Also: " + String.join(", ", task.items), arriving);
        band.onDone = () -> step(c, run, "done");
        band.onSkip = () -> step(c, run, "skip");
        band.addView(front, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT));
        return band;
    }

    /** The task's risk, walking the open tasks in their order (the app's rule, taskRisks). */
    private static int risk(CommitmentRun run, CommitmentRun.Task task, int left) {
        int[] risks = CommitmentText.risks(run.taskMinutes(), left);
        int index = 0;
        for (CommitmentRun.Task t : run.tasks) {
            if (!t.open()) continue;
            if (t == task) return risks[index];
            index++;
        }
        return CommitmentText.FITS;
    }

    private static TextView strip(Context c, String label, int fill, int ink, int side) {
        TextView t = AlarmViews.text(c, label, 12, 800, ink);
        t.setLetterSpacing(0.14f);
        t.setBackgroundColor(fill);
        t.setGravity(side | Gravity.CENTER_VERTICAL);
        int pad = AlarmViews.dp(c, 16);
        t.setPadding(pad, 0, pad, 0);
        return t;
    }

    private static void step(Context c, CommitmentRun run, String action) {
        CommitmentAlarms.readyAct(c, run.id, action, null);
        CommitmentRun after = CommitmentAlarms.run(c);
        if (after != null && after.id.equals(run.id)
                && after.phase == CommitmentRun.Phase.DONE) {
            finish(c, after);
            return;
        }
        draw(c);
    }

    /** "At the gym. Arrived 8:14, 16 min early." for a moment, then gone. */
    private static void finish(Context c, CommitmentRun run) {
        FrameLayout frame = showing;
        if (frame == null) return;
        if (small) {
            small = false;
            try {
                c.getSystemService(WindowManager.class).updateViewLayout(frame, params(c, false));
            } catch (RuntimeException ignored) {
                // Closing anyway.
            }
        }
        frame.removeAllViews();
        LinearLayout card = new LinearLayout(c);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(AlarmViews.rounded(c, Color.WHITE, 22, AlarmViews.LINE));
        card.setElevation(AlarmViews.dp(c, 12));
        int pad = AlarmViews.dp(c, 16);
        card.setPadding(pad, pad, pad, pad);
        String place = WakeText.inLine(run.name());
        if (run.noGym) {
            card.addView(AlarmViews.text(c, "No " + place + " today.", 17, 800, AlarmViews.INK));
        } else {
            card.addView(AlarmViews.text(c, "At the " + place + ".", 17, 800, AlarmViews.INK));
            int early = (int) Math.round((run.startAt() - run.arrivedAt) / 60_000.0);
            String when = "Arrived " + WakeAlarms.clock(c, run.arrivedAt)
                    + (early > 0 ? ", " + early + " min early." : early < 0
                            ? ", " + -early + " min late." : ", right on time.");
            card.addView(AlarmViews.text(c, when, 14, 400, AlarmViews.MUTED));
        }
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT);
        int margin = AlarmViews.dp(c, 12);
        lp.setMargins(margin, AlarmViews.dp(c, 8), margin, margin);
        frame.addView(card, lp);
        card.announceForAccessibility(((TextView) card.getChildAt(0)).getText());
        MAIN.postDelayed(() -> {
            if (showing == frame) removeNow(c);
        }, DONE_SHOWS_MS);
    }

    // --- The pill ---------------------------------------------------------------------------

    private static View pill(Context c, CommitmentRun run, int left) {
        TextView pill = AlarmViews.text(c, run.name() + " " + left + "m · "
                + run.doneCount() + "/" + run.tasks.size(), 14, 800, AlarmViews.ON);
        GradientDrawable bg = AlarmViews.rounded(c, AlarmViews.SEA, 22, 0);
        pill.setBackground(bg);
        pill.setElevation(AlarmViews.dp(c, 8));
        int pad = AlarmViews.dp(c, 14);
        pill.setPadding(pad, AlarmViews.dp(c, 12), pad, AlarmViews.dp(c, 12));
        pill.setContentDescription(left + " minutes until " + run.name() + ", "
                + run.doneCount() + " of " + run.tasks.size() + " done. Show the checklist");
        pill.setOnClickListener(v -> resize(c, false));
        pill.setOnTouchListener(new PillDrag(c));
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(AlarmViews.dp(c, 8), AlarmViews.dp(c, 8), AlarmViews.dp(c, 8),
                AlarmViews.dp(c, 8));
        pill.setLayoutParams(lp);
        return pill;
    }

    /**
     * Drags the pill's window with the finger; a touch that doesn't move past the touch slop is
     * still a tap (performClick), so the pill opens as before. TalkBack keeps the click.
     */
    private static final class PillDrag implements View.OnTouchListener {
        private final Context c;
        private final int slop;
        private float downX;
        private float downY;
        private int startX;
        private int startY;
        private boolean dragging;

        PillDrag(Context c) {
            this.c = c;
            this.slop = android.view.ViewConfiguration.get(c).getScaledTouchSlop();
        }

        @Override
        public boolean onTouch(View v, MotionEvent e) {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downX = e.getRawX();
                    downY = e.getRawY();
                    startX = pillX;
                    startY = pillY;
                    dragging = false;
                    return true;
                case MotionEvent.ACTION_MOVE: {
                    float dx = e.getRawX() - downX;
                    float dy = e.getRawY() - downY;
                    if (!dragging && Math.hypot(dx, dy) > slop) dragging = true;
                    if (dragging) move(startX - (int) dx, startY + (int) dy);
                    return true;
                }
                case MotionEvent.ACTION_UP:
                    if (!dragging) v.performClick();
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    return true;
                default:
                    return false;
            }
        }

        private void move(int x, int y) {
            android.util.DisplayMetrics m = c.getResources().getDisplayMetrics();
            View frame = showing;
            if (frame == null) return;
            pillX = Math.max(0, Math.min(x, m.widthPixels - frame.getWidth()));
            pillY = Math.max(0, Math.min(y, m.heightPixels - frame.getHeight()));
            try {
                c.getSystemService(WindowManager.class)
                        .updateViewLayout(frame, params(c, true));
            } catch (RuntimeException e) {
                CommitmentAlarms.log(c, "pill move failed: " + e);
            }
        }
    }

    private static void openApp(Context c, CommitmentRun run) {
        try {
            c.startActivity(AppLinks.open(c, AppLinks.page(c, "/ready", "run", run.id)));
        } catch (RuntimeException e) {
            CommitmentAlarms.log(c, "checklist not opened: " + e);
        }
    }

    /**
     * The band's front slides with the finger over the DONE and SKIP strips; past a third of the
     * width it goes, else it springs back. TalkBack: double tap = done, double tap and hold =
     * skip, both named.
     */
    static final class SwipeBand extends FrameLayout {
        private static final PathInterpolator EASE = new PathInterpolator(0.23f, 1f, 0.32f, 1f);
        private final int slop;
        private View front;
        private String doneLabel = "Done";
        private String skipLabel = "Skip";
        private float downX;
        private boolean dragging;
        Runnable onDone;
        Runnable onSkip;

        SwipeBand(Context context) {
            super(context);
            slop = ViewConfiguration.get(context).getScaledTouchSlop();
            setClipChildren(true);
        }

        void setFront(View view, String name, boolean arriving) {
            front = view;
            if (arriving) {
                doneLabel = "I'm here";
                skipLabel = "Not going today";
            }
            view.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            for (int i = 0; i < getChildCount(); i++) {
                getChildAt(i).setImportantForAccessibility(
                        IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            }
            setFocusable(true);
            setContentDescription("Now: " + name);
            setAccessibilityDelegate(new AccessibilityDelegate() {
                @Override
                public void onInitializeAccessibilityNodeInfo(View host,
                        AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                            AccessibilityNodeInfo.ACTION_CLICK, doneLabel));
                    info.addAction(new AccessibilityNodeInfo.AccessibilityAction(
                            AccessibilityNodeInfo.ACTION_LONG_CLICK, skipLabel));
                }

                @Override
                public boolean performAccessibilityAction(View host, int action, Bundle args) {
                    if (action == AccessibilityNodeInfo.ACTION_CLICK) {
                        fire(onDone);
                        return true;
                    }
                    if (action == AccessibilityNodeInfo.ACTION_LONG_CLICK) {
                        fire(onSkip);
                        return true;
                    }
                    return super.performAccessibilityAction(host, action, args);
                }
            });
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent e) {
            if (e.getActionMasked() == MotionEvent.ACTION_DOWN) {
                downX = e.getRawX();
                dragging = false;
            } else if (e.getActionMasked() == MotionEvent.ACTION_MOVE
                    && Math.abs(e.getRawX() - downX) > slop) {
                dragging = true;
            }
            return dragging;
        }

        @SuppressLint("ClickableViewAccessibility")
        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (front == null) return false;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downX = e.getRawX();
                    return true;
                case MotionEvent.ACTION_MOVE:
                    front.setTranslationX(e.getRawX() - downX);
                    return true;
                case MotionEvent.ACTION_UP:
                    let(e.getRawX() - downX);
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    let(0);
                    return true;
                default:
                    return true;
            }
        }

        private void let(float dx) {
            float edge = getWidth() / 3f;
            if (dx > edge) {
                slide(getWidth(), onDone);
            } else if (dx < -edge) {
                slide(-getWidth(), onSkip);
            } else {
                slide(0, null);
            }
        }

        private void slide(float to, Runnable then) {
            ValueAnimator a = ValueAnimator.ofFloat(front.getTranslationX(), to);
            a.setDuration(then == null ? 220 : 180);
            a.setInterpolator(EASE);
            a.addUpdateListener(v -> front.setTranslationX((float) v.getAnimatedValue()));
            if (then != null) {
                a.addListener(new android.animation.AnimatorListenerAdapter() {
                    @Override
                    public void onAnimationEnd(android.animation.Animator animation) {
                        fire(then);
                    }
                });
            }
            a.start();
        }

        private static void fire(Runnable r) {
            if (r != null) r.run();
        }
    }
}
