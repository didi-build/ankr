package build.didi.ankr;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/**
 * One day's commitment alarm on the phone (ADR 0031): the alarm, then the get-ready checklist
 * that Start opens, kept here so the app's screen and the floating card over other apps read and
 * change the same thing. What the server keeps of it is a {@code CommitmentRun} body
 * (src/core/routines.ts). Kept as JSON by {@link CommitmentAlarms}.
 *
 * <pre>
 *   RINGING ──In 5 min──▶ SNOOZED ──(5 min)──▶ RINGING
 *   RINGING ──10 min, no answer──▶ QUIET (the notification stays)
 *   RINGING, SNOOZED or QUIET ──Start──▶ STARTED ──I'm at the gym / no gym──▶ DONE
 *   any of them ──Not today, or the commitment is over (ADR 0038)──▶ DONE
 * </pre>
 *
 * The checklist (locked board screen, "Get ready checklist"): the current task is the first open
 * one, unless one was tapped. Done (swipe right) and skip (swipe left) end the current task; a
 * tapped task moves up to just before the current one and becomes current (a skipped one comes
 * back). After the tasks, or tapped early, "I'm at the gym" is current: swipe right to arrive,
 * left for no gym today. Each task records when it became current and when it ended.
 *
 * A run can also be made by hand (ADR 0042): its alarm carries "once". A list started with no set
 * time has no countdown, a routine on its own has no arrival and is over after its last step, and
 * something with only a name is just logged. Steps already done that day come in as done, first on
 * the list; they belong to the run they were done in, so this one doesn't record them.
 *
 * With a trip (ADR 0043) the alarm carries "leaveAt", and "Head out" comes between the tasks and the
 * arrival: everything counts down to leaving, then to the start. Swiped right it is left, and the
 * arrival is current whatever is still open; "not yet" takes it back. Something set just once
 * carries "oneTime": its name is its own, not a usual place.
 *
 * A routine started right away against a time (ADR 0044) carries "aim" in its "once": "startAt" is when
 * to be ready ("ready"), or to be there ("there", with a trip). It counts down and ends on "I'm ready"
 * or "I'm there". Steps left out before it started carry "leftOut" and come in as skipped.
 *
 * A task's small items (ADR 0035) are ticked or skipped one by one, and the task isn't done while
 * one is still open; skipping the task needs no answer about them.
 */
final class CommitmentRun {
    enum Phase { RINGING, SNOOZED, QUIET, STARTED, DONE }

    /** The current item when it is the arrival ("I'm at the gym"), not a task. */
    static final String ARRIVAL = "arrival";
    /** The current item when it is "Head out". */
    static final String LEAVE = "leave";

    static final class Task {
        final String id;
        final String name;
        final int minutes;
        /** Small things that go with it ("Grab a protein bar"), ticked while it's current. */
        final List<Item> items = new ArrayList<>();
        /** "open", "done" or "skipped". */
        String status = "open";
        long startedAt;
        long at;
        /** When it was done earlier today, not on this list; 0 if it wasn't. */
        long earlierAt;

        Task(String id, String name, int minutes) {
            this.id = id;
            this.name = name;
            this.minutes = minutes;
        }

        boolean open() {
            return "open".equals(status);
        }

        /** Done, and not on this list. */
        boolean carried() {
            return earlierAt > 0 && at == earlierAt && "done".equals(status);
        }

        /** Done earlier today, at {@code when}: it needn't be done again. */
        void carry(long when) {
            status = "done";
            earlierAt = when;
            at = when;
        }

        /** Small items still neither ticked nor skipped. */
        int itemsLeft() {
            int left = 0;
            for (Item item : items) if (item.open()) left++;
            return left;
        }
    }

    static final class Item {
        final String name;
        /** "open", "done" or "skipped". */
        String status;

        Item(String name, String status) {
            this.name = name;
            this.status = "done".equals(status) || "skipped".equals(status) ? status : "open";
        }

        boolean open() {
            return "open".equals(status);
        }
    }

    /** Phone-made UUID, the run's id on the server. */
    final String id;
    final String day;
    /** The plan's commitment alarm: id, name, at, startAt, endAt, tasks [{id, name, minutes}]. */
    final JSONObject alarm;
    /** The tasks in their order now (a tapped one moves up). */
    final List<Task> tasks = new ArrayList<>();

