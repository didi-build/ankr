package build.didi.ankr;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.KeyguardManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;
import android.service.notification.StatusBarNotification;

/**
 * Rings the nudge list on the phone, so it comes with no network (ADR 0022, ADR 0025).
 *
 * - Each new list replaces every alarm (exact, and allowed while the phone dozes).
 * - The same list sent again changes nothing.
 * - Each nudge is an Android alarm clock (setAlarmClock): the status bar shows the alarm icon and
 *   the next nudge's time, and Doze lets it ring on time (ADR 0026).
 * - Every nudge shows as the one Ankr notification; a new one replaces it. It rings like an alarm:
 *   alarm sound and vibration, repeated until it is handled or {@link #RING_MS} passes, then it
 *   stays as a quiet notification.
 * - The nudge opens full screen ({@link AlarmActivity}): over the lock screen through the
 *   full-screen intent, and over other apps when "Display over other apps" is on for Ankr.
 */
final class NudgeAlarms {
    /**
     * Ankr's ringing nudge channel: alarm sound and vibration (ADR 0026). Android fixes a channel's
     * settings once made, hence the new id.
     */
    static final String CHANNEL = "nudges-v3";
    /** The same nudge once it has rung for {@link #RING_MS}: shown, silent. */
    static final String QUIET_CHANNEL = "nudges-quiet";
    /**
     * Earlier channels, deleted on start: "nudges" put a badge on the icon (Didi, 2026-12-16);
     * "nudges-v2" buzzed once like a message.
     */
    private static final String[] OLD_CHANNELS = {"nudges", "nudges-v2"};
    static final int NOTIFICATION_ID = 1;
    static final long SNOOZE_MS = 30 * 60 * 1000L;
    /** How long a nudge rings before it goes quiet, like an alarm left alone. */
    static final long RING_MS = 60 * 1000L;
    private static final long[] VIBRATION = {0, 800, 600, 800, 600};

    static final String ACTION_RING = "build.didi.ankr.RING";
    static final String ACTION_SNOOZE = "build.didi.ankr.SNOOZE";
    static final String ACTION_QUIET = "build.didi.ankr.QUIET";
    static final String EXTRA_NUDGE = "build.didi.ankr.NUDGE";

