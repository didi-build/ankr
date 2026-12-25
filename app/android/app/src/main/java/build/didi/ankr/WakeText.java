package build.didi.ankr;

import android.content.Context;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Locale;

/** The wake alarm's words: the cards under the sun, "a glance at what's coming up today". */
final class WakeText {
    private WakeText() {}

    /** "45 min" under an hour, "1h 45m" or "2h" above. */
    static String duration(long ms) {
        long minutes = Math.max(0, (ms + 59_999) / 60_000);
        if (minutes < 60) return minutes + " min";
        long hours = minutes / 60;
        return hours + "h" + (minutes % 60 == 0 ? "" : " " + (minutes % 60) + "m");
    }

    /** "gym" for "Gym": the name, as it reads in the middle of a line. */
    static String inLine(String name) {
        if (name.length() > 1 && Character.isUpperCase(name.charAt(1))) return name;
        return name.isEmpty() ? name : name.substring(0, 1).toLowerCase(Locale.ROOT)
                + name.substring(1);
    }

    /** {@link #nextCommitment}'s name mid-line: one set just once as it was written (ADR 0043). */
    static String place(JSONObject next) {
        String name = next.optString("name");
        return next.optBoolean("oneTime") ? name : inLine(name);
    }

    /**
     * The first commitment still to come today, or null: from the plan as it is now, not as it was
     * when the alarm was armed, so a commitment taken off today (Didi dropped Monday's gym between
     * snoozes) leaves the cards at the next ring. {name, at = its start}.
     */
    static JSONObject nextCommitment(Context context, WakeRun run, long now) {
        JSONArray alarms = WakeAlarms.planAlarms(context);
        if (alarms == null) return fromSnapshot(run, now);
        JSONObject first = null;
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a == null || !"commitment".equals(a.optString("kind"))
                    || !run.day.equals(a.optString("day"))) {
                continue;
            }
            long start = a.optLong("startAt");
            if (start <= now || (first != null && first.optLong("at") <= start)) continue;
            try {
                first = new JSONObject().put("name", a.optString("name")).put("at", start)
                        .put("oneTime", a.optBoolean("oneTime"));
            } catch (org.json.JSONException e) {
                return null;
            }
        }
        return first;
    }

    /** No plan on the phone: the commitments the alarm was armed with. */
    private static JSONObject fromSnapshot(WakeRun run, long now) {
        JSONArray coming = run.alarm.optJSONArray("coming");
        if (coming == null) return null;
        for (int i = 0; i < coming.length(); i++) {
            JSONObject c = coming.optJSONObject(i);
            if (c != null && c.optLong("at") > now) return c;
        }
        return null;
    }

    /** Breakfast's time, while it's still to come; else 0. */
    static long breakfastAt(WakeRun run, long now) {
        long at = run.alarm.optLong("breakfastAt");
        return at > now ? at : 0;
    }

    /** The notification's line: "45 min until gym", or until breakfast, or "Slide the sun up". */
    static String coming(Context context, WakeRun run, long now) {
        JSONObject next = nextCommitment(context, run, now);
        if (next != null) {
            return duration(next.optLong("at") - now) + " until " + place(next);
        }
        long breakfast = breakfastAt(run, now);
        if (breakfast > 0) return duration(breakfast - now) + " until breakfast";
        return "Slide the sun up";
    }

    /** "Monday · gym day", or just the weekday. */
    static String dayLine(Context context, WakeRun run, long now) {
        String weekday = new java.text.SimpleDateFormat("EEEE", Locale.getDefault())
                .format(new java.util.Date(now));
        JSONObject next = nextCommitment(context, run, now);
        if (next == null) return weekday;
        return weekday + " · " + place(next) + (next.optBoolean("oneTime") ? "" : " day");
    }

    /** A time bar: full at the planned ring, empty at {@code at}. */
    static float left(long plannedAt, long at, long now) {
        if (at <= plannedAt) return 0;
        return Math.max(0, Math.min(1, (at - now) / (float) (at - plannedAt)));
    }
}