    Phase phase = Phase.RINGING;
    long rangAt;
    int snoozedMinutes;
    long startedAt;
    long nextAt;
    long updatedAt;
    /** The tapped task (or {@link #LEAVE}), while open; else the first open task is current. */
    String currentId;
    /** "I'm at the gym" was tapped before the tasks were through. */
    boolean arrivalFirst;
    /** When "Head out" was swiped; 0 while not left. */
    long leftAt;
    long arrivedAt;
    boolean noGym;

    CommitmentRun(String id, String day, JSONObject alarm) {
        this.id = id;
        this.day = day;
        this.alarm = alarm;
    }

    /** A new run for the plan's alarm, with its tasks as planned. */
    static CommitmentRun fresh(String id, String day, JSONObject alarm) {
        CommitmentRun run = new CommitmentRun(id, day, alarm);
        JSONArray planned = alarm.optJSONArray("tasks");
        for (int i = 0; planned != null && i < planned.length(); i++) {
            JSONObject t = planned.optJSONObject(i);
            if (t == null) continue;
            Task task = new Task(t.optString("id"), t.optString("name"), t.optInt("minutes"));
            readItems(t, task);
            if (t.optLong("doneAt") > 0) task.carry(t.optLong("doneAt"));
            else if (t.optBoolean("leftOut")) {
                task.status = "skipped";
                task.at = alarm.optLong("at");
            }
            run.tasks.add(task);
        }
        run.carriedFirst();
        return run;
    }

    /**
     * Takes over what {@code last}, the run before this one, got done today: the app may not have
     * been open since to hand it over. Arriving used its steps up, and a routine done in full
     * starts afresh (the app's rules, lib/view/any_time.dart).
     */
    void carryFrom(CommitmentRun last) {
        if (last == null || last.isTest() || !last.day.equals(day) || last.id.equals(id)) return;
        if (oneTime()) {
            // The very same steps stay done, even once the gym is over (ADR 0043).
            for (Task t : tasks) {
                Task before = last.task(t.id);
                if (before != null && "done".equals(before.status) && t.open()
                        && t.name.equals(before.name)) {
                    t.carry(before.at);
                }
            }
            carriedFirst();
            return;
        }
        boolean been = last.arrivedAt > 0 && !last.ofRoutine();
        boolean all = true;
        for (Task t : tasks) {
            if (been) {
                if (t.carried() && t.at <= last.arrivedAt) {
                    t.status = "open";
                    t.at = 0;
                    t.earlierAt = 0;
                }
            } else {
                Task before = last.task(t.id);
                boolean done = before != null && "done".equals(before.status);
                if (done && t.open()) t.carry(before.at);
                all &= done || t.carried();
            }
        }
        if (ofRoutine() && !been && all) {
            // What was left out this once stays out (ADR 0044).
            for (Task t : tasks) {
                if (!t.carried()) continue;
                t.status = "open";
                t.at = 0;
                t.earlierAt = 0;
            }
        }
        carriedFirst();
    }

    /** Steps done earlier stand together at the top, the others keep their order. */
    private void carriedFirst() {
        List<Task> first = new ArrayList<>();
        for (Task t : tasks) if (t.carried()) first.add(t);
        tasks.removeAll(first);
        tasks.addAll(0, first);
    }

    // --- Made by hand (ADR 0042) -----------------------------------------------------------

    private JSONObject once() {
        return alarm.optJSONObject("once");
    }

    /** Not from the week's plan. */
    boolean byHand() {
        return once() != null;
    }

    /** A shared routine by itself, not a commitment's steps. */
    private boolean ofRoutine() {
        return byHand() && "routine".equals(once().optString("of"));
    }

    /** A routine on its own, with nothing to arrive at. */
    boolean alone() {
        return ofRoutine() && !aimed();
    }

    /** Started right away against a time (ADR 0044). */
    boolean aimed() {
        return byHand() && !once().optString("aim").isEmpty();
    }

    /** Against a time to be ready by, with nowhere to be. */
    boolean toBeReady() {
        return byHand() && "ready".equals(once().optString("aim"));
    }

