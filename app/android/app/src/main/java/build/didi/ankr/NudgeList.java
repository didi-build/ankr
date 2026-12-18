package build.didi.ankr;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * The nudge list the Flutter side plans (ADR 0029, app/lib/view/nudge_list.dart), the same shape
 * GET /api/nudges answers (ADR 0025): {type: "ankr.nudges", version: 1, nudges, tomorrowMorning,
 * alerts, logs} (ADR 0022, src/worker/nudges.ts). {@code alerts} (ADR 0027) and
 * {@code logs} are newer: a list without them rings as before.
 */
final class NudgeList {
    static final String TYPE = "ankr.nudges";
    static final int VERSION = 1;

    /** The rest of today's nudges, earliest first. */
    final List<Nudge> nudges;
    /** Tomorrow's morning nudge, rung only if no newer list replaces this one first. */
    final Nudge tomorrowMorning;
    /** How nudges reach Didi (My rhythm), or null from a list older than ADR 0027. */
    final Alerts alerts;
    /** Today's log times (UTC ms, earliest first): the knots on the banner's rope. */
    final List<Long> logs;

    NudgeList(List<Nudge> nudges, Nudge tomorrowMorning, Alerts alerts, List<Long> logs) {
        this.nudges = Collections.unmodifiableList(new ArrayList<>(nudges));
        this.tomorrowMorning = tomorrowMorning;
        this.alerts = alerts;
        this.logs = Collections.unmodifiableList(new ArrayList<>(logs));
    }

    /** The settings to ring with: the list's, or what the app did before there were any. */
    Alerts alertsOrLegacy() {
        return alerts != null ? alerts : Alerts.LEGACY;
    }

    /**
     * Every nudge to arm: today's, then tomorrow's morning one. None with Nudges off (the app
     * still sends the morning nudge then).
     */
    List<Nudge> all() {
        List<Nudge> all = new ArrayList<>(nudges);
        if (alertsOrLegacy().nudgesOn) all.add(tomorrowMorning);
        return all;
    }

    /**
     * What makes two lists the same: their nudges' ids and times. The app sends the same list
     * again after any change that doesn't move the plan; the same list changes nothing, so nothing rings twice
     * and a snooze survives.
     */
    String key() {
        StringBuilder key = new StringBuilder();
        for (Nudge n : all()) key.append(n.id).append('@').append(n.at).append(';');
        return key.toString();
    }

    /** What makes two lists fully the same, settings and logs included. */
    String fullKey() {
        return toJsonString();
    }

    /** Parses a list from the app, or null if it isn't a nudge list this app reads. */
    static NudgeList parse(String message) {
        if (message == null) return null;
        try {
            JSONObject o = new JSONObject(message);
            if (!TYPE.equals(o.optString("type")) || o.optInt("version") != VERSION) return null;
            JSONArray a = o.getJSONArray("nudges");
            List<Nudge> nudges = new ArrayList<>();
            for (int i = 0; i < a.length(); i++) nudges.add(Nudge.fromJson(a.getJSONObject(i)));
            List<Long> logs = new ArrayList<>();
            JSONArray l = o.optJSONArray("logs");
            if (l != null) {
                for (int i = 0; i < l.length(); i++) {
                    long at = l.optLong(i, 0);
                    if (at > 0) logs.add(at);
                }
                Collections.sort(logs);
            }
            return new NudgeList(nudges, Nudge.fromJson(o.getJSONObject("tomorrowMorning")),
                    Alerts.fromJson(o.optJSONObject("alerts")), logs);
        } catch (JSONException e) {
            return null;
        }
    }

    String toJsonString() {
        try {
            JSONArray a = new JSONArray();
            for (Nudge n : nudges) a.put(n.toJson());
            JSONArray l = new JSONArray();
            for (long at : logs) l.put(at);
            JSONObject o = new JSONObject()
                    .put("type", TYPE)
                    .put("version", VERSION)
                    .put("nudges", a)
                    .put("tomorrowMorning", tomorrowMorning.toJson())
                    .put("logs", l);
            if (alerts != null) o.put("alerts", alerts.toJson());
            return o.toString();
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
    }
}