    // Request codes: list alarms use 0 to armed - 1.
    private static final int SNOOZE_ALARM = 9000;
    private static final int TEST_ALARM = 9001;
    private static final int QUIET_ALARM = 9002;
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
        // Counted like the fetch log ("fetched N nudges"): today's plus tomorrow's 9:30.
        String lists = list == null
                ? "No list from the server yet."
                : "Last list: " + list.all().size() + " nudges (" + list.nudges.size()
                        + " today, tomorrow's 9:30), received "
                        + android.text.format.DateFormat.getTimeFormat(context)
                                .format(new java.util.Date(store.listAt())) + ".";
        String crash = CrashLog.last(context);
        String body = "This is a test. Full screen: " + (canShowFullScreen(context) ? "on" : "off")
                + ". Over other apps: "
                + (android.provider.Settings.canDrawOverlays(context) ? "on" : "off")
                + ". " + lists + "\nFetches:\n" + store.link()
                + (crash == null ? "" : "\nLast crash: " + crash);
        java.util.List<String> actions = java.util.Arrays.asList(Nudge.LOG, Nudge.SNOOZE);
        String today = new java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                .format(new java.util.Date());
        // The gap comes from the real last log when the list has one, so the test shows it live.
        long sinceAt = 0;
        String sinceName = null;
        if (list != null) {
            for (Nudge n : list.all()) {
                if (n.hasSince()) {
                    sinceAt = n.sinceAt;
                    sinceName = n.sinceName;
                    break;
                }
            }
        }
        Nudge test = new Nudge(today + ":test", System.currentTimeMillis() + delayMs,
                "Test nudge", body, actions, sinceAt, sinceName);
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
        show(context, nudge, true);
        PowerManager power = context.getSystemService(PowerManager.class);
        KeyguardManager keyguard = context.getSystemService(KeyguardManager.class);
        store.saveLink("rang " + nudge.id + " (screen "
                + (power != null && power.isInteractive() ? "on" : "off")
                + (keyguard != null && keyguard.isKeyguardLocked() ? ", locked" : ", unlocked")
                + ", over other apps " + (Settings.canDrawOverlays(context) ? "on" : "off") + ")");
        try {
            setQuietTimer(context, nudge);
            if (canTakeOverScreen(context)) {
                // In use and unlocked: Android would only show a banner, so open the alarm
                // ourselves. Allowed from the background because Display over other apps is on.
                context.startActivity(alarmIntent(context, nudge));
                store.saveLink("opened the alarm screen over other apps");
            }
        } catch (RuntimeException e) {
            CrashLog.save(context, e);
            store.saveLink("after ringing: " + e);
        }
    }

    /**
     * Stops the ringing and leaves the nudge as a quiet notification: {@link #RING_MS} after it
     * rang, or Not now on the full-screen alarm. Does nothing once the nudge was handled (logged,
     * snoozed, swiped away), so nothing comes back.
     */
    static void quiet(Context context, Nudge nudge) {
        if (!ringing(context)) return;
        show(context, nudge, false);
        new NudgeStore(context).saveLink("went quiet: " + nudge.id);
    }

    /** True while the ringing nudge notification is showing. */
    private static boolean ringing(Context context) {
        for (StatusBarNotification shown : notifications(context).getActiveNotifications()) {
            if (shown.getId() != NOTIFICATION_ID) continue;
            return Build.VERSION.SDK_INT < Build.VERSION_CODES.O
                    || CHANNEL.equals(shown.getNotification().getChannelId());
        }
        return false;
    }

    /** True when the phone is on and unlocked and Ankr may draw over other apps (ADR 0026). */
    static boolean canTakeOverScreen(Context context) {
        PowerManager power = context.getSystemService(PowerManager.class);
        KeyguardManager keyguard = context.getSystemService(KeyguardManager.class);
        return power != null && power.isInteractive()
                && keyguard != null && !keyguard.isKeyguardLocked()
                && Settings.canDrawOverlays(context);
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
        channel.setDescription("Reminders to eat, from your last log. Ring like an alarm.");
        channel.setSound(alarmSound(), alarmAudio());
        channel.enableVibration(true);
        channel.setVibrationPattern(VIBRATION);
        channel.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        // No badge on the icon: Didi keeps the badge for things to check inside the app.
        channel.setShowBadge(false);
        NotificationChannel quiet = new NotificationChannel(
                QUIET_CHANNEL, "Nudges after ringing", NotificationManager.IMPORTANCE_LOW);
        quiet.setDescription("A nudge that has rung, kept until you log or swipe it away");
        quiet.setShowBadge(false);
        quiet.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        NotificationManager manager = notifications(context);
        for (String old : OLD_CHANNELS) manager.deleteNotificationChannel(old);
        manager.createNotificationChannel(channel);
        manager.createNotificationChannel(quiet);
    }

    /** The phone's alarm sound, or its notification sound on a phone that has none. */
    private static Uri alarmSound() {
        Uri sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM);
        return sound != null ? sound : RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION);
    }

    /** Plays on the alarm volume, so silent mode doesn't mute it; Do Not Disturb's alarm rule applies. */
    private static AudioAttributes alarmAudio() {
        return new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
    }

    /**
     * Shows the nudge. {@code loud}: rings like an alarm, repeating, and opens full screen when
     * locked. Otherwise the same nudge, silent, without the full-screen alarm.
     */
    private static void show(Context context, Nudge nudge, boolean loud) {
        createChannel(context);
        Notification.Builder b = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? new Notification.Builder(context, loud ? CHANNEL : QUIET_CHANNEL)
                : legacyBuilder(context, loud);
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
                .setOnlyAlertOnce(!loud)
                .setContentIntent(activity(context, OPEN_TODAY, AppLinks.page(context, "/")));
        if (loud) b.setFullScreenIntent(fullScreen(context, nudge), true);
        for (String action : nudge.actions) {
            PendingIntent pi = buttonIntent(context, nudge, action);
            if (pi != null) {
                b.addAction(new Notification.Action.Builder(
                        Icon.createWithResource(context, R.drawable.ic_nudge), label(action), pi)
                        .build());
            }
        }
        Notification notification = b.build();
        // Insistent: the sound and vibration repeat until the nudge is handled or goes quiet.
        if (loud) notification.flags |= Notification.FLAG_INSISTENT;
        notifications(context).notify(NOTIFICATION_ID, notification);
    }

    @SuppressWarnings("deprecation")
    private static Notification.Builder legacyBuilder(Context context, boolean loud) {
        Notification.Builder b = new Notification.Builder(context);
        if (!loud) return b.setPriority(Notification.PRIORITY_LOW);
        return b.setPriority(Notification.PRIORITY_MAX)
                .setSound(alarmSound(), alarmAudio())
                .setVibrate(VIBRATION);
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
        return PendingIntent.getActivity(context, FULL_SCREEN, alarmIntent(context, nudge), flags());
    }

    private static Intent alarmIntent(Context context, Nudge nudge) {
        return new Intent(context, AlarmActivity.class)
                .putExtra(EXTRA_NUDGE, nudge.toJsonString())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_USER_ACTION);
    }

    /** Goes quiet after {@link #RING_MS}; a plain exact alarm, not an alarm clock. */
    private static void setQuietTimer(Context context, Nudge nudge) {
        Intent intent = new Intent(context, NudgeReceiver.class)
                .setAction(ACTION_QUIET)
                .putExtra(EXTRA_NUDGE, nudge.toJsonString());
        PendingIntent pi = PendingIntent.getBroadcast(context, QUIET_ALARM, intent, flags());
        AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        long at = System.currentTimeMillis() + RING_MS;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
        } else {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
        }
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
            // An alarm clock: rings on time even in Doze, and Android shows it as the next alarm.
            PendingIntent today = activity(context, OPEN_TODAY, AppLinks.page(context, "/"));
            am.setAlarmClock(new AlarmManager.AlarmClockInfo(nudge.at, today), pi);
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