    /** Only a name ("A walk"): starting it is all there is. */
    boolean onlyName() {
        return byHand() && "other".equals(once().optString("of"));
    }

    /** Whether there is a start to count down to. */
    boolean countdown() {
        return !byHand() || once().optBoolean("timed") && !alone();
    }

    /** "In 5 min" while it leaves time for every task; getting ready alone has nothing to miss. */
    boolean canSnooze(long now) {
        return alone() ? now + CommitmentText.SNOOZE_MINUTES * 60_000L < endAt()
                : CommitmentText.canSnooze(CommitmentText.minutesLeft(target(), now),
                        taskMinutes());
    }

    // --- With a trip (ADR 0043) --------------------------------------------------------------

    /** When to head out, or 0 without a trip. */
    long leaveAt() {
        return countdown() ? alarm.optLong("leaveAt") : 0;
    }

    boolean trip() {
        return leaveAt() > 0;
    }

    boolean left() {
        return leftAt > 0;
    }

    /** Still to head out. */
    boolean toLeave() {
        return trip() && !left();
    }

    /**
     * What "5 min" is said before: leaving, or the time to be ready by. 0 when there is nothing to say
     * it for, or the list began too close to it to need telling.
     */
    long lastCall() {
        long at = toLeave() ? leaveAt() : toBeReady() ? startAt() : 0;
        return aimed() && at - startedAt <= LAST_CALL_FROM_MS ? 0 : at;
    }

    private static final long LAST_CALL_FROM_MS = 10 * 60_000L;

    /** "I'm ready", from the banner: it ends there, whatever is still open. */
    void ready(long now) {
        if (phase == Phase.DONE || !toBeReady()) return;
        arrivedAt = now;
        phase = Phase.DONE;
    }

    /** What the minutes count down to: leaving, then the start. */
    long target() {
        return toLeave() ? leaveAt() : startAt();
    }

    /** Set for one day only: "Movie", not "the gym". */
    boolean oneTime() {
        return alarm.optBoolean("oneTime");
    }

    /** The name mid-sentence: "gym", or a one-time one as it was written. */
    String inLine() {
        return oneTime() ? name() : WakeText.inLine(name());
    }

    /** On the usual alarm before something set just once: {name, at}, when to be home by. */
    JSONObject homeBy() {
        return alarm.optJSONObject("homeBy");
    }

    /** "I'm heading out", from the banner or the list: the arrival is current. */
    void headOut(long now) {
        if (!toLeave() || phase == Phase.DONE) return;
        leftAt = now;
        currentId = null;
        arrivalFirst = false;
    }

    /** "Not yet": back home, with the list as it was. */
    void notLeft(long now) {
        if (phase == Phase.DONE || !left()) return;
        leftAt = 0;
        currentId = null;
        arrivalFirst = false;
        markStarted(now);
    }

    /** A tap on "Head out" before the tasks are through: it becomes current. */
    void pickLeave() {
        if (phase == Phase.DONE || !toLeave()) return;
        currentId = LEAVE;
        arrivalFirst = false;
    }

    String commitmentId() {
        return alarm.optString("id");
    }

    /** A test from Settings: never kept as a run, never counted as the day's ring. */
    boolean isTest() {
        return alarm.optBoolean("test");
    }

    String name() {
        return alarm.optString("name");
    }

    long startAt() {
        return alarm.optLong("startAt");
    }

    /** When the commitment itself is over (the gym's 9:30). */
    long endAt() {
        return Math.max(alarm.optLong("endAt"), startAt());
    }

    /** The open tasks' minutes, in order (all of them until the checklist starts). */
    int[] taskMinutes() {
        List<Integer> open = new ArrayList<>();
        for (Task t : tasks) if (t.open()) open.add(t.minutes);
        int[] minutes = new int[open.size()];
        for (int i = 0; i < minutes.length; i++) minutes[i] = open.get(i);
        return minutes;
    }

    // --- The checklist ---------------------------------------------------------------------

    private Task task(String taskId) {
        for (Task t : tasks) if (t.id.equals(taskId)) return t;
        return null;
    }

