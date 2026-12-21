package build.didi.ankr;

import org.json.JSONException;
import org.json.JSONObject;

/**
 * How Didi wants nudges to reach them: the {@code alerts} block of the nudge list (ADR 0027, set
 * on the My rhythm page). The Dart rules apply the timings; this side applies the rest:
 *
 * - Nudges off: nothing rings (the list has no nudges, but still a morning one, skipped here).
 * - Alarms on: rings like an alarm, as the large banner while the phone is in use and the full
 *   anchor screen when it's locked. The banner replaces the notification pop-up.
 * - Notifications on: a plain notification, in the bar and/or as a pop-up, pinned if asked.
 * - Snooze length.
 *
 * A list without the block (from before ADR 0027) rings as before: {@link #LEGACY}.
 */
final class Alerts {
    final boolean nudgesOn;
    final int snoozeMinutes;
    final boolean notificationsOn;
    final boolean bar;
    final boolean pinned;
    final boolean popup;
    final boolean notificationSound;
    final boolean notificationVibrate;
    final boolean alarmsOn;
    final boolean alarmSound;
    final boolean alarmVibrate;
    final boolean louder;

    /** What the app did before settings existed: an alarm, sound and vibration, 30 min snooze. */
    static final Alerts LEGACY = new Alerts(true, 30, true, true, false, true, true, true,
            true, true, true, false);

    Alerts(boolean nudgesOn, int snoozeMinutes, boolean notificationsOn, boolean bar,
            boolean pinned, boolean popup, boolean notificationSound, boolean notificationVibrate,
            boolean alarmsOn, boolean alarmSound, boolean alarmVibrate, boolean louder) {
        this.nudgesOn = nudgesOn;
        this.snoozeMinutes = snoozeMinutes;
        this.notificationsOn = notificationsOn;
        this.bar = bar;
        this.pinned = pinned;
        this.popup = popup;
        this.notificationSound = notificationSound;
        this.notificationVibrate = notificationVibrate;
        this.alarmsOn = alarmsOn;
        this.alarmSound = alarmSound;
        this.alarmVibrate = alarmVibrate;
        this.louder = louder;
    }

    /** Rings as an alarm (banner or anchor screen). */
    boolean alarm() {
        return nudgesOn && alarmsOn;
    }

    /** Shows a notification of its own (when alarms are off). */
    boolean notification() {
        return nudgesOn && notificationsOn && (bar || popup);
    }

    /**
     * Keeps a pinned notification while a nudge waits: after ringing, and while snoozed. With
     * alarms on it's the only notification there is (Didi, 2026-12-21: no pop-ups; the alarm
     * rings, and once answered a pinned note says when it comes back).
     */
    boolean keepPinned() {
        return nudgesOn && (alarmsOn || (notificationsOn && bar && pinned));
    }

    /** True when nothing would show at all. */
    boolean silent() {
        return !alarm() && !notification();
    }

    long snoozeMs() {
        return snoozeMinutes * 60_000L;
    }

    /** Reads the block; missing fields keep the defaults (ADR 0027). Null when there's no block. */
    static Alerts fromJson(JSONObject o) {
        if (o == null) return null;
        JSONObject n = o.optJSONObject("notifications");
        JSONObject a = o.optJSONObject("alarms");
        if (n == null) n = new JSONObject();
        if (a == null) a = new JSONObject();
        int snooze = o.optInt("snoozeMinutes", 30);
        return new Alerts(
                o.optBoolean("nudgesOn", true),
                snooze >= 1 && snooze <= 240 ? snooze : 30,
                n.optBoolean("on", true),
                n.optBoolean("bar", true),
                n.optBoolean("pinned", false),
                n.optBoolean("popup", true),
                n.optBoolean("sound", true),
                n.optBoolean("vibrate", true),
                a.optBoolean("on", true),
                a.optBoolean("sound", true),
                a.optBoolean("vibrate", true),
                a.optBoolean("louder", true));
    }

    JSONObject toJson() throws JSONException {
        return new JSONObject()
                .put("nudgesOn", nudgesOn)
                .put("snoozeMinutes", snoozeMinutes)
                .put("notifications", new JSONObject()
                        .put("on", notificationsOn)
                        .put("bar", bar)
                        .put("pinned", pinned)
                        .put("popup", popup)
                        .put("sound", notificationSound)
                        .put("vibrate", notificationVibrate))
                .put("alarms", new JSONObject()
                        .put("on", alarmsOn)
                        .put("sound", alarmSound)
                        .put("vibrate", alarmVibrate)
                        .put("louder", louder));
    }

    /** One line for the Developer log. */
    String describe() {
        if (!nudgesOn) return "nudges off";
        StringBuilder s = new StringBuilder();
        s.append("alarms ").append(alarmsOn ? "on" : "off");
        if (alarmsOn) {
            s.append(" (sound ").append(alarmSound ? "on" : "off")
                    .append(", vibrate ").append(alarmVibrate ? "on" : "off")
                    .append(louder ? ", quiet then louder" : "").append(')');
        }
        s.append("; notifications ").append(notificationsOn ? "on" : "off");
        if (notificationsOn) {
            s.append(" (bar ").append(bar ? "on" : "off")
                    .append(pinned && bar ? ", pinned" : "")
                    .append(", pop-up ").append(popup ? "on" : "off")
                    .append(", sound ").append(notificationSound ? "on" : "off")
                    .append(", vibrate ").append(notificationVibrate ? "on" : "off").append(')');
        }
        s.append("; snooze ").append(snoozeMinutes).append(" min");
        return s.toString();
    }
}
