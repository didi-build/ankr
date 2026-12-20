package build.didi.ankr;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Mornings the alarm code changed, waiting for the app (ADR 0031): the wake alarm's runs and the
 * commitment alarms' runs up to the start of the checklist. The app takes them into its outbox
 * (takeRuns, lib/alarms/phone_runs.dart) and says which it has (doneRuns); a run changed in
 * between stays and comes over next time.
 */
final class RunOutbox {
    private static final String FILE = "ankr.runs";
    private static final String PENDING = "pending";

    private RunOutbox() {}

    /** Keeps the latest {@code body} of run {@code id}; returns the {@code updatedAt} it used. */
    static long keep(Context context, String id, String day, long lastUpdatedAt, JSONObject body) {
        long updatedAt = Math.max(System.currentTimeMillis(), lastUpdatedAt + 1);
        JSONObject pending = pending(context);
        try {
            pending.put(id, new JSONObject()
                    .put("id", id)
                    .put("day", day)
                    .put("updatedAt", updatedAt)
                    .put("body", body));
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
        prefs(context).edit().putString(PENDING, pending.toString()).apply();
        return updatedAt;
    }

    /** The runs waiting, as a JSON array of {id, day, updatedAt, body}. */
    static String pendingRuns(Context context) {
        JSONObject pending = pending(context);
        JSONArray list = new JSONArray();
        java.util.Iterator<String> ids = pending.keys();
        while (ids.hasNext()) list.put(pending.optJSONObject(ids.next()));
        return list.toString();
    }

    /** The app has these runs ({id, updatedAt} each): drops them unless they changed since. */
    static void drop(Context context, String taken) {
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
            new NudgeStore(context).saveLink("runs: taken list not read: " + e);
        }
    }

    /** Signed out: nothing waits. */
    static void forget(Context context) {
        prefs(context).edit().remove(PENDING).apply();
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
}