    private Task firstOpen() {
        for (Task t : tasks) if (t.open()) return t;
        return null;
    }

    /** The current task's id, {@link #LEAVE}, {@link #ARRIVAL}, or null once done. */
    String current() {
        if (phase == Phase.DONE || alone() && firstOpen() == null) return null;
        Task tapped = asTask(currentId);
        if (arrivalFirst) return ARRIVAL;
        if (tapped != null && tapped.open()) return tapped.id;
        if (left()) return ARRIVAL;
        Task first = firstOpen();
        if (first != null && !LEAVE.equals(currentId)) return first.id;
        return toLeave() ? LEAVE : ARRIVAL;
    }

    /** {@code current} when it is a task, else null. */
    private Task asTask(String current) {
        return current == null || ARRIVAL.equals(current) || LEAVE.equals(current)
                ? null : task(current);
    }

    int doneCount() {
        int done = 0;
        for (Task t : tasks) if ("done".equals(t.status)) done++;
        return done;
    }

    /** What {@link #doneCount} is out of. Against a time, a step left out isn't one to do. */
    int total() {
        int total = 0;
        for (Task t : tasks) if (!aimed() || !"skipped".equals(t.status)) total++;
        return total;
    }

    /** Start: the checklist begins with its first task. */
    void start(long now) {
        startedAt = now;
        phase = Phase.STARTED;
        nextAt = 0;
        if (onlyName()) {
            arrivedAt = now;
            phase = Phase.DONE;
            return;
        }
        markStarted(now);
    }

    /**
     * Swipe right on the current item: the task is done, or arrived. A task with small items still
     * open stays as it is.
     */
    void done(long now) {
        String current = current();
        if (current == null) return;
        if (ARRIVAL.equals(current)) {
            arrivedAt = now;
            phase = Phase.DONE;
            return;
        }
        if (LEAVE.equals(current)) {
            headOut(now);
            return;
        }
        Task t = task(current);
        if (t.itemsLeft() == 0) end(t, "done", now);
        endIfAllDone(now);
    }

    /** A routine on its own is over after its last step. */
    private void endIfAllDone(long now) {
        if (!alone() || firstOpen() != null) return;
        phase = Phase.DONE;
        nextAt = 0;
        if (doneCount() > 0) arrivedAt = now;
        else noGym = true;
    }

    /**
     * Swipe left on the current item: the task is skipped, or no gym today. Nothing on "Head out",
     * nor on a one-time arrival or against a time: "Not today" is behind the list's dots.
     */
    void skip(long now) {
        String current = current();
        if (current == null || LEAVE.equals(current)
                || ARRIVAL.equals(current) && (oneTime() || aimed())) {
            return;
        }
        if (ARRIVAL.equals(current)) {
            noGym = true;
            phase = Phase.DONE;
            return;
        }
        Task t = task(current);
        if (t.earlierAt == 0) {
            end(t, "skipped", now);
        } else {
            // Not again after all: it is still done from before.
            t.carry(t.earlierAt);
            currentId = null;
            markStarted(now);
        }
        endIfAllDone(now);
    }

    /** "Not today", at any point: what was done stays done, and the checklist is over. */
    void notToday() {
        if (phase == Phase.DONE && !unanswered()) return;
        noGym = true;
        phase = Phase.DONE;
        nextAt = 0;
    }

    /** Undo on "No gym today": the checklist carries on where it was. */
    void reopen(long now) {
        if (phase != Phase.DONE || !noGym) return;
        noGym = false;
        if (startedAt == 0) {
            start(now);
        } else {
            phase = Phase.STARTED;
        }
    }

    /**
     * The commitment's time is over with nothing said: the checklist ends without a word on
     * whether you went, since nobody knows. True if it ended now. A ringing one is left to its own
     * time limit.
     */
    boolean endIfOver(long now) {
        if (phase == Phase.DONE || phase == Phase.RINGING || now < endAt()) return false;
        phase = Phase.DONE;
        nextAt = 0;
        return true;
    }

    /** Over, with neither "I'm at the gym" nor "Not today". */
    boolean unanswered() {
        return phase == Phase.DONE && arrivedAt == 0 && !noGym;
    }

