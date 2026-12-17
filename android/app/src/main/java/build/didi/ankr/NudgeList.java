package build.didi.ankr;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * The list GET /api/nudges answers (ADR 0025): {type: "ankr.nudges", version: 1, nudges, tomorrowMorning}
 * (ADR 0022, NudgeMessage in src/app/view/nudges.ts).
 */
final class NudgeList {
    static final String TYPE = "ankr.nudges";
    static final int VERSION = 1;

    /** The rest of today's nudges, earliest first. */
    final List<Nudge> nudges;
    /** Tomorrow's morning nudge, rung only if no newer list replaces this one first. */
    final Nudge tomorrowMorning;

    NudgeList(List<Nudge> nudges, Nudge tomorrowMorning) {
        this.nudges = Collections.unmodifiableList(new ArrayList<>(nudges));
        this.tomorrowMorning = tomorrowMorning;
    }

    /** Every nudge to arm: today's, then tomorrow's morning one. */
    List<Nudge> all() {
        List<Nudge> all = new ArrayList<>(nudges);
        all.add(tomorrowMorning);
        return all;
    }

    /**
     * What makes two lists the same: their nudges' ids and times. The server sends the same list
     * on every fetch until the plan changes; the same list changes nothing, so nothing rings twice
     * and a snooze survives.
     */
    String key() {
        StringBuilder key = new StringBuilder();
        for (Nudge n : all()) key.append(n.id).append('@').append(n.at).append(';');
        return key.toString();
    }

    /** Parses a list from the server, or null if it isn't a nudge list this app reads. */
    static NudgeList parse(String message) {
        if (message == null) return null;
        try {
            JSONObject o = new JSONObject(message);
            if (!TYPE.equals(o.optString("type")) || o.optInt("version") != VERSION) return null;
            JSONArray a = o.getJSONArray("nudges");
            List<Nudge> nudges = new ArrayList<>();
            for (int i = 0; i < a.length(); i++) nudges.add(Nudge.fromJson(a.getJSONObject(i)));
            return new NudgeList(nudges, Nudge.fromJson(o.getJSONObject("tomorrowMorning")));
        } catch (JSONException e) {
            return null;
        }
    }

    String toJsonString() {
        try {
            JSONArray a = new JSONArray();
            for (Nudge n : nudges) a.put(n.toJson());
            return new JSONObject()
                    .put("type", TYPE)
                    .put("version", VERSION)
                    .put("nudges", a)
                    .put("tomorrowMorning", tomorrowMorning.toJson())
                    .toString();
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
    }
}
