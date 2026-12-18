package build.didi.ankr;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * What the app keeps between runs: the last list the Flutter side planned, the one snoozed nudge,
 * how many alarms are armed, and a short log of steps (shown in the Developer log).
 */
final class NudgeStore {
    private static final String FILE = "ankr.nudges";
    private static final String LIST = "list";
    private static final String LIST_AT = "listAt";
    private static final String SNOOZE = "snooze";
    private static final String ARMED = "armed";
    private static final String LINK = "linkLog";
    private static final int LINK_STEPS = 40;
    private static final String ASKED_NOTIFICATIONS = "askedNotifications";

    private final SharedPreferences prefs;

    NudgeStore(Context context) {
        prefs = context.getApplicationContext().getSharedPreferences(FILE, Context.MODE_PRIVATE);
    }

    NudgeList list() {
        return NudgeList.parse(prefs.getString(LIST, null));
    }

    /** When the last list arrived, UTC ms, or 0. */
    long listAt() {
        return prefs.getLong(LIST_AT, 0);
    }

    void saveList(NudgeList list, long now) {
        prefs.edit().putString(LIST, list.toJsonString()).putLong(LIST_AT, now).apply();
    }

    /** Signed out: no list to ring from. */
    void forgetList() {
        prefs.edit().remove(LIST).remove(LIST_AT).apply();
    }

    Nudge snooze() {
        return Nudge.parse(prefs.getString(SNOOZE, null));
    }

    void saveSnooze(Nudge nudge) {
        prefs.edit().putString(SNOOZE, nudge == null ? null : nudge.toJsonString()).apply();
    }

    /** How many list alarms are armed, request codes 0 to armed - 1. */
    int armed() {
        return prefs.getInt(ARMED, 0);
    }

    void saveArmed(int count) {
        prefs.edit().putInt(ARMED, count).apply();
    }

    String link() {
        String log = prefs.getString(LINK, "");
        return log.isEmpty() ? "not opened yet" : log;
    }

    /**
     * Adds a step to a short log (the last few steps, newest last), so the Developer log shows the
     * whole sequence rather than only the last step.
     */
    void saveLink(String step) {
        String time = new java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US)
                .format(new java.util.Date());
        String log = prefs.getString(LINK, "");
        String[] lines = (log.isEmpty() ? "" : log + "\n").concat(time + " " + step).split("\n");
        int from = Math.max(0, lines.length - LINK_STEPS);
        StringBuilder kept = new StringBuilder();
        for (int i = from; i < lines.length; i++) {
            if (kept.length() > 0) kept.append('\n');
            kept.append(lines[i]);
        }
        prefs.edit().putString(LINK, kept.toString()).apply();
    }


    boolean askedNotifications() {
        return prefs.getBoolean(ASKED_NOTIFICATIONS, false);
    }

    void saveAskedNotifications() {
        prefs.edit().putBoolean(ASKED_NOTIFICATIONS, true).apply();
    }
}
