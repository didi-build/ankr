package build.didi.ankr;

import android.app.AlarmManager;
import android.app.KeyguardManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.UUID;

/**
 * The wake alarm (ADR 0031): rings at the wake time from the routine plan the app hands over
 * (lib/alarms/routine_plan.dart, kept by RoutinePlanStore), with the app closed and after a
 * reboot.
 *
 * - Ringing is a foreground service ({@link WakeRingService}): the sound, louder each ring, and
 *   the full-screen First light screen ({@link WakeActivity}) over the lock screen.
 * - Snooze follows the plan's ladder (9, 7, 5, 3 min), then there is no Snooze.
 * - Sliding the sun up stops it; "Still up?" asks 5 min later, and with no answer in 2 min the
 *   alarm rings again without Snooze.
 * - Each change to the morning's run is kept for the app to send ({@link #pendingRuns}): the app
 *   takes them into its outbox (lib/alarms/phone_runs.dart), so they reach the server like logs.
 *
 * Each step is written to the Developer log ("wake: …").
 */
final class WakeAlarms {
    static final String ACTION_RING = "build.didi.ankr.WAKE_RING";
    static final String ACTION_SNOOZE = "build.didi.ankr.WAKE_SNOOZE";
    static final String ACTION_STILL_UP = "build.didi.ankr.WAKE_STILL_UP";
    /** The running morning's timer: what it does follows the run's phase ({@link #timer}). */
    static final String ACTION_TIMER = "build.didi.ankr.WAKE_TIMER";
    static final String EXTRA_DAY = "build.didi.ankr.WAKE_DAY";
    static final String EXTRA_AT = "build.didi.ankr.WAKE_AT";

    /** How long it rings unanswered before it snoozes itself (or, with no Snooze left, stops). */
    static final long RING_MS = 10 * 60 * 1000L;
    /** The wake alarm's own notification, apart from the nudges' (NudgeAlarms uses 1). */
    static final int NOTIFICATION_ID = 2;
    static final String RING_CHANNEL = "wake-ring";
    static final String CHECK_CHANNEL = "wake-check";

    // Request codes, apart from the nudges' (0 to 9003).
    private static final int PLANNED_ALARM = 9100;
    private static final int RUN_ALARM = 9101;
    private static final int OPEN_SCREEN = 9102;
    private static final int SNOOZE_BUTTON = 9103;
    private static final int STILL_UP_BUTTON = 9104;

    private static final String FILE = "ankr.wake";
    private static final String RUN = "run";
    /** Runs waiting for the app: {runId: {id, day, updatedAt, body}}. */
    private static final String PENDING = "pending";

    private WakeAlarms() {}

    // --- What the app hands over and takes --------------------------------------------------

