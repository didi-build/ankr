package build.didi.ankr;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.Ringtone;
import android.media.RingtoneManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

/**
 * "Leave in 5 min", a few minutes before it's time to head out (ADR 0043): what it is for, the
 * steps still open, and [Show my list] [I'm heading out]. One short sound and a vibration, not a
 * ringing alarm. While the phone is in use it is a card over the app, there until one is chosen
 * or it is long past ({@link #GIVE_UP_MINUTES}); locked, or without Display over other apps, it is
 * a notification with the same two buttons. A routine with a time to be ready by, and nowhere to be
 * (ADR 0044), says "5 min left" and [I'm ready] the same way.
 */
final class LeaveSoon {
    private static final int NOTIFICATION_ID = 6;
    private static final int SHOW_LIST = 9207;
    private static final int HEAD_OUT = 9208;
    private static final String CHANNEL = "leave-soon";
    private static final int GIVE_UP_MINUTES = 15;
    private static final long TICK_MS = 15_000;
    private static final long[] VIBRATION = {0, 400, 250, 400};

    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static FrameLayout showing;
    /** Kept while it plays, or it is collected and stops. */
    private static Ringtone sound;

    private LeaveSoon() {}

    /** Says it for the current list, unless it's left already, over, or ringing again. */
    static void show(Context context) {
        Context app = context.getApplicationContext();
        CommitmentRun run = CommitmentAlarms.run(app);
        if (!due(run)) return;
        boolean banner = !AlarmStyle.asCard(run.alarm) && NudgeAlarms.canTakeOverScreen(app);
        CommitmentAlarms.log(app, "leave soon: " + run.name() + (banner ? " (banner)" : ""));
        if (!banner) {
            notify(app, run);
            return;
        }
        chime(app, AlarmStyle.vibrates(run.alarm));
        MAIN.post(() -> {
            try {
                removeNow(app);
                FrameLayout view = new FrameLayout(app);
                fill(app, view, run);
                app.getSystemService(WindowManager.class).addView(view, params());
                showing = view;
                AlarmViews.lightScreen(app, "ankr:leave-soon");
                MAIN.postDelayed(new Runnable() {
                    @Override
                    public void run() {
                        if (showing != view) return;
                        CommitmentRun now = CommitmentAlarms.run(app);
                        if (!due(now)) {
                            removeNow(app);
                            return;
                        }
                        fill(app, view, now);
                        MAIN.postDelayed(this, TICK_MS);
                    }
                }, TICK_MS);
            } catch (RuntimeException e) {
                // The window was refused: the notification says it instead.
                showing = null;
                CrashLog.save(app, e);
                CommitmentAlarms.log(app, "leave banner failed: " + e);
                notify(app, run);
            }
        });
    }

    /** Takes it away: left, over, or another list began. Safe from any thread. */
    static void hide(Context context) {
        Context app = context.getApplicationContext();
        WakeAlarms.notifications(app).cancel(NOTIFICATION_ID);
        MAIN.post(() -> removeNow(app));
    }

    private static boolean due(CommitmentRun run) {
        if (run == null || run.lastCall() == 0) return false;
        if (run.phase != CommitmentRun.Phase.STARTED && run.phase != CommitmentRun.Phase.QUIET) {
            return false;
        }
        return CommitmentText.left(run, System.currentTimeMillis()) > -GIVE_UP_MINUTES;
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

    // --- Words --------------------------------------------------------------------------------

    /** "For Movie at 3:00", "To be there by 2:30", "To be ready by 2:30" */
    private static String what(Context c, CommitmentRun run) {
        if (run.aimed()) {
            return (run.toBeReady() ? "To be ready by " : "To be there by ")
                    + WakeAlarms.clock(c, run.startAt());
        }
        return "For " + run.inLine() + " at " + WakeAlarms.clock(c, run.startAt());
    }

    private static String goLabel(CommitmentRun run) {
        return run.toBeReady() ? "I'm ready" : "I'm heading out";
    }

    /** "Still open: get dressed, bag", or null with every step done. */
    private static String stillOpen(CommitmentRun run) {
        StringBuilder names = new StringBuilder();
        for (CommitmentRun.Task t : run.tasks) {
            if (!t.open()) continue;
            names.append(names.length() == 0 ? "Still open: " : ", ")
                    .append(WakeText.inLine(t.name));
        }
        return names.length() == 0 ? null : names.toString();
    }

    // --- The card over the app in use -----------------------------------------------------------

    @SuppressWarnings("deprecation")
    private static WindowManager.LayoutParams params() {
        int type = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP;
        lp.windowAnimations = android.R.style.Animation_Toast;
        lp.setTitle("Ankr time to leave");
        return lp;
    }

    private static void fill(Context c, FrameLayout frame, CommitmentRun run) {
        frame.removeAllViews();
        int left = CommitmentText.left(run, System.currentTimeMillis());
        LinearLayout card = new LinearLayout(c);
        card.setOrientation(LinearLayout.VERTICAL);
        int pad = AlarmViews.dp(c, 16);
        card.setPadding(pad, AlarmViews.dp(c, 14), pad, AlarmViews.dp(c, 14));
        card.setBackground(AlarmViews.rounded(c, Color.WHITE, 22, 0));
        card.setElevation(AlarmViews.dp(c, 12));
        // Its touches stay its own.
        card.setClickable(true);

        card.addView(AlarmViews.text(c, CommitmentText.lastCall(run, left), 28, 800,
                left < 0 ? CommitmentText.RED : AlarmViews.INK));
        card.addView(AlarmViews.text(c, what(c, run), 15, 600, AlarmViews.INK), below(c, 2));
        String open = stillOpen(run);
        if (open != null) {
            card.addView(AlarmViews.text(c, open, 14, 400, AlarmViews.MUTED), below(c, 4));
        }

        LinearLayout buttons = new LinearLayout(c);
        Button list = AlarmViews.button(c, "Show my list", 15, AlarmViews.ON, AlarmViews.GROUND,
                14, 0);
        list.setOnClickListener(v -> {
            removeNow(c);
            CommitmentAlarms.openReady(c, run.id);
        });
        LinearLayout.LayoutParams listLp = new LinearLayout.LayoutParams(0,
                AlarmViews.dp(c, 48), 1);
        listLp.rightMargin = AlarmViews.dp(c, 8);
        buttons.addView(list, listLp);
        Button go = AlarmViews.button(c, goLabel(run), 15, AlarmViews.ON, AlarmViews.SEA,
                14, 0);
        go.setOnClickListener(v -> {
            removeNow(c);
            CommitmentAlarms.go(c);
            CommitmentAlarms.openReady(c, run.id);
        });
        buttons.addView(go, new LinearLayout.LayoutParams(0, AlarmViews.dp(c, 48), 1));
        card.addView(buttons, below(c, 12));

        FrameLayout.LayoutParams cardLp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT);
        int margin = AlarmViews.dp(c, 12);
        cardLp.setMargins(margin, AlarmViews.dp(c, 8), margin, margin);
        frame.addView(card, cardLp);
    }

