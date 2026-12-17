package build.didi.ankr;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * What the app keeps between runs: the last list from the server, the one snoozed nudge, how many
 * alarms are armed, the app's key to its nudge list (ADR 0025), and a short log of fetches (shown
 * by the Test nudge shortcut).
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
    private static final String KEY = "nudgeKey";
    private static final String KEY_CONFIRMED = "nudgeKeyConfirmed";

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
        String log = prefs.getString(LINK, "");
        return log.isEmpty() ? "not opened yet" : log;
    }

    /**
     * Adds a step of the link to the page to a short log (the last few steps, newest last), so the
     * Test nudge shows the whole sequence rather than only the last step.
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

    /**
     * The app's key to its nudge list: 32 random bytes in base64url, made once. Only the app and the
     * server (as a hash) know it; the launcher connects it once (/api/nudges/connect, src/worker/nudges.ts).
     */
    synchronized String key() {
        String key = prefs.getString(KEY, null);
        if (key != null) return key;
        byte[] bytes = new byte[32];
        new java.security.SecureRandom().nextBytes(bytes);
        key = android.util.Base64.encodeToString(bytes,
                android.util.Base64.URL_SAFE | android.util.Base64.NO_PADDING
                        | android.util.Base64.NO_WRAP);
        prefs.edit().putString(KEY, key).commit();
        return key;
    }

    /** True once a fetch with the key worked: the page no longer needs to be given it. */
    boolean keyConfirmed() {
        return prefs.getBoolean(KEY_CONFIRMED, false);
    }

    void saveKeyConfirmed(boolean confirmed) {
        prefs.edit().putBoolean(KEY_CONFIRMED, confirmed).apply();
    }

    boolean askedNotifications() {
        return prefs.getBoolean(ASKED_NOTIFICATIONS, false);
    }

    void saveAskedNotifications() {
        prefs.edit().putBoolean(ASKED_NOTIFICATIONS, true).apply();
    }
}
