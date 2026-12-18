package build.didi.ankr;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * One nudge to ring, as the Flutter side hands it over (ADR 0029; nudgeListFor in
 * app/lib/view/nudge_list.dart, the same shape as ScheduledNudge in src/core/nudges.ts).
 * Java never works out a nudge itself: it only rings what the Dart rules planned.
 */
final class Nudge {
    static final String LOG = "log";
    static final String SNOOZE = "snooze";
    static final String BED = "bed";

    final String id;
    /** When to ring, UTC milliseconds. */
    final long at;
    final String title;
    final String body;
    final List<String> actions;
    /**
     * The log this nudge counts from, for the full-screen alert's live gap: its time (UTC ms) and
     * name ("Breakfast", "Lunch", ...). {@code sinceName} is null for the morning nudge, which
     * comes before any log, and for lists older than this field.
     */
    final long sinceAt;
    final String sinceName;

    Nudge(String id, long at, String title, String body, List<String> actions,
            long sinceAt, String sinceName) {
        this.id = id;
        this.at = at;
        this.title = title;
        this.body = body;
        this.actions = Collections.unmodifiableList(new ArrayList<>(actions));
        this.sinceAt = sinceAt;
        this.sinceName = sinceName;
    }

    boolean hasSince() {
        return sinceName != null;
    }

    /** The day the nudge belongs to: ids are "<day>:<slot>", for example "2026-12-15:window:abc". */
    String day() {
        int colon = id.indexOf(':');
        return colon > 0 ? id.substring(0, colon) : id;
    }

    /** The same nudge rung again at {@code at}, without In 30 min: a nudge snoozes once. */
    Nudge snoozedTo(long at) {
        List<String> left = new ArrayList<>(actions);
        left.remove(SNOOZE);
        return new Nudge(id, at, title, body, left, sinceAt, sinceName);
    }

    static Nudge fromJson(JSONObject o) throws JSONException {
        JSONArray a = o.getJSONArray("actions");
        List<String> actions = new ArrayList<>();
        for (int i = 0; i < a.length(); i++) actions.add(a.getString(i));
        JSONObject since = o.optJSONObject("since");
        long sinceAt = since == null ? 0 : since.optLong("at", 0);
        String sinceName = since == null || sinceAt <= 0 ? null : since.optString("name", null);
        return new Nudge(o.getString("id"), o.getLong("at"), o.getString("title"),
                o.getString("body"), actions, sinceAt, sinceName);
    }

    JSONObject toJson() throws JSONException {
        JSONArray a = new JSONArray();
        for (String action : actions) a.put(action);
        JSONObject o = new JSONObject()
                .put("id", id)
                .put("at", at)
                .put("title", title)
                .put("body", body)
                .put("actions", a);
        if (hasSince()) o.put("since", new JSONObject().put("at", sinceAt).put("name", sinceName));
        return o;
    }

    /** Parses one stored nudge, or null if it isn't one. */
    static Nudge parse(String json) {
        if (json == null) return null;
        try {
            return fromJson(new JSONObject(json));
        } catch (JSONException e) {
            return null;
        }
    }

    String toJsonString() {
        try {
            return toJson().toString();
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
    }
}
