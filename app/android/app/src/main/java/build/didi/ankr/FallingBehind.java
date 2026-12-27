package build.didi.ankr;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.graphics.PixelFormat;
import android.media.AudioAttributes;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

/**
 * "Pack my bag now / or Shower won't fit": the next step should be starting and this one isn't done
 * (ADR 0046; when and what are {@link CommitmentRun#behindAt} and {@link CommitmentRun#behind}). One
 * short buzz and no sound. While the phone is in use it is a small card near the bottom, clear of
 * the floating list and of the header at the top, gone by itself after a few seconds; locked, or
 * without Display over other apps, it is a notification. A tap opens the list.
 */
final class FallingBehind {
    private static final int NOTIFICATION_ID = 7;
    private static final int OPEN_LIST = 9210;
    private static final String CHANNEL = "falling-behind";
    private static final long SHOWS_MS = 8_000;
    private static final long NOTE_LASTS_MS = 10 * 60_000L;
    private static final long[] BUZZ = {0, 120, 90, 120};

    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static FrameLayout showing;

    private FallingBehind() {}

    static void show(Context context, CommitmentRun run, CommitmentRun.Behind words) {
        Context app = context.getApplicationContext();
        if (!NudgeAlarms.canTakeOverScreen(app)) {
            notify(app, run, words);
            return;
        }
        if (AlarmStyle.vibrates(run.alarm)) buzz(app);
        MAIN.post(() -> {
            try {
                removeNow(app);
                FrameLayout view = new FrameLayout(app);
                view.addView(card(app, run, words), new FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.WRAP_CONTENT,
                        FrameLayout.LayoutParams.WRAP_CONTENT));
                app.getSystemService(WindowManager.class).addView(view, params(app));
                showing = view;
                MAIN.postDelayed(() -> {
                    if (showing == view) removeNow(app);
                }, SHOWS_MS);
            } catch (RuntimeException e) {
                // The window was refused: the notification says it instead.
                showing = null;
                CrashLog.save(app, e);
                CommitmentAlarms.log(app, "behind card failed: " + e);
                notify(app, run, words);
            }
        });
    }

    /** Takes it away: a step was taken, or the list is over. Safe from any thread. */
    static void hide(Context context) {
        Context app = context.getApplicationContext();
        WakeAlarms.notifications(app).cancel(NOTIFICATION_ID);
        MAIN.post(() -> removeNow(app));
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

    private static View card(Context c, CommitmentRun run, CommitmentRun.Behind words) {
        LinearLayout card = new LinearLayout(c);
        card.setOrientation(LinearLayout.VERTICAL);
        int side = AlarmViews.dp(c, 18);
        int top = AlarmViews.dp(c, 10);
        card.setPadding(side, top, side, top);
        card.setBackground(AlarmViews.rounded(c, AlarmViews.ON, 18, 0));
        android.widget.TextView title = AlarmViews.text(c, words.title, 16, 800,
                android.graphics.Color.WHITE);
        title.setMaxLines(1);
        title.setEllipsize(android.text.TextUtils.TruncateAt.END);
        card.addView(title);
        card.addView(AlarmViews.text(c, words.text, 14, 400, AlarmViews.EDGE));
        card.setContentDescription(words.title + ", " + words.text + ". Open the checklist");
        card.setOnClickListener(v -> {
            removeNow(c);
            CommitmentAlarms.openReady(c, run.id);
        });
        card.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        return card;
    }

    @SuppressWarnings("deprecation")
    private static WindowManager.LayoutParams params(Context c) {
        int type = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        lp.y = AlarmViews.dp(c, 112);
        lp.windowAnimations = android.R.style.Animation_Toast;
        lp.setTitle("Ankr next step");
        return lp;
    }

    private static void notify(Context c, CommitmentRun run, CommitmentRun.Behind words) {
        createChannel(c);
        Intent page = AppLinks.open(c, AppLinks.page(c, "/ready", "run", run.id));
        Notification.Builder n = WakeAlarms.builder(c, CHANNEL)
                .setContentTitle(words.title)
                .setContentText(words.text)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setContentIntent(PendingIntent.getActivity(c, OPEN_LIST, page,
                        WakeAlarms.flags()))
                .setAutoCancel(true);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) n.setTimeoutAfter(NOTE_LASTS_MS);
        WakeAlarms.notifications(c).notify(NOTIFICATION_ID, n.build());
    }

    private static void createChannel(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationManager manager = WakeAlarms.notifications(context);
        if (manager.getNotificationChannel(CHANNEL) != null) return;
        NotificationChannel behind = new NotificationChannel(CHANNEL, "Next step",
                NotificationManager.IMPORTANCE_HIGH);
        behind.setDescription("A small buzz when the next step should be starting.");
        behind.setSound(null, null);
        behind.enableVibration(true);
        behind.setVibrationPattern(BUZZ);
        behind.setShowBadge(false);
        behind.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        manager.createNotificationChannel(behind);
    }

    @SuppressWarnings("deprecation")
    private static void buzz(Context c) {
        try {
            Vibrator vibrator = c.getSystemService(Vibrator.class);
            if (vibrator == null || !vibrator.hasVibrator()) return;
            // As the other alerts of a list: it buzzes on silent too.
            AudioAttributes audio = new AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build();
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createWaveform(BUZZ, -1), audio);
            } else {
                vibrator.vibrate(BUZZ, -1, audio);
            }
        } catch (RuntimeException e) {
            CommitmentAlarms.log(c, "buzz failed: " + e);
        }
    }
}