    private static LinearLayout.LayoutParams below(Context c, int top) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = AlarmViews.dp(c, top);
        return lp;
    }

    // --- The notification, and the sound ----------------------------------------------------------

    private static void notify(Context c, CommitmentRun run) {
        createChannel(c);
        Intent page = AppLinks.open(c, AppLinks.page(c, "/ready", "run", run.id));
        PendingIntent list = PendingIntent.getActivity(c, SHOW_LIST, page, WakeAlarms.flags());
        PendingIntent go = PendingIntent.getBroadcast(c, HEAD_OUT,
                new Intent(c, CommitmentReceiver.class)
                        .setAction(CommitmentAlarms.ACTION_HEAD_OUT),
                WakeAlarms.flags());
        String open = stillOpen(run);
        String text = what(c, run) + (open == null ? "" : " · " + open);
        // The time, not the minutes: it isn't written again as they pass.
        Notification n = WakeAlarms.builder(c, CHANNEL)
                .setContentTitle((run.toBeReady() ? "Ready by " : "Leave at ")
                        + WakeAlarms.clock(c, run.lastCall()))
                .setContentText(text)
                .setStyle(new Notification.BigTextStyle().bigText(text))
                .setCategory(Notification.CATEGORY_ALARM)
                .setContentIntent(list)
                .setAutoCancel(true)
                .addAction(action(c, "Show my list", list))
                .addAction(action(c, goLabel(run), go))
                .build();
        WakeAlarms.notifications(c).notify(NOTIFICATION_ID, n);
    }

    private static Notification.Action action(Context c, String label, PendingIntent pi) {
        return new Notification.Action.Builder(
                Icon.createWithResource(c, R.drawable.ic_nudge), label, pi).build();
    }

    private static AudioAttributes audio() {
        return new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
    }

    private static void createChannel(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationManager manager = WakeAlarms.notifications(context);
        if (manager.getNotificationChannel(CHANNEL) != null) return;
        NotificationChannel leave = new NotificationChannel(CHANNEL, "Time to leave",
                NotificationManager.IMPORTANCE_HIGH);
        leave.setDescription("A few minutes before you need to head out.");
        leave.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION), audio());
        leave.enableVibration(true);
        leave.setVibrationPattern(VIBRATION);
        leave.setShowBadge(false);
        leave.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        manager.createNotificationChannel(leave);
    }

    /** What the channel does, for the card, which has no notification. */
    @SuppressWarnings("deprecation")
    private static void chime(Context c, boolean vibrates) {
        try {
            sound = RingtoneManager.getRingtone(c,
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION));
            if (sound != null) {
                sound.setAudioAttributes(audio());
                sound.play();
            }
            Vibrator vibrator = c.getSystemService(Vibrator.class);
            if (!vibrates || vibrator == null || !vibrator.hasVibrator()) return;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createWaveform(VIBRATION, -1), audio());
            } else {
                vibrator.vibrate(VIBRATION, -1, audio());
            }
        } catch (RuntimeException e) {
            CommitmentAlarms.log(c, "leave sound failed: " + e);
        }
    }
}
