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
 * - How a nudge shows follows My rhythm ({@link Alerts}, ADR 0027):
 *   - Alarms on: it rings like an alarm (alarm volume, repeating, {@link #RING_MS}), as the large
 *     banner over other apps while the phone is in use ({@link BannerOverlay}) and as the full
 *     anchor screen when it's locked ({@link AlarmActivity}, through the full-screen intent).
 *   - Alarms off, Notifications on: a plain notification, in the bar and/or as a pop-up.
 *   - Keep it pinned: an ongoing notification ("3h 12m since breakfast") until a log or a snooze.
 * - There is one Ankr notification; a new one replaces it.
 */
final class NudgeAlarms {
    /** Shown after a nudge has rung, and the pinned notification: no sound. */
    static final String QUIET_CHANNEL = "nudges-quiet";
    /**
     * Earlier channels, deleted on start: "nudges" put a badge on the icon (Didi, 2026-12-16);
     * "nudges-v2" buzzed once like a message; "nudges-v3" was the one alarm channel before
     * My rhythm's sound and vibrate switches (channels are made per setting now, see
     * {@link #channel}).
     */
    private static final String[] OLD_CHANNELS = {"nudges", "nudges-v2", "nudges-v3"};
    static final int NOTIFICATION_ID = 1;
    /** How long a nudge rings before it goes quiet, like an alarm left alone. */
    static final long RING_MS = 60 * 1000L;
    /** A pop-up without the bar: how long it stays before it goes away. */
    private static final long POPUP_ONLY_MS = 8_000;
    private static final long[] VIBRATION = {0, 800, 600, 800, 600};
    private static final long[] SOFT_VIBRATION = {0, 250, 200, 250};

    static final String ACTION_RING = "build.didi.ankr.RING";
    static final String ACTION_SNOOZE = "build.didi.ankr.SNOOZE";
    static final String ACTION_QUIET = "build.didi.ankr.QUIET";
    static final String ACTION_DISMISSED = "build.didi.ankr.DISMISSED";
    static final String EXTRA_NUDGE = "build.didi.ankr.NUDGE";
    /** On the notification: which part of its life it shows (ringing, quiet, pinned, snoozed). */
    private static final String EXTRA_STATE = "build.didi.ankr.STATE";

    private enum State { RINGING, QUIET, PINNED, SNOOZED }

    // Request codes: list alarms use 0 to armed - 1.
    private static final int SNOOZE_ALARM = 9000;
    private static final int TEST_ALARM = 9001;
    private static final int QUIET_ALARM = 9003;
    private static final int OPEN_TODAY = 100;
    private static final int OPEN_ADD = 101;
    private static final int OPEN_BED = 102;
    private static final int SNOOZE_BUTTON = 103;
    private static final int FULL_SCREEN = 104;
    private static final int DISMISSED = 105;

    private NudgeAlarms() {}

    /** The settings to ring with: the last list's, or the old behaviour before any list. */
    static Alerts alerts(Context context) {
        NudgeList list = new NudgeStore(context).list();
        return list == null ? Alerts.LEGACY : list.alertsOrLegacy();
    }

    /** Today's log times from the last list (the banner's knots). */
    static java.util.List<Long> logs(Context context) {
        NudgeList list = new NudgeStore(context).list();
        return list == null ? java.util.Collections.emptyList() : list.logs;
    }

    /** Takes a list from the app. Returns false when it was the list already armed. */
    static boolean replace(Context context, NudgeList list) {
        NudgeStore store = new NudgeStore(context);
        NudgeList old = store.list();
        if (old != null && old.key().equals(list.key())) {
            // Same nudges; the settings or today's logs may still have changed: keep them, and
            // the showing nudge and its snooze with them.
            if (!old.fullKey().equals(list.fullKey())) {
                store.saveList(list, System.currentTimeMillis());
                if (!list.alertsOrLegacy().keepPinned()) unpinShowing(context);
            }
            refreshPinned(context);
            return false;
        }
        // A new list means something changed (a log, the day closed): the showing nudge and its
        // snooze are out of date.
        cancelAlarms(context, store);
        store.saveSnooze(null);
        clear(context);
        store.saveList(list, System.currentTimeMillis());
        arm(context);
        return true;
    }

    /** Signed out or the account deleted: no nudges at all until a new list comes. */
    static void forget(Context context) {
        NudgeStore store = new NudgeStore(context);
        cancelAlarms(context, store);
        store.saveSnooze(null);
        store.forgetList();
        clear(context);
    }

    /** Takes the nudge off the screen: the notification, the banner and the quiet timer. */
    static void clear(Context context) {
        AlarmSound.stop();
        notifications(context).cancel(NOTIFICATION_ID);
        BannerOverlay.hide(context);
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

    /**
     * Snooze (In 30 min, or a swipe on the banner): clears the nudge and rings it again after the
     * snooze length from My rhythm, without the snooze button. Pinned: the pinned notification
     * says when it's back.
     */
    static void snooze(Context context, Nudge nudge) {
        Alerts alerts = alerts(context);
        Nudge again = nudge.snoozedTo(System.currentTimeMillis() + alerts.snoozeMs());
        new NudgeStore(context).saveSnooze(again);
        clear(context);
        set(context, SNOOZE_ALARM, again);
        if (alerts.keepPinned()) show(context, again, alerts, State.SNOOZED, false);
        new NudgeStore(context).saveLink("snoozed " + nudge.id + " for "
                + alerts.snoozeMinutes + " min");
    }

    /**
     * Opening Ankr means the nudge was seen: stop the ringing. A pinned nudge stays pinned until
     * a log or a snooze; anything else goes away. {@code logging}: Log food was chosen, so even
     * a pinned nudge goes (the next list, after the log, would clear it anyway).
     */
    static void seen(Context context, boolean logging) {
        AlarmSound.stop();
        BannerOverlay.hide(context);
        Nudge showing = showingNudge(context);
        State state = showingState(context);
        if (!logging && showing != null && alerts(context).keepPinned()
                && state != State.SNOOZED) {
            show(context, showing, alerts(context), State.PINNED, false);
            return;
        }
        if (logging || state != State.SNOOZED) notifications(context).cancel(NOTIFICATION_ID);
    }

    /** Test nudge (Account › Developer, the Developer log): rings a sample in {@code delayMs}. */
    static void ringTest(Context context, long delayMs) {
        NudgeStore store = new NudgeStore(context);
        NudgeList list = store.list();
        // The Developer log has the details; the test says only what it is.
        String body = "This is a test nudge.";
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
     * False when the stored list no longer has this nudge: the app planned again just before it
     * rang (a log, or Going to bed). A snoozed nudge counts while its original is planned.
     */
    static boolean stillPlanned(Context context, Nudge nudge) {
        NudgeList list = new NudgeStore(context).list();
        if (list == null) return true;
        for (Nudge planned : list.all()) {
            if (planned.id.equals(nudge.id)) return true;
        }
        return false;
    }

    /** Called when an alarm rings: shows the nudge the way My rhythm says. */
    static void ring(Context context, Nudge nudge) {
        ring(context, nudge, () -> {});
    }

    /**
     * Rings {@code nudge}; {@code shown} runs once the banner has drawn, or straight away when
     * there is no banner (the receiver stays alive until then, see {@link NudgeReceiver}).
     */
    static void ring(Context context, Nudge nudge, Runnable whenShown) {
        java.util.concurrent.atomic.AtomicBoolean ran = new java.util.concurrent.atomic.AtomicBoolean();
        Runnable shown = () -> {
            if (!ran.getAndSet(true)) whenShown.run();
        };
        boolean[] handedOver = {false};
        try {
            handedOver[0] = ringNow(context, nudge, shown);
        } finally {
            if (!handedOver[0]) shown.run();
        }
    }

    /** True when {@link BannerOverlay} took {@code shown} and will run it. */
    private static boolean ringNow(Context context, Nudge nudge, Runnable shown) {
        NudgeStore store = new NudgeStore(context);
        Nudge snoozed = store.snooze();
        if (snoozed != null && snoozed.id.equals(nudge.id) && snoozed.at == nudge.at) {
            store.saveSnooze(null);
        }
        Alerts alerts = alerts(context);
        boolean test = nudge.id.endsWith(":test");
        if (alerts.silent()) {
            if (!test) {
                store.saveLink("skipped " + nudge.id + " (nudges, notifications and alarms off)");
                return false;
            }
            // A test with everything off still shows what an alarm looks like.
            alerts = Alerts.LEGACY;
        }
        PowerManager power = context.getSystemService(PowerManager.class);
        KeyguardManager keyguard = context.getSystemService(KeyguardManager.class);
        boolean banner = alerts.alarm() && canTakeOverScreen(context);
        store.saveLink("rang " + nudge.id + " (screen "
                + (power != null && power.isInteractive() ? "on" : "off")
                + (keyguard != null && keyguard.isKeyguardLocked() ? ", locked" : ", unlocked")
                + ", over other apps " + (Settings.canDrawOverlays(context) ? "on" : "off")
                + "; " + (alerts.alarm() ? (banner ? "alarm banner" : "alarm") : "notification")
                + ")");
        // Start quiet, then louder: the app plays the alarm itself, but only while a screen of
        // its own keeps it running (the banner, or the anchor screen over the lock screen).
        boolean locked = keyguard != null && keyguard.isKeyguardLocked()
                || power != null && !power.isInteractive();
        boolean ramp = alerts.alarm() && alerts.alarmSound && alerts.louder
                && (banner || locked && canShowFullScreen(context));
        show(context, nudge, alerts, State.RINGING, banner, ramp);
        if (ramp) AlarmSound.start(context);
        try {
            setQuietTimer(context, nudge);
            if (banner) {
                // In use and unlocked: the large banner over the app, instead of the pop-up.
                // Allowed from the background because Display over other apps is on.
                BannerOverlay.show(context, nudge, alerts.snoozeMinutes, logs(context), shown);
                store.saveLink("showed the banner over other apps");
                return true;
            }
        } catch (RuntimeException e) {
            CrashLog.save(context, e);
            store.saveLink("after ringing: " + e);
        }
        return false;
    }

    /**
     * Stops the ringing: {@link #RING_MS} after it rang, Not now on the anchor screen, or Ankr
     * opening. Pinned: the pinned notification. Otherwise the nudge stays, quiet, in the bar (or
     * goes, with the bar off). Does nothing once the nudge was handled (logged, snoozed, swiped
     * away), so nothing comes back.
     */
    static void quiet(Context context, Nudge nudge) {
        AlarmSound.stop();
        if (showingState(context) != State.RINGING) return;
        Alerts alerts = alerts(context);
        if (alerts.keepPinned()) {
            show(context, nudge, alerts, State.PINNED, false);
        } else if (alerts.bar || !alerts.notification()) {
            // In the bar, quiet. Alarms without notifications keep it there too, as before.
            show(context, nudge, alerts, State.QUIET, false);
        } else {
            notifications(context).cancel(NOTIFICATION_ID);
        }
        new NudgeStore(context).saveLink("went quiet: " + nudge.id);
    }

    /** The ringing nudge's screen, as {@link ScreenKeeper} brings it back. */
    static ScreenKeeper.Ringing keeping(Context context) {
        return new ScreenKeeper.Ringing() {
            @Override
            public boolean shown() {
                return ScreenKeeper.visible(AlarmActivity.class)
                        || BannerOverlay.isShowing() && !ScreenKeeper.locked(context);
            }

            @Override
            public void show() {
                showAgain(context);
            }

            @Override
            public void log(String step) {
                new NudgeStore(context).saveLink(step);
            }
        };
    }

    /** The ringing nudge again: the banner while the phone is in use, else the anchor screen. */
    private static void showAgain(Context context) {
        Nudge nudge = showingState(context) == State.RINGING ? showingNudge(context) : null;
        if (nudge == null) return;
        Alerts alerts = alerts(context);
        if (canTakeOverScreen(context)) {
            BannerOverlay.show(context, nudge, alerts.snoozeMinutes, logs(context), () -> {});
            return;
        }
        // One left from before the phone was locked would wait under the anchor screen.
        BannerOverlay.hide(context);
        try {
            // Like the alarms in RingService: allowed while Display over other apps is on, and the
            // notification, sent again, opens it over the lock screen without.
            if (Settings.canDrawOverlays(context)) {
                context.startActivity(alarmIntent(context, nudge));
            } else {
                show(context, nudge, alerts, State.RINGING, false, true);
            }
        } catch (RuntimeException e) {
            new NudgeStore(context).saveLink("anchor screen not opened: " + e);
        }
    }

    /** The nudge on the notification showing now, or null. */
    private static Nudge showingNudge(Context context) {
        StatusBarNotification shown = showing(context);
        if (shown == null) return null;
        return Nudge.parse(shown.getNotification().extras.getString(EXTRA_NUDGE));
    }

    private static State showingState(Context context) {
        StatusBarNotification shown = showing(context);
        if (shown == null) return null;
        String state = shown.getNotification().extras.getString(EXTRA_STATE);
        try {
            return state == null ? null : State.valueOf(state);
        } catch (IllegalArgumentException e) {
            return null;
        }
    }

    private static StatusBarNotification showing(Context context) {
        for (StatusBarNotification shown : notifications(context).getActiveNotifications()) {
            if (shown.getId() == NOTIFICATION_ID) return shown;
        }
        return null;
    }

    /** Brings the pinned notification's gap up to date ("3h 12m since"), after each new list. */
    static void refreshPinned(Context context) {
        if (showingState(context) != State.PINNED) return;
        Nudge nudge = showingNudge(context);
        if (nudge != null) show(context, nudge, alerts(context), State.PINNED, false);
    }

    /** Keep it pinned was turned off: the pinned nudge becomes a plain quiet one. */
    private static void unpinShowing(Context context) {
        State state = showingState(context);
        Nudge nudge = showingNudge(context);
        if (nudge == null) return;
        if (state == State.PINNED) {
            show(context, nudge, alerts(context), State.QUIET, false);
        } else if (state == State.SNOOZED) {
            notifications(context).cancel(NOTIFICATION_ID);
        }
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

    /** Deletes the old channels and makes the quiet one; the ringing ones are made when used. */
    static void createChannel(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationManager manager = notifications(context);
        for (String old : OLD_CHANNELS) manager.deleteNotificationChannel(old);
        NotificationChannel quiet = new NotificationChannel(
                QUIET_CHANNEL, "Nudges after ringing, and pinned", NotificationManager.IMPORTANCE_LOW);
        quiet.setDescription("A nudge that has rung, kept until you log, snooze or swipe it away");
        quiet.setShowBadge(false);
        quiet.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        manager.createNotificationChannel(quiet);
    }

    /**
     * The channel a ringing nudge uses. Android fixes a channel's sound, vibration and pop-up once
     * made, so each combination of My rhythm's switches has its own channel:
     * "alarm-[s][v][-banner]" and "note-[p][s][v]".
     */
    private static String channel(Context context, Alerts alerts, State state, boolean banner,
            boolean ramp) {
        if (state != State.RINGING) return QUIET_CHANNEL;
        boolean alarm = alerts.alarm();
        boolean sound = alarm ? alerts.alarmSound && !ramp : alerts.notificationSound;
        boolean vibrate = alarm ? alerts.alarmVibrate : alerts.notificationVibrate;
        // The banner replaces the pop-up, so a banner nudge must not pop up as well.
        boolean popup = alarm ? !banner : alerts.popup;
        String id = (alarm ? "alarm-" : "note-") + (!alarm && popup ? "p" : "")
                + (sound ? "s" : "") + (vibrate ? "v" : "") + (alarm && banner ? "-banner" : "")
                + (alarm && ramp ? "-ramp" : "")
                // A picked sound: its own channel, since a channel's sound can't change.
                + (alarm && sound && AlarmSounds.picked(context, AlarmSounds.FOOD)
                        ? "-" + Integer.toHexString(alarmSound(context).hashCode()) : "");
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return id;
        NotificationManager manager = notifications(context);
        if (manager.getNotificationChannel(id) != null) return id;
        StringBuilder name = new StringBuilder(alarm ? "Alarm nudges" : "Nudges");
        name.append(" (").append(ramp ? "quiet, then louder" : sound ? "sound" : "no sound")
                .append(vibrate ? ", vibrate" : "")
                .append(alarm ? (banner ? ", with the banner" : "") : (popup ? ", pop-up" : ""))
                .append(')');
        NotificationChannel channel = new NotificationChannel(id, name.toString(),
                popup ? NotificationManager.IMPORTANCE_HIGH : NotificationManager.IMPORTANCE_DEFAULT);
        channel.setDescription(alarm
                ? "Reminders to eat that ring like an alarm (Ankr, My rhythm › Alarms)."
                : "Reminders to eat (Ankr, My rhythm › Notifications).");
        if (sound) {
            channel.setSound(alarm ? alarmSound(context) : RingtoneManager.getDefaultUri(
                    RingtoneManager.TYPE_NOTIFICATION), alarm ? alarmAudio() : null);
        } else {
            channel.setSound(null, null);
        }
        channel.enableVibration(vibrate);
        if (vibrate) channel.setVibrationPattern(alarm ? VIBRATION : SOFT_VIBRATION);
        channel.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        // No badge on the icon: Didi keeps the badge for things to check inside the app.
        channel.setShowBadge(false);
        manager.createNotificationChannel(channel);
        return id;
    }

    /** The food alarm's sound: the one picked in My rhythm, else the phone's alarm sound. */
    private static Uri alarmSound(Context context) {
        return AlarmSounds.uri(context, AlarmSounds.FOOD);
    }

    /** Plays on the alarm volume, so silent mode doesn't mute it; Do Not Disturb's alarm rule applies. */
    private static AudioAttributes alarmAudio() {
        return new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
    }

    /** "3h 12m since breakfast", or the nudge's words when it counts from no log. */
    static String gapText(Nudge nudge, long now) {
        if (!nudge.hasSince()) return nudge.body;
        return gap(nudge.sinceAt, now) + " since "
                + nudge.sinceName.toLowerCase(java.util.Locale.ROOT);
    }

    /** "3h 12m", or "12m" under an hour. */
    static String gap(long since, long now) {
        long minutes = Math.max(0, (now - since) / 60_000);
        long hours = minutes / 60;
        return (hours > 0 ? hours + "h " : "") + (minutes % 60) + "m";
    }

    /**
     * Shows the nudge as the one Ankr notification.
     *
     * - RINGING: on its ringing channel; an alarm repeats (insistent) and opens the anchor screen
     *   over the lock screen, unless the banner shows ({@code banner}).
     * - QUIET: the same nudge, silent, after ringing.
     * - PINNED: ongoing, "3h 12m since breakfast"; a tap logs food.
     * - SNOOZED (pinned only): "Snoozed · back at 13:22".
     */
    private static void show(Context context, Nudge nudge, Alerts alerts, State state,
            boolean banner) {
        show(context, nudge, alerts, state, banner, false);
    }

    /** {@code ramp}: the app plays the sound itself ({@link AlarmSound}), so the channel has none. */
    private static void show(Context context, Nudge nudge, Alerts alerts, State state,
            boolean banner, boolean ramp) {
        createChannel(context);
        boolean ringing = state == State.RINGING;
        boolean alarm = ringing && alerts.alarm();
        boolean pinned = alerts.keepPinned() && state != State.QUIET;
        String channel = channel(context, alerts, state, banner, ramp);
        Notification.Builder b = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? new Notification.Builder(context, channel)
                : legacyBuilder(context, ringing, alarm, ramp);
        long now = System.currentTimeMillis();
        String text;
        if (state == State.SNOOZED) {
            text = "Snoozed · back at "
                    + android.text.format.DateFormat.getTimeFormat(context)
                            .format(new java.util.Date(nudge.at));
        } else if (pinned) {
            text = gapText(nudge, now);
        } else {
            text = nudge.body;
        }
        android.os.Bundle extras = new android.os.Bundle();
        extras.putString(EXTRA_NUDGE, nudge.toJsonString());
        extras.putString(EXTRA_STATE, state.name());
        b.setSmallIcon(R.drawable.ic_nudge)
                .setColor(Color.parseColor("#14B8A6"))
                .setContentTitle(nudge.title)
                .setContentText(text)
                .setCategory(alarm ? Notification.CATEGORY_ALARM : Notification.CATEGORY_REMINDER)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setWhen(state == State.SNOOZED ? now : nudge.at)
                .setShowWhen(!pinned)
                .setAutoCancel(!pinned)
                .setOngoing(pinned)
                .setOnlyAlertOnce(!ringing)
                .addExtras(extras);
        // Swiping a ringing alarm away stops the sound the app plays itself.
        if (ringing && alarm) b.setDeleteIntent(dismissed(context));
        if (pinned) {
            // "Ankr · pinned"; a tap logs food (spec section 5).
            b.setSubText("pinned")
                    .setContentIntent(activity(context, OPEN_ADD, AppLinks.page(context, "/add")));
        } else {
            b.setStyle(new Notification.BigTextStyle().bigText(text))
                    .setContentIntent(activity(context, OPEN_TODAY, AppLinks.page(context, "/")));
        }
        if (alarm && !banner) b.setFullScreenIntent(fullScreen(context, nudge), true);
        // A pop-up without the bar goes away by itself.
        if (ringing && !alarm && !alerts.bar && !pinned
                && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            b.setTimeoutAfter(POPUP_ONLY_MS);
        }
        if (state != State.SNOOZED) {
            for (String action : nudge.actions) {
                PendingIntent pi = buttonIntent(context, nudge, action);
                if (pi != null) {
                    b.addAction(new Notification.Action.Builder(
                            Icon.createWithResource(context, R.drawable.ic_nudge),
                            label(action, alerts.snoozeMinutes), pi).build());
                }
            }
        }
        Notification notification = b.build();
        // Insistent: an alarm's sound and vibration repeat until it's handled or goes quiet.
        if (alarm) notification.flags |= Notification.FLAG_INSISTENT;
        notifications(context).notify(NOTIFICATION_ID, notification);
    }

    @SuppressWarnings("deprecation")
    private static Notification.Builder legacyBuilder(Context context, boolean ringing,
            boolean alarm, boolean ramp) {
        Notification.Builder b = new Notification.Builder(context);
        if (!ringing) return b.setPriority(Notification.PRIORITY_LOW);
        if (!alarm) return b.setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL);
        b.setPriority(Notification.PRIORITY_MAX).setVibrate(VIBRATION);
        return ramp ? b : b.setSound(alarmSound(context), alarmAudio());
    }

    /** The button's words, as in the nudge design (Log food, In 30 min, Going to bed). */
    static String label(String action, int snoozeMinutes) {
        switch (action) {
            case Nudge.LOG:
                return "Log food";
            case Nudge.SNOOZE:
                return snoozeMinutes % 60 == 0
                        ? "In " + (snoozeMinutes / 60) + (snoozeMinutes == 60 ? " hour" : " hours")
                        : "In " + snoozeMinutes + " min";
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

    private static PendingIntent dismissed(Context context) {
        Intent intent = new Intent(context, NudgeReceiver.class).setAction(ACTION_DISMISSED);
        return PendingIntent.getBroadcast(context, DISMISSED, intent, flags());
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