    private void end(Task t, String status, long now) {
        t.status = status;
        t.at = now;
        currentId = null;
        markStarted(now);
    }

    /** A tap on a task that isn't done: it moves up to just before the current one. */
    void pick(String taskId, long now) {
        if (phase == Phase.DONE) return;
        Task t = task(taskId);
        if (t == null || "done".equals(t.status)) return;
        String current = current();
        t.status = "open";
        t.at = 0;
        tasks.remove(t);
        Task before = asTask(current);
        int at = before == null ? indexAfterLastClosed() : tasks.indexOf(before);
        tasks.add(at, t);
        currentId = t.id;
        arrivalFirst = false;
        markStarted(now);
    }

    /**
     * Swipe left on a done task, then Not done: it is open again where it stands, and current, to
     * finish it. Its small items keep their ticks.
     */
    void undo(String taskId, long now) {
        if (phase == Phase.DONE) return;
        Task t = task(taskId);
        if (t == null || !"done".equals(t.status)) return;
        t.status = "open";
        t.at = 0;
        currentId = t.id;
        arrivalFirst = false;
        markStarted(now);
    }

    /**
     * A small item, by its place in the task: "done" (ticked), "skipped" (not taking it), or
     * "open" again.
     */
    void markItem(String taskId, int index, String status) {
        if (phase == Phase.DONE) return;
        Task t = task(taskId);
        if (t == null || !t.open() || index < 0 || index >= t.items.size()) return;
        t.items.get(index).status = status;
    }

    /**
     * A task dragged to place {@code to} (counted without it), in this checklist only: My rhythm
     * keeps its order (ADR 0037). Dropped above the current one, it goes just before it and is
     * current; the current one dragged down gives way to the first open task. A done or skipped
     * task doesn't move.
     */
    void move(String taskId, int to, long now) {
        if (phase == Phase.DONE) return;
        Task t = task(taskId);
        if (t == null || !t.open()) return;
        String current = current();
        tasks.remove(t);
        int at = Math.max(0, Math.min(to, tasks.size()));
        if (t.id.equals(current)) {
            currentId = null;
        } else if (asTask(current) != null) {
            int currentAt = tasks.indexOf(asTask(current));
            currentId = at <= currentAt ? t.id : current;
            at = Math.max(at, currentAt);
        }
        tasks.add(at, t);
        markStarted(now);
    }

    /** Where a tapped task goes when the arrival is current: after the done and skipped ones. */
    private int indexAfterLastClosed() {
        int at = 0;
        for (int i = 0; i < tasks.size(); i++) if (!tasks.get(i).open()) at = i + 1;
        return at;
    }

    /** A tap on "I'm at the gym" before the tasks are through: it becomes current. */
    void pickArrival() {
        if (phase != Phase.DONE) arrivalFirst = true;
    }

    private void markStarted(long now) {
        Task t = asTask(current());
        if (t != null && t.startedAt == 0) t.startedAt = now;
    }

    // --- JSON ----------------------------------------------------------------------------------

    /** What the server keeps: a CommitmentRun body, with an event for each task done or skipped. */
    JSONObject body() throws JSONException {
        JSONArray events = new JSONArray();
        for (Task t : tasks) {
            if (t.open() || t.carried()) continue;
            events.put(new JSONObject()
                    .put("taskId", t.id)
                    .put("name", t.name)
                    .put("plannedMinutes", t.minutes)
                    .put("status", t.status)
                    .put("startedAt", t.startedAt > 0 ? (Object) t.startedAt : JSONObject.NULL)
                    .put("at", t.at));
        }
        JSONObject body = new JSONObject()
                .put("kind", "commitment")
                .put("commitmentId", commitmentId())
                .put("rangAt", rangAt)
                .put("snoozedMinutes", snoozedMinutes)
                .put("startedAt", startedAt > 0 ? (Object) startedAt : JSONObject.NULL)
                .put("arrivedAt", arrivedAt > 0 ? (Object) arrivedAt : JSONObject.NULL)
                .put("skipped", noGym)
                .put("tasks", events)
                .put("plan", plan());
        if (left()) body.put("leftAt", leftAt);
        return byHand() ? body.put("once", once()) : body;
    }

