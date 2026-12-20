package build.didi.ankr;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * One morning's wake alarm on the phone (ADR 0031): where it is in its life, and what the server
 * keeps of it (a {@code WakeRun} body, src/core/routines.ts). Kept as JSON by {@link WakeAlarms}.
 *
 * <pre>
 *   RINGING ──Snooze──▶ SNOOZED ──(9, 7, 5, 3 min)──▶ RINGING
 *   RINGING ──sun slid up──▶ UP ──(5 min)──▶ ASKING ──I'm up──▶ DONE
 *                                            ASKING ──(2 min, no answer)──▶ RINGING, no Snooze
 * </pre>
 */
final class WakeRun {
    enum Phase { RINGING, SNOOZED, UP, ASKING, DONE }

    /** Phone-made UUID, the run's id on the server (ADR 0010). */
    final String id;
    final String day;
    /** The planned ring (UTC ms): where the cards' time bars start full. */
    final long plannedAt;
    /** The plan's wake alarm: {@code coming} [{name, at}] and {@code breakfastAt}. */
    final JSONObject alarm;
    final int[] ladder;
    final int stillUpAfterMinutes;
    final int stillUpWaitMinutes;

    Phase phase = Phase.RINGING;
    long rangAt;
    /** Rings so far, less one: picks the snooze from the ladder; past its end, no Snooze. */
    int ring;
    int snoozes;
    long upAt;
    long stillUpAt;
    boolean rangAgain;
    /** When the next timer of this run goes off (snooze end, "Still up?", no answer), or 0. */
    long nextAt;
    /** The phone's clock when the run last changed: the server keeps the latest. */
    long updatedAt;

    WakeRun(String id, String day, long plannedAt, JSONObject alarm, int[] ladder,
            int stillUpAfterMinutes, int stillUpWaitMinutes) {
        this.id = id;
        this.day = day;
        this.plannedAt = plannedAt;
        this.alarm = alarm;
        this.ladder = ladder;
        this.stillUpAfterMinutes = stillUpAfterMinutes;
        this.stillUpWaitMinutes = stillUpWaitMinutes;
    }

    /** The snooze this ring offers, in minutes; 0 once the ladder has run out. */
    int snoozeMinutes() {
        return ring >= 0 && ring < ladder.length ? ladder[ring] : 0;
    }

    /** Still to be answered: ringing, snoozed or waiting on "Still up?". */
    boolean active() {
        return phase != Phase.DONE;
    }

    /** What the server keeps: a WakeRun body (parseRunBody in src/core/routines.ts). */
    JSONObject body() throws JSONException {
        return new JSONObject()
                .put("kind", "wake")
                .put("rangAt", rangAt)
                .put("snoozes", snoozes)
                .put("upAt", upAt > 0 ? (Object) upAt : JSONObject.NULL)
                .put("stillUpAt", stillUpAt > 0 ? (Object) stillUpAt : JSONObject.NULL)
                .put("rangAgain", rangAgain);
    }

    String toJsonString() {
        try {
            JSONArray steps = new JSONArray();
            for (int s : ladder) steps.put(s);
            return new JSONObject()
                    .put("id", id)
                    .put("day", day)
                    .put("plannedAt", plannedAt)
                    .put("alarm", alarm)
                    .put("ladder", steps)
                    .put("stillUpAfterMinutes", stillUpAfterMinutes)
                    .put("stillUpWaitMinutes", stillUpWaitMinutes)
                    .put("phase", phase.name())
                    .put("rangAt", rangAt)
                    .put("ring", ring)
                    .put("snoozes", snoozes)
                    .put("upAt", upAt)
                    .put("stillUpAt", stillUpAt)
                    .put("rangAgain", rangAgain)
                    .put("nextAt", nextAt)
                    .put("updatedAt", updatedAt)
                    .toString();
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
    }

    /** The run kept, or null when there is none or it can't be read. */
    static WakeRun parse(String json) {
        if (json == null) return null;
        try {
            JSONObject o = new JSONObject(json);
            JSONArray steps = o.getJSONArray("ladder");
            int[] ladder = new int[steps.length()];
            for (int i = 0; i < ladder.length; i++) ladder[i] = steps.getInt(i);
            WakeRun run = new WakeRun(o.getString("id"), o.getString("day"),
                    o.getLong("plannedAt"), o.getJSONObject("alarm"), ladder,
                    o.getInt("stillUpAfterMinutes"), o.getInt("stillUpWaitMinutes"));
            run.phase = Phase.valueOf(o.getString("phase"));
            run.rangAt = o.getLong("rangAt");
            run.ring = o.getInt("ring");
            run.snoozes = o.getInt("snoozes");
            run.upAt = o.getLong("upAt");
            run.stillUpAt = o.getLong("stillUpAt");
            run.rangAgain = o.getBoolean("rangAgain");
            run.nextAt = o.getLong("nextAt");
            run.updatedAt = o.getLong("updatedAt");
            return run;
        } catch (JSONException | IllegalArgumentException e) {
            return null;
        }
    }
}
