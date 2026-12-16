package build.didi.ankr;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * What the app keeps between runs: the last list from the page, the one snoozed nudge, how many
 * alarms are armed, and how the link to the page went (shown by the Test nudge shortcut).
 */
final class NudgeStore {
    private static final String FILE = "ankr.nudges";
    private static final String LIST = "list";
    private static final String LIST_AT = "listAt";
    private static final String SNOOZE = "snooze";
    private static final String ARMED = "armed";
    private static final String LINK = "link";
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
        return prefs.getString(LINK, "not opened yet");
    }

    void saveLink(String status) {
        prefs.edit().putString(LINK, status).apply();
    }

    boolean askedNotifications() {
        return prefs.getBoolean(ASKED_NOTIFICATIONS, false);
    }

    void saveAskedNotifications() {
        prefs.edit().putBoolean(ASKED_NOTIFICATIONS, true).apply();
    }
}
