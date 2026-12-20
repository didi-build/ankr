package build.didi.ankr;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * One day's commitment alarm on the phone, until the checklist starts (ADR 0031): where it is,
 * and what the server keeps of it (a {@code CommitmentRun} body, src/core/routines.ts). Once
 * started, the app's checklist carries the run on under the same id. Kept as JSON by
 * {@link CommitmentAlarms}.
 *
 * <pre>
 *   RINGING ──In 5 min──▶ SNOOZED ──(5 min)──▶ RINGING
 *   RINGING ──10 min, no answer──▶ QUIET (the notification stays)
 *   RINGING, SNOOZED or QUIET ──Start──▶ STARTED (the app's checklist)
 * </pre>
 */
final class CommitmentRun {
    enum Phase { RINGING, SNOOZED, QUIET, STARTED }

    /** Phone-made UUID, the run's id on the server and in the app's checklist. */
    final String id;
    final String day;
    /** The plan's commitment alarm: id, name, at, startAt, endAt, tasks [{id, name, minutes}]. */
    final JSONObject alarm;

    Phase phase = Phase.RINGING;
    long rangAt;
    int snoozedMinutes;
    long startedAt;
    long nextAt;
    long updatedAt;

    CommitmentRun(String id, String day, JSONObject alarm) {
        this.id = id;
        this.day = day;
        this.alarm = alarm;
    }

    String commitmentId() {
        return alarm.optString("id");
    }

    String name() {
        return alarm.optString("name");
    }

    long startAt() {
        return alarm.optLong("startAt");
    }

    /** The get-ready tasks' minutes, in order. */
    int[] taskMinutes() {
        JSONArray tasks = alarm.optJSONArray("tasks");
        int[] minutes = new int[tasks == null ? 0 : tasks.length()];
        for (int i = 0; i < minutes.length; i++) {
            JSONObject t = tasks.optJSONObject(i);
            minutes[i] = t == null ? 0 : t.optInt("minutes");
        }
        return minutes;
    }

    /** What the server keeps: a CommitmentRun body with no task events yet. */
    JSONObject body() throws JSONException {
        return new JSONObject()
                .put("kind", "commitment")
                .put("commitmentId", commitmentId())
                .put("rangAt", rangAt)
                .put("snoozedMinutes", snoozedMinutes)
                .put("startedAt", startedAt > 0 ? (Object) startedAt : JSONObject.NULL)
                .put("arrivedAt", JSONObject.NULL)
                .put("skipped", false)
                .put("tasks", new JSONArray());
    }

    String toJsonString() {
        try {
            return new JSONObject()
                    .put("id", id)
                    .put("day", day)
                    .put("alarm", alarm)
                    .put("phase", phase.name())
                    .put("rangAt", rangAt)
                    .put("snoozedMinutes", snoozedMinutes)
                    .put("startedAt", startedAt)
                    .put("nextAt", nextAt)
                    .put("updatedAt", updatedAt)
                    .toString();
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
    }

    static CommitmentRun parse(String json) {
        if (json == null) return null;
        try {
            JSONObject o = new JSONObject(json);
            CommitmentRun run = new CommitmentRun(o.getString("id"), o.getString("day"),
                    o.getJSONObject("alarm"));
            run.phase = Phase.valueOf(o.getString("phase"));
            run.rangAt = o.getLong("rangAt");
            run.snoozedMinutes = o.getInt("snoozedMinutes");
            run.startedAt = o.getLong("startedAt");
            run.nextAt = o.getLong("nextAt");
            run.updatedAt = o.getLong("updatedAt");
            return run;
        } catch (JSONException | IllegalArgumentException e) {
            return null;
        }
    }
}
