package build.didi.ankr;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.drawable.Icon;
import android.os.Build;

/**
 * Rings the nudge list on the phone, so it comes with no network (ADR 0022, ADR 0025).
 *
 * - Each new list replaces every alarm (exact, and allowed while the phone dozes).
 * - The same list sent again changes nothing.
 * - Every nudge shows as the one Ankr notification in Ankr's own channel; a new one replaces it.
 * - When the phone is locked, the nudge opens full screen like an alarm ({@link AlarmActivity}).
 */
final class NudgeAlarms {
    /** Ankr's nudge channel. Android fixes a channel's settings once made, hence the new id. */
    static final String CHANNEL = "nudges-v2";
    /** Earlier channels, deleted on start: "nudges" put a badge on the icon (Didi, 2026-12-16). */
    private static final String[] OLD_CHANNELS = {"nudges"};
    static final int NOTIFICATION_ID = 1;
    static final long SNOOZE_MS = 30 * 60 * 1000L;

    static final String ACTION_RING = "build.didi.ankr.RING";
    static final String ACTION_SNOOZE = "build.didi.ankr.SNOOZE";
    static final String EXTRA_NUDGE = "build.didi.ankr.NUDGE";

    // Request codes: list alarms use 0 to armed - 1.
    private static final int SNOOZE_ALARM = 9000;
    private static final int TEST_ALARM = 9001;
    private static final int OPEN_TODAY = 100;
    private static final int OPEN_ADD = 101;
    private static final int OPEN_BED = 102;
    private static final int SNOOZE_BUTTON = 103;
    private static final int FULL_SCREEN = 104;

    private NudgeAlarms() {}

    /** Takes a list from the server. Returns false when it was the list already armed. */
    static boolean replace(Context context, NudgeList list) {
        NudgeStore store = new NudgeStore(context);
        NudgeList old = store.list();
        if (old != null && old.key().equals(list.key())) return false;
        // A new list means something changed (a log, the day closed): the showing nudge and its
        // snooze are out of date.
        cancelAlarms(context, store);
        store.saveSnooze(null);
        notifications(context).cancel(NOTIFICATION_ID);
        store.saveList(list, System.currentTimeMillis());
        arm(context);
        return true;
    }

    /** Arms every stored nudge still to come. Safe to call again: it replaces what was armed. */
    static void arm(Context context) {
        NudgeStore store = new NudgeStore(context);
        cancelAlarms(context, store);
        long now = System.currentTimeMillis();
        NudgeList list = store.list();
        int code = 0;
        if (list != null) {
            for (Nudge nudge : list.all()) {
                if (nudge.at > now) set(context, code, nudge);
                code++;
            }
        }
        store.saveArmed(code);
        Nudge snoozed = store.snooze();
        if (snoozed != null && snoozed.at > now) set(context, SNOOZE_ALARM, snoozed);
    }

    /** In 30 min: clears the nudge and rings it again in 30 minutes, without In 30 min. */
    static void snooze(Context context, Nudge nudge) {
        Nudge again = nudge.snoozedTo(System.currentTimeMillis() + SNOOZE_MS);
        new NudgeStore(context).saveSnooze(again);
        notifications(context).cancel(NOTIFICATION_ID);
        set(context, SNOOZE_ALARM, again);
    }

    /** The Test nudge shortcut: rings a sample nudge in {@code delayMs}, with the link's state. */
    static void ringTest(Context context, long delayMs) {
        NudgeStore store = new NudgeStore(context);
        NudgeList list = store.list();
        String lists = list == null
                ? "No list from the server yet."
                : "Last list: " + list.nudges.size() + " today, received "
                        + android.text.format.DateFormat.getTimeFormat(context)
                                .format(new java.util.Date(store.listAt())) + ".";
        String body = "This is a test. Full screen: " + (canShowFullScreen(context) ? "on" : "off")
                + ". " + lists + "\nFetches:\n" + store.link();
        java.util.List<String> actions = java.util.Arrays.asList(Nudge.LOG, Nudge.SNOOZE);
        String today = new java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                .format(new java.util.Date());
        Nudge test = new Nudge(today + ":test", System.currentTimeMillis() + delayMs,
                "Test nudge", body, actions);
        set(context, TEST_ALARM, test);
    }

    /**
     * False when the stored list no longer has this nudge: a fetch just before it rang brought a
     * new plan (a log, or Going to bed). A snoozed nudge counts while its original is planned.
     */
    static boolean stillPlanned(Context context, Nudge nudge) {
        NudgeList list = new NudgeStore(context).list();
        if (list == null) return true;
        for (Nudge planned : list.all()) {
            if (planned.id.equals(nudge.id)) return true;
        }
        return false;
    }

    /** Called when an alarm rings. */
    static void ring(Context context, Nudge nudge) {
        NudgeStore store = new NudgeStore(context);
        Nudge snoozed = store.snooze();
        if (snoozed != null && snoozed.id.equals(nudge.id) && snoozed.at == nudge.at) {
            store.saveSnooze(null);
        }
        show(context, nudge);
    }