    /** A new plan (or a reboot): arms the next wake alarm, and the running morning's timer. */
    static void arm(Context context) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am == null) return;
        long now = System.currentTimeMillis();
        WakeRun run = run(context);
        am.cancel(runIntent(context));
        if (run != null && run.active()) {
            // Rebooted mid-ring the service is gone, so it rings again straight away.
            long at = run.phase == WakeRun.Phase.RINGING ? now : run.nextAt;
            setRunTimer(context, Math.max(at, now + 1_000));
        }
        JSONObject next = nextPlanned(context, now, run);
        PendingIntent planned = plannedIntent(context, next);
        if (next == null) {
            am.cancel(planned);
            return;
        }
        long at = next.optLong("at");
        setClock(am, at, planned, screenIntent(context));
        log(context, "armed for " + next.optString("day") + " at " + clock(context, at));
    }

    /** Signed out, or wake alarms cleared: nothing rings, and a ringing alarm stops. */
    static void forget(Context context) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am != null) {
            am.cancel(plannedIntent(context, null));
            am.cancel(runIntent(context));
        }
        WakeRingService.stop(context);
        notifications(context).cancel(NOTIFICATION_ID);
        prefs(context).edit().remove(RUN).remove(PENDING).apply();
    }

    /** The runs waiting to be sent, as a JSON array of {id, day, updatedAt, body}. */
    static String pendingRuns(Context context) {
        JSONObject pending = pending(context);
        JSONArray list = new JSONArray();
        java.util.Iterator<String> ids = pending.keys();
        while (ids.hasNext()) list.put(pending.optJSONObject(ids.next()));
        return list.toString();
    }

    /** The app has the runs ({id, updatedAt} each): drops them unless they changed since. */
    static void dropRuns(Context context, String taken) {
        try {
            JSONArray list = new JSONArray(taken);
            JSONObject pending = pending(context);
            for (int i = 0; i < list.length(); i++) {
                JSONObject t = list.getJSONObject(i);
                JSONObject kept = pending.optJSONObject(t.getString("id"));
                if (kept != null && kept.optLong("updatedAt") == t.getLong("updatedAt")) {
                    pending.remove(t.getString("id"));
                }
            }
            prefs(context).edit().putString(PENDING, pending.toString()).apply();
        } catch (JSONException e) {
            log(context, "taken runs not read: " + e);
        }
    }

    // --- The morning, step by step ------------------------------------------------------------

    /** A planned wake alarm went off. Rings unless the plan has changed since it was armed. */
    static void ringPlanned(Context context, String day, long at) {
        JSONObject alarm = plannedAlarm(context, day, at);
        WakeRun run = run(context);
        if (alarm == null) {
            log(context, "skipped " + day + " (no longer planned)");
        } else if (run != null && run.day.equals(day)) {
            log(context, "skipped " + day + " (already rang)");
        } else {
            JSONObject plan = plan(context);
            WakeRun fresh = new WakeRun(UUID.randomUUID().toString(), day, at, alarm,
                    ladder(plan), plan.optInt("stillUpAfterMinutes", 5),
                    plan.optInt("stillUpWaitMinutes", 2));
            fresh.rangAt = System.currentTimeMillis();
            startRinging(context, fresh);
        }
        arm(context);
    }

    /**
     * The running morning's timer went off: a snooze ran out (ring), "Still up?" is due (ask), or
     * it went unanswered (ring, no Snooze). A ring cut off by a reboot rings again.
     */
    static void timer(Context context) {
        WakeRun run = run(context);
        if (run == null || !run.active()) return;
        if (run.phase == WakeRun.Phase.UP) {
            ask(context);
            return;
        }
        if (run.phase == WakeRun.Phase.ASKING) {
            // No answer: back without Snooze.
            run.rangAgain = true;
            run.ring = run.ladder.length;
            log(context, "no answer to Still up?: ringing again, no Snooze");
        }
        startRinging(context, run);
    }

    private static void startRinging(Context context, WakeRun run) {
        run.phase = WakeRun.Phase.RINGING;
        run.nextAt = 0;
        save(context, run);
        log(context, "ringing " + run.day + " (ring " + (run.ring + 1)
                + (run.snoozeMinutes() > 0 ? ", Snooze " + run.snoozeMinutes() + " min" : ", no Snooze")
                + "; " + screenState(context) + ")");
        WakeRingService.start(context, run.ring);
    }

    /** Snooze, on the screen or the notification: rings again after this ring's snooze. */
    static void snooze(Context context) {
        WakeRun run = run(context);
        if (run == null || run.phase != WakeRun.Phase.RINGING || run.snoozeMinutes() == 0) return;
        int minutes = run.snoozeMinutes();
        run.snoozes++;
        run.ring++;
        run.phase = WakeRun.Phase.SNOOZED;
        run.nextAt = System.currentTimeMillis() + minutes * 60_000L;
        save(context, run);
        WakeRingService.stop(context);
        setRunTimer(context, run.nextAt);
        showQuiet(context, "Snoozed · rings again at " + clock(context, run.nextAt));
        log(context, "snoozed " + minutes + " min");
    }

    /** The sun was slid up: quiet now, and "Still up?" in a few minutes. */
    static void up(Context context) {
        WakeRun run = run(context);
        if (run == null || run.phase != WakeRun.Phase.RINGING) return;
        long now = System.currentTimeMillis();
        run.upAt = now;
        run.phase = WakeRun.Phase.UP;
        run.nextAt = now + run.stillUpAfterMinutes * 60_000L;
        save(context, run);
        WakeRingService.stop(context);
        notifications(context).cancel(NOTIFICATION_ID);
        setRunTimer(context, run.nextAt);
        log(context, "up at " + clock(context, now));
    }

    /** Five minutes after: asks "Still up?", and rings again if nobody answers. */
    static void ask(Context context) {
        WakeRun run = run(context);
        if (run == null || run.phase != WakeRun.Phase.UP) return;
        run.phase = WakeRun.Phase.ASKING;
        run.nextAt = System.currentTimeMillis() + run.stillUpWaitMinutes * 60_000L;
        save(context, run);
        setRunTimer(context, run.nextAt);
        showCheck(context);
        if (canOpenScreen(context)) openScreen(context);
        log(context, "asked Still up?");
    }

    /** "I'm up" on "Still up?": the morning's wake alarm is done. */
    static void stillUp(Context context) {
        WakeRun run = run(context);
        if (run == null || run.phase != WakeRun.Phase.ASKING) return;
        run.stillUpAt = System.currentTimeMillis();
        run.phase = WakeRun.Phase.DONE;
        run.nextAt = 0;
        save(context, run);
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am != null) am.cancel(runIntent(context));
        notifications(context).cancel(NOTIFICATION_ID);
        log(context, "still up: done for " + run.day);
        arm(context);
    }

    /** Rang {@link #RING_MS} with no answer: snoozes itself, or stops with no Snooze left. */
    static void timedOut(Context context) {
        WakeRun run = run(context);
        if (run == null || run.phase != WakeRun.Phase.RINGING) return;
        if (run.snoozeMinutes() > 0) {
            log(context, "no answer while ringing: snoozing");
            snooze(context);
            return;
        }
        run.phase = WakeRun.Phase.DONE;
        save(context, run);
        WakeRingService.stop(context);
        showQuiet(context, "Rang at " + clock(context, run.rangAt) + " with no answer");
        log(context, "no answer while ringing, no Snooze left: stopped");
        arm(context);
    }

    /** The morning's run, or null. */
    static WakeRun run(Context context) {
        return WakeRun.parse(prefs(context).getString(RUN, null));
    }

    // --- Alarms --------------------------------------------------------------------------------

    /**
     * The running morning's one timer (snooze end, "Still up?", no answer), as an alarm clock so
     * Doze lets it go off on time. A new one replaces the last.
     */
    private static void setRunTimer(Context context, long at) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am == null) return;
        setClock(am, at, runIntent(context), screenIntent(context));
    }

    private static void setClock(AlarmManager am, long at, PendingIntent operation,
            PendingIntent show) {
        try {
            am.setAlarmClock(new AlarmManager.AlarmClockInfo(at, show), operation);
        } catch (SecurityException e) {
            // Exact alarms not allowed (Android 12 without the permission): ring a little late.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation);
        }
    }

    /** One PendingIntent for the run's timer, so setting one replaces the last. */
    private static PendingIntent runIntent(Context context) {
        Intent intent = new Intent(context, WakeReceiver.class).setAction(ACTION_TIMER);
        return PendingIntent.getBroadcast(context, RUN_ALARM, intent, flags());
    }

    private static PendingIntent plannedIntent(Context context, JSONObject alarm) {
        Intent intent = new Intent(context, WakeReceiver.class).setAction(ACTION_RING);
        if (alarm != null) {
            intent.putExtra(EXTRA_DAY, alarm.optString("day"))
                    .putExtra(EXTRA_AT, alarm.optLong("at"));
        }
        return PendingIntent.getBroadcast(context, PLANNED_ALARM, intent, flags());
    }

    /** The plan's next wake alarm after now, on a day the running morning doesn't cover. */
    private static JSONObject nextPlanned(Context context, long now, WakeRun run) {
        JSONArray alarms = plan(context).optJSONArray("alarms");
        if (alarms == null) return null;
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a == null || !"wake".equals(a.optString("kind"))) continue;
            if (a.optLong("at") <= now) continue;
            if (run != null && run.day.equals(a.optString("day"))) continue;
            return a;
        }
        return null;
    }

    private static JSONObject plannedAlarm(Context context, String day, long at) {
        JSONArray alarms = plan(context).optJSONArray("alarms");
        if (alarms == null || day == null) return null;
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a != null && "wake".equals(a.optString("kind")) && day.equals(a.optString("day"))
                    && a.optLong("at") == at) {
                return a;
            }
        }
        return null;
    }

    /** The plan's commitment alarm on {@code day} (for "Gym alarm rings at 8:00"), or null. */
    static JSONObject commitmentOn(Context context, String day) {
        JSONArray alarms = plan(context).optJSONArray("alarms");
        if (alarms == null) return null;
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a != null && "commitment".equals(a.optString("kind"))
                    && day.equals(a.optString("day"))) {
                return a;
            }
        }
        return null;
    }

    private static JSONObject plan(Context context) {
        JSONObject plan = new RoutinePlanStore(context).plan();
        return plan != null ? plan : new JSONObject();
    }

    private static int[] ladder(JSONObject plan) {
        JSONArray steps = plan.optJSONArray("snoozes");
        if (steps == null) return new int[] {9, 7, 5, 3};
        int[] ladder = new int[steps.length()];
        for (int i = 0; i < ladder.length; i++) ladder[i] = steps.optInt(i);
        return ladder;
    }

    // --- Screens and notifications -------------------------------------------------------------

    /** Opens the First light screen; the full-screen intent covers the locked phone. */
    static void openScreen(Context context) {
        try {
            context.startActivity(screen(context));
        } catch (RuntimeException e) {
            log(context, "screen not opened: " + e);
        }
    }

    /** Over other apps (an exemption to Android's background start rule) or the lock screen. */
    static boolean canOpenScreen(Context context) {
        return Settings.canDrawOverlays(context);
    }

    static Intent screen(Context context) {
        return new Intent(context, WakeActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_USER_ACTION);
    }

    static PendingIntent screenIntent(Context context) {
        return PendingIntent.getActivity(context, OPEN_SCREEN, screen(context), flags());
    }

    static PendingIntent snoozeIntent(Context context) {
        Intent intent = new Intent(context, WakeReceiver.class).setAction(ACTION_SNOOZE);
        return PendingIntent.getBroadcast(context, SNOOZE_BUTTON, intent, flags());
    }

    /** The ringing notification, owned by the service while it rings. */
    static Notification ringing(Context context, WakeRun run) {
        createChannels(context);
        Notification.Builder b = builder(context, RING_CHANNEL)
                .setContentTitle("Wake up")
                .setContentText(run == null ? "Slide the sun up" : WakeText.coming(run,
                        System.currentTimeMillis()))
                .setCategory(Notification.CATEGORY_ALARM)
                .setOngoing(true)
                .setContentIntent(screenIntent(context))
                .setFullScreenIntent(screenIntent(context), true);
        if (run != null && run.snoozeMinutes() > 0) {
            b.addAction(new Notification.Action.Builder(
                    Icon.createWithResource(context, R.drawable.ic_nudge),
                    "Snooze · " + run.snoozeMinutes() + " min", snoozeIntent(context)).build());
        }
        return b.build();
    }

    private static void showCheck(Context context) {
        createChannels(context);
        Intent stillUp = new Intent(context, WakeReceiver.class).setAction(ACTION_STILL_UP);
        Notification n = builder(context, CHECK_CHANNEL)
                .setContentTitle("Still up?")
                .setContentText("No answer in 2 min and the alarm comes back.")
                .setCategory(Notification.CATEGORY_ALARM)
                .setOngoing(true)
                .setContentIntent(screenIntent(context))
                .setFullScreenIntent(screenIntent(context), true)
                .addAction(new Notification.Action.Builder(
                        Icon.createWithResource(context, R.drawable.ic_nudge), "I'm up",
                        PendingIntent.getBroadcast(context, STILL_UP_BUTTON, stillUp, flags()))
                        .build())
                .build();
        notifications(context).notify(NOTIFICATION_ID, n);
    }

    private static void showQuiet(Context context, String text) {
        NudgeAlarms.createChannel(context);
        Notification n = builder(context, NudgeAlarms.QUIET_CHANNEL)
                .setContentTitle("Wake alarm")
                .setContentText(text)
                .setContentIntent(screenIntent(context))
                .setAutoCancel(true)
                .build();
        notifications(context).notify(NOTIFICATION_ID, n);
    }

    @SuppressWarnings("deprecation")
    private static Notification.Builder builder(Context context, String channel) {
        Notification.Builder b = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? new Notification.Builder(context, channel)
                : new Notification.Builder(context).setPriority(Notification.PRIORITY_MAX);
        return b.setSmallIcon(R.drawable.ic_nudge)
                .setColor(Color.parseColor("#14B8A6"))
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setShowWhen(false);
    }

    /**
     * Ringing: high, silent (the service plays the sound, louder each ring, and vibrates).
     * "Still up?": high, with the phone's notification sound, so it's heard but isn't an alarm.
     */
    static void createChannels(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationManager manager = notifications(context);
        if (manager.getNotificationChannel(RING_CHANNEL) == null) {
            NotificationChannel ring = new NotificationChannel(RING_CHANNEL, "Wake alarm",
                    NotificationManager.IMPORTANCE_HIGH);
            ring.setDescription("The wake alarm while it rings (Ankr, My rhythm › Wake up).");
            ring.setSound(null, null);
            ring.enableVibration(false);
            ring.setShowBadge(false);
            ring.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
            manager.createNotificationChannel(ring);
        }
        if (manager.getNotificationChannel(CHECK_CHANNEL) == null) {
            NotificationChannel check = new NotificationChannel(CHECK_CHANNEL, "Still up?",
                    NotificationManager.IMPORTANCE_HIGH);
            check.setDescription("Checks you're still up a few minutes after the wake alarm.");
            check.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                    new AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build());
            check.enableVibration(true);
            check.setVibrationPattern(new long[] {0, 400, 250, 400});
            check.setShowBadge(false);
            check.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
            manager.createNotificationChannel(check);
        }
    }

    // --- Keeping ------------------------------------------------------------------------------

    private static void save(Context context, WakeRun run) {
        run.updatedAt = Math.max(System.currentTimeMillis(), run.updatedAt + 1);
        JSONObject pending = pending(context);
        try {
            pending.put(run.id, new JSONObject()
                    .put("id", run.id)
                    .put("day", run.day)
                    .put("updatedAt", run.updatedAt)
                    .put("body", run.body()));
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
        prefs(context).edit()
                .putString(RUN, run.toJsonString())
                .putString(PENDING, pending.toString())
                .apply();
    }

    private static JSONObject pending(Context context) {
        try {
            return new JSONObject(prefs(context).getString(PENDING, "{}"));
        } catch (JSONException e) {
            return new JSONObject();
        }
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(FILE, Context.MODE_PRIVATE);
    }

    static NotificationManager notifications(Context context) {
        return context.getSystemService(NotificationManager.class);
    }

    private static int flags() {
        return PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
    }

    static String clock(Context context, long at) {
        return android.text.format.DateFormat.getTimeFormat(context).format(new java.util.Date(at));
    }

    private static String screenState(Context context) {
        PowerManager power = context.getSystemService(PowerManager.class);
        KeyguardManager keyguard = context.getSystemService(KeyguardManager.class);
        return "screen " + (power != null && power.isInteractive() ? "on" : "off")
                + (keyguard != null && keyguard.isKeyguardLocked() ? ", locked" : ", unlocked")
                + ", over other apps " + (Settings.canDrawOverlays(context) ? "on" : "off")
                + ", full screen " + (NudgeAlarms.canShowFullScreen(context) ? "on" : "off");
    }

    static void log(Context context, String step) {
        new NudgeStore(context).saveLink("wake: " + step);
    }
}
