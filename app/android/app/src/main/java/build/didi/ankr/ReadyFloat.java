package build.didi.ankr;

import android.animation.ValueAnimator;
import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Color;
import android.graphics.Paint;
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
 * comes after. The current task's small items sit under it: a tap ticks one (or brings it back), a
 * swipe left skips it, and the band springs back while one is open (ADR 0035). "—" shrinks it to a pill at the side, which drags anywhere on the screen (it
 * stays where it's left); a tap on the pill opens it again, a tap on
 * the card's head goes back to the checklist in the app. After "I'm at the gym" it says so for a
 * moment and goes away. "Not today" ends it at any point, with a few seconds to undo; once the
 * commitment is over it goes by itself (ADR 0038).
 *
 * It reads and changes the same checklist the app does ({@link CommitmentAlarms#readyAct}), so
 * either can carry on where the other stopped. Drawn with Display over other apps, like the
 * banners; without that permission it just doesn't show.
 */
final class ReadyFloat {
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final long TICK_MS = 15_000;
    private static final long DONE_SHOWS_MS = 2_500;
    /** "No gym today", with its Undo. */
    private static final long UNDO_SHOWS_MS = 6_000;
    private static final int BAND_TINT = Color.parseColor("#E6F6F3");
    private static final int SKIP_GREY = Color.parseColor("#D9D9D4");
    private static final int ITEM_LINE = Color.parseColor("#9ADBD3");
    private static final int ITEM_EDGE = Color.parseColor("#0F766E");
    private static final int ITEM_SKIPPED = Color.parseColor("#8FA8A4");

    private static FrameLayout showing;
    private static String runId;
    private static boolean small;
    /** The task swiped done too early: its items are asked for until none is open. */
    private static String askedFor;
    /** Takes the closing words away; null while the checklist itself shows. */
    private static Runnable closing;
    /** Where the pill was left: from the right edge and from the top, in px; -1 = not moved yet. */
    private static int pillX = 0;
    private static int pillY = -1;

    private ReadyFloat() {}

    /** Floats run {@code id}'s checklist over other apps, if it is the current, unfinished one. */
    static void show(Context context, String id) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> {
            CommitmentAlarms.closeIfOver(app);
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
                askedFor = null;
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

    /** Draws it again, or takes it away if its checklist is over. Safe from any thread. */
    static void refresh(Context context) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> draw(app));
    }

    private static void removeNow(Context app) {
        if (closing != null) MAIN.removeCallbacks(closing);
        closing = null;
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
        if (frame == null || closing != null) return;
        CommitmentAlarms.closeIfOver(c);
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
        CommitmentRun.Task task = taskOf(run, current);
        for (int i = 0; task != null && i < task.items.size(); i++) {
            card.addView(itemRow(c, run, task, i));
        }

        // What comes after it, and the way out for a day it doesn't happen.
        String then = thenLine(run, current);
        LinearLayout foot = new LinearLayout(c);
        foot.setGravity(Gravity.CENTER_VERTICAL);
        foot.setPadding(pad, 0, 0, 0);
        foot.addView(AlarmViews.text(c, then == null ? "" : then, 13, 400, AlarmViews.MUTED),
                new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        foot.addView(link(c, "Not today", "No " + WakeText.inLine(run.name()) + " today",
                AlarmViews.MUTED, () -> step(c, run, "notToday")));
        card.addView(foot);
        return card;
    }

    /** A quiet word to tap, with a full touch area. */
    private static TextView link(Context c, String label, String spoken, int ink, Runnable tap) {
        TextView t = AlarmViews.text(c, label, 13, 700, ink);
        t.setGravity(Gravity.CENTER);
        int pad = AlarmViews.dp(c, 16);
        t.setPadding(pad, 0, pad, 0);
        t.setMinHeight(AlarmViews.dp(c, 48));
        t.setContentDescription(spoken);
        t.setOnClickListener(v -> tap.run());
        return t;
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
        CommitmentRun.Task task = taskOf(run, current);
        int itemsLeft = task == null ? 0 : task.itemsLeft();
        String name = arriving ? arrivalLabel(run) : task == null ? "" : task.name;

        SwipeBand band = new SwipeBand(c);
        band.addView(itemsLeft > 0
                        ? strip(c, itemsLeft + " LEFT", SKIP_GREY, AlarmViews.MUTED, Gravity.START)
                        : strip(c, "DONE", AlarmViews.SEA, AlarmViews.ON, Gravity.START),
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
        boolean asking = itemsLeft > 0 && task.id.equals(askedFor);
        words.addView(AlarmViews.kick(c, asking ? ask(itemsLeft) : "NOW"));
        TextView title = AlarmViews.text(c, name, 18, 800, AlarmViews.INK);
        title.setMaxLines(2);
        words.addView(title);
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
        band.setFront(front, "Now: " + (itemsLeft > 0 ? name + ". " + ask(itemsLeft) : name));
        if (arriving) band.setLabels("I'm here", "Not going today");
        band.blocked = itemsLeft > 0;
        band.onDone = itemsLeft == 0 ? () -> step(c, run, "done") : () -> {
            askedFor = current;
            band.announceForAccessibility(ask(itemsLeft));
            draw(c);
        };
        band.onSkip = () -> step(c, run, "skip");
        band.addView(front, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT));
        return band;
    }

    /** "Tick or skip these 2 first" */
    private static String ask(int left) {
        return left == 1 ? "Tick or skip the last one first"
                : "Tick or skip these " + left + " first";
    }

    private static CommitmentRun.Task taskOf(CommitmentRun run, String id) {
        for (CommitmentRun.Task t : run.tasks) if (t.id.equals(id)) return t;
        return null;
    }

    /**
     * A small item under the band, a dot on a line: tap to tick, swipe left to skip; a tap on a
     * ticked or skipped one opens it again.
     */
    private static View itemRow(Context c, CommitmentRun run, CommitmentRun.Task task, int index) {
        CommitmentRun.Item item = task.items.get(index);
        boolean open = item.open();
        boolean skipped = "skipped".equals(item.status);
        LinearLayout front = new LinearLayout(c);
        front.setGravity(Gravity.CENTER_VERTICAL);
        front.setBackgroundColor(BAND_TINT);
        int pad = AlarmViews.dp(c, 16);
        front.setPadding(pad, 0, pad, 0);

        FrameLayout rail = new FrameLayout(c);
        View line = new View(c);
        line.setBackgroundColor(ITEM_LINE);
        rail.addView(line, new FrameLayout.LayoutParams(AlarmViews.dp(c, 2),
                FrameLayout.LayoutParams.MATCH_PARENT, Gravity.CENTER_HORIZONTAL));
        View dot = new View(c);
        GradientDrawable round = new GradientDrawable();
        round.setShape(GradientDrawable.OVAL);
        round.setColor(open ? Color.WHITE : skipped ? BAND_TINT : AlarmViews.SEA);
        if (open || skipped) {
            boolean asking = open && task.id.equals(askedFor);
            round.setStroke(AlarmViews.dp(c, asking ? 3 : 2),
                    asking ? AlarmViews.ON : open ? ITEM_EDGE : ITEM_SKIPPED);
        }
        dot.setBackground(round);
        int size = AlarmViews.dp(c, 14);
        rail.addView(dot, new FrameLayout.LayoutParams(size, size, Gravity.CENTER));
        front.addView(rail, new LinearLayout.LayoutParams(size,
                LinearLayout.LayoutParams.MATCH_PARENT));

        TextView name = AlarmViews.text(c, item.name, 16, open ? 600 : 400,
                open ? AlarmViews.INK : AlarmViews.MUTED);
        name.setMaxLines(1);
        name.setEllipsize(android.text.TextUtils.TruncateAt.END);
        if (skipped) name.setPaintFlags(name.getPaintFlags() | Paint.STRIKE_THRU_TEXT_FLAG);
        LinearLayout.LayoutParams nameLp = new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1);
        nameLp.setMarginStart(AlarmViews.dp(c, 12));
        front.addView(name, nameLp);

        FrameLayout.LayoutParams fill = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT);
        LinearLayout.LayoutParams row = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, AlarmViews.dp(c, 44));
        if (!open) {
            front.setContentDescription(item.name + (skipped ? ", skipped" : ", ticked")
                    + ". Bring it back");
            front.setOnClickListener(v -> markItem(c, run, task, index, "itemOpen"));
            front.setLayoutParams(row);
            return front;
        }
        SwipeBand band = new SwipeBand(c);
        band.addView(strip(c, "DONE", AlarmViews.SEA, AlarmViews.ON, Gravity.START), fill);
        band.addView(strip(c, "SKIP", SKIP_GREY, AlarmViews.MUTED, Gravity.END), fill);
        band.setFront(front, item.name);
        band.setLabels("Tick", "Skip");
        band.onDone = () -> markItem(c, run, task, index, "itemDone");
        band.onSkip = () -> markItem(c, run, task, index, "itemSkip");
        band.onTap = band.onDone;
        band.addView(front, fill);
        band.setLayoutParams(row);
        return band;
    }

    private static void markItem(Context c, CommitmentRun run, CommitmentRun.Task task, int index,
            String action) {
        CommitmentAlarms.readyAct(c, run.id, action, task.id, index);
        draw(c);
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
        CommitmentAlarms.readyAct(c, run.id, action, null, -1);
        CommitmentRun after = CommitmentAlarms.run(c);
        if (after != null && after.id.equals(run.id)
                && after.phase == CommitmentRun.Phase.DONE && !after.unanswered()) {
            finish(c, after);
            return;
        }
        draw(c);
    }

    /**
     * "At the gym. Arrived 8:14, 16 min early." for a moment, then gone; "No gym today." stays a
     * little longer, with Undo.
     */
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
            card.setOrientation(LinearLayout.HORIZONTAL);
            card.setGravity(Gravity.CENTER_VERTICAL);
            card.setPadding(pad, AlarmViews.dp(c, 6), 0, AlarmViews.dp(c, 6));
            card.addView(AlarmViews.text(c, "No " + place + " today.", 17, 800, AlarmViews.INK),
                    new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
            card.addView(link(c, "Undo", "Undo", AlarmViews.SEA, () -> {
                if (closing != null) MAIN.removeCallbacks(closing);
                closing = null;
                step(c, run, "reopen");
            }));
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
        if (closing != null) MAIN.removeCallbacks(closing);
        closing = () -> {
            if (showing == frame) removeNow(c);
        };
        MAIN.postDelayed(closing, run.noGym ? UNDO_SHOWS_MS : DONE_SHOWS_MS);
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
     * width it goes, else it springs back. While {@link #blocked}, a swipe right only gives a
     * little and springs back, then runs onDone, which says why. TalkBack: double tap = done,
     * double tap and hold = skip, both named.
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
        /** A touch that doesn't move; none by default. */
        Runnable onTap;
        boolean blocked;

        SwipeBand(Context context) {
            super(context);
            slop = ViewConfiguration.get(context).getScaledTouchSlop();
            setClipChildren(true);
        }

        void setLabels(String done, String skip) {
            doneLabel = done;
            skipLabel = skip;
        }

        void setFront(View view, String description) {
            front = view;
            view.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            for (int i = 0; i < getChildCount(); i++) {
                getChildAt(i).setImportantForAccessibility(
                        IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            }
            setFocusable(true);
            setContentDescription(description);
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
                    front.setTranslationX(give(e.getRawX() - downX));
                    return true;
                case MotionEvent.ACTION_UP:
                    let(e.getRawX() - downX);
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    slide(0, null);
                    return true;
                default:
                    return true;
            }
        }

        /** How far the front follows a finger that moved {@code dx}. */
        private float give(float dx) {
            float most = AlarmViews.dp(getContext(), 80);
            return blocked && dx > 0 ? Math.min(most, dx * 0.4f) : dx;
        }

        private void let(float dx) {
            float edge = getWidth() / 3f;
            if (onTap != null && Math.abs(dx) < slop) {
                fire(onTap);
            } else if (blocked && dx > edge) {
                slide(0, onDone);
            } else if (dx > edge) {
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