    /** Android 14+ lets people turn full-screen nudges off per app (Settings, Full screen). */
    static boolean canShowFullScreen(Context context) {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE
                || notifications(context).canUseFullScreenIntent();
    }

    static void createChannel(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationChannel channel = new NotificationChannel(
                CHANNEL, "Nudges", NotificationManager.IMPORTANCE_HIGH);
        channel.setDescription("Reminders to eat, from your last log");
        channel.enableVibration(true);
        channel.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        // No badge on the icon: Didi keeps the badge for things to check inside the app.
        channel.setShowBadge(false);
        NotificationManager manager = notifications(context);
        for (String old : OLD_CHANNELS) manager.deleteNotificationChannel(old);
        manager.createNotificationChannel(channel);
    }

    private static void show(Context context, Nudge nudge) {
        createChannel(context);
        Notification.Builder b = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? new Notification.Builder(context, CHANNEL)
                : legacyBuilder(context);
        b.setSmallIcon(R.drawable.ic_nudge)
                .setColor(Color.parseColor("#14B8A6"))
                .setContentTitle(nudge.title)
                .setContentText(nudge.body)
                .setStyle(new Notification.BigTextStyle().bigText(nudge.body))
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setWhen(nudge.at)
                .setShowWhen(true)
                .setAutoCancel(true)
                .setContentIntent(activity(context, OPEN_TODAY, AppLinks.page(context, "/")))
                .setFullScreenIntent(fullScreen(context, nudge), true);
        for (String action : nudge.actions) {
            PendingIntent pi = buttonIntent(context, nudge, action);
            if (pi != null) {
                b.addAction(new Notification.Action.Builder(
                        Icon.createWithResource(context, R.drawable.ic_nudge), label(action), pi)
                        .build());
            }
        }
        notifications(context).notify(NOTIFICATION_ID, b.build());
    }

    @SuppressWarnings("deprecation")
    private static Notification.Builder legacyBuilder(Context context) {
        return new Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL);
    }

    /** The button's words, as in the nudge design (Log food, In 30 min, Going to bed). */
    static String label(String action) {
        switch (action) {
            case Nudge.LOG:
                return "Log food";
            case Nudge.SNOOZE:
                return "In 30 min";
            case Nudge.BED:
                return "Going to bed";
            default:
                return action;
        }
    }

    /** What a button does: Log food opens /add, Going to bed /?bed=<day>, In 30 min snoozes. */
    static PendingIntent buttonIntent(Context context, Nudge nudge, String action) {
        switch (action) {
            case Nudge.LOG:
                return activity(context, OPEN_ADD, AppLinks.page(context, "/add"));
            case Nudge.BED:
                return activity(context, OPEN_BED, AppLinks.page(context, "/", "bed", nudge.day()));
            case Nudge.SNOOZE:
                Intent snooze = new Intent(context, NudgeReceiver.class)
                        .setAction(ACTION_SNOOZE)
                        .putExtra(EXTRA_NUDGE, nudge.toJsonString());
                return PendingIntent.getBroadcast(context, SNOOZE_BUTTON, snooze, flags());
            default:
                return null;
        }
    }

    private static PendingIntent activity(Context context, int code, android.net.Uri uri) {
        return PendingIntent.getActivity(context, code, AppLinks.open(context, uri), flags());
    }

    private static PendingIntent fullScreen(Context context, Nudge nudge) {
        Intent intent = new Intent(context, AlarmActivity.class)
                .putExtra(EXTRA_NUDGE, nudge.toJsonString())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_USER_ACTION);
        return PendingIntent.getActivity(context, FULL_SCREEN, intent, flags());
    }

    private static void set(Context context, int code, Nudge nudge) {
        Intent intent = new Intent(context, NudgeReceiver.class)
                .setAction(ACTION_RING)
                .putExtra(EXTRA_NUDGE, nudge.toJsonString());
        PendingIntent pi = PendingIntent.getBroadcast(context, code, intent, flags());
        AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            // Without exact alarms (not expected: USE_EXACT_ALARM is granted on install), ring
            // within a few minutes rather than not at all.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, nudge.at, pi);
        } else {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, nudge.at, pi);
        }
    }

    private static void cancelAlarms(Context context, NudgeStore store) {
        AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        int armed = store.armed();
        for (int code = 0; code < armed; code++) cancel(context, am, code);
        cancel(context, am, SNOOZE_ALARM);
        store.saveArmed(0);
    }

    private static void cancel(Context context, AlarmManager am, int code) {
        Intent intent = new Intent(context, NudgeReceiver.class).setAction(ACTION_RING);
        PendingIntent pi = PendingIntent.getBroadcast(
                context, code, intent, PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
        if (pi != null) {
            am.cancel(pi);
            pi.cancel();
        }
    }

    private static int flags() {
        return PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
    }

    static NotificationManager notifications(Context context) {
        return (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
    }
}