    /** The commitment as planned when it rang, so later changes in My rhythm leave this day be. */
    private JSONObject plan() throws JSONException {
        JSONArray planned = new JSONArray();
        JSONArray from = alarm.optJSONArray("tasks");
        for (int i = 0; from != null && i < from.length(); i++) {
            JSONObject t = from.optJSONObject(i);
            if (t == null) continue;
            planned.put(new JSONObject()
                    .put("id", t.optString("id"))
                    .put("name", t.optString("name"))
                    .put("minutes", t.optInt("minutes")));
        }
        JSONObject plan = new JSONObject()
                .put("name", name())
                .put("startAt", startAt())
                .put("tasks", planned);
        if (trip()) plan.put("leaveAt", leaveAt());
        if (oneTime()) plan.put("oneTime", true);
        return plan;
    }

    /** What the app's checklist screen draws (lib/alarms/phone_ready.dart). */
    JSONObject snapshot() throws JSONException {
        JSONArray list = new JSONArray();
        for (Task t : tasks) list.put(taskJson(t));
        String current = current();
        return new JSONObject()
                .put("id", id)
                .put("day", day)
                .put("name", name())
                .put("startAt", startAt())
                .put("endAt", endAt())
                .put("phase", phase.name())
                .put("startedAt", startedAt)
                .put("arrivedAt", arrivedAt)
                .put("noGym", noGym)
                .put("countdown", countdown())
                .put("alone", alone())
                .put("leaveAt", leaveAt())
                .put("leftAt", leftAt)
                .put("oneTime", oneTime())
                .put("aim", aimed() ? once().optString("aim") : JSONObject.NULL)
                .put("current", current == null ? JSONObject.NULL : current)
                .put("tasks", list);
    }

    private static void readItems(JSONObject json, Task task) {
        JSONArray items = json.optJSONArray("items");
        JSONArray statuses = json.optJSONArray("itemStatus");
        for (int i = 0; items != null && i < items.length(); i++) {
            String item = items.optString(i, null);
            // Kept beside the names, so a checklist begun before items were ticked still reads.
            String status = statuses == null ? "open" : statuses.optString(i, "open");
            if (item != null) task.items.add(new Item(item, status));
        }
    }

    private static JSONObject taskJson(Task t) throws JSONException {
        JSONArray items = new JSONArray();
        JSONArray statuses = new JSONArray();
        for (Item item : t.items) {
            items.put(item.name);
            statuses.put(item.status);
        }
        return new JSONObject()
                .put("id", t.id)
                .put("name", t.name)
                .put("minutes", t.minutes)
                .put("items", items)
                .put("itemStatus", statuses)
                .put("status", t.status)
                .put("startedAt", t.startedAt)
                .put("at", t.at)
                .put("earlierAt", t.earlierAt);
    }

    String toJsonString() {
        try {
            JSONArray list = new JSONArray();
            for (Task t : tasks) list.put(taskJson(t));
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
                    .put("currentId", currentId == null ? JSONObject.NULL : currentId)
                    .put("arrivalFirst", arrivalFirst)
                    .put("leftAt", leftAt)
                    .put("arrivedAt", arrivedAt)
                    .put("noGym", noGym)
                    .put("tasks", list)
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
            run.currentId = o.isNull("currentId") ? null : o.optString("currentId", null);
            run.arrivalFirst = o.optBoolean("arrivalFirst");
            run.leftAt = o.optLong("leftAt");
            run.arrivedAt = o.optLong("arrivedAt");
            run.noGym = o.optBoolean("noGym");
            JSONArray list = o.optJSONArray("tasks");
            for (int i = 0; list != null && i < list.length(); i++) {
                JSONObject t = list.getJSONObject(i);
                Task task = new Task(t.getString("id"), t.getString("name"), t.getInt("minutes"));
                readItems(t, task);
                task.status = t.optString("status", "open");
                task.startedAt = t.optLong("startedAt");
                task.at = t.optLong("at");
                task.earlierAt = t.optLong("earlierAt");
                run.tasks.add(task);
            }
            return run;
        } catch (JSONException | IllegalArgumentException e) {
            return null;
        }
    }
}
