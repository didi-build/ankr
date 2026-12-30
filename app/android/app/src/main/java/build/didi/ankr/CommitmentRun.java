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
 *   RINGING, SNOOZED or QUIET ──Start──▶ STARTED ──Head out, or the last step──▶ DONE
 *   any of them ──Not today, or the commitment is over (ADR 0038)──▶ DONE
 * </pre>
 *
 * The checklist (locked board screen, "Get ready checklist"): the current task is the first open
 * one, unless one was tapped. Done (swipe right) and skip (swipe left) end the current task; a
 * tapped task moves up to just before the current one and becomes current (a skipped one comes
 * back). Heading out is the end of it (ADR 0046): nobody is asked to say they arrived. Each task
 * records when it became current and when it ended.
 *
 * A run can also be made by hand (ADR 0042): its alarm carries "once". A list started with no set
 * time has no countdown, a routine on its own has no arrival and is over after its last step, and
 * something with only a name is just logged. Steps already done that day come in as done, first on
 * the list; they belong to the run they were done in, so this one doesn't record them.
 *
 * With a trip (ADR 0043) the alarm carries "leaveAt", and "Head out" comes after the tasks: everything
 * counts down to leaving, and swiped right the list is over, whatever is still open. Without one it
 * is over after its last task. Something set just once carries "oneTime": its name is its own, not a
 * usual place.
 *
 * A routine started right away against a time (ADR 0044) carries "aim" in its "once": "startAt" is when
 * to be ready ("ready"), or to be there ("there", with a trip). It counts down and ends on "I'm ready"
 * or "Head out". Steps left out before it started carry "leftOut" and come in as skipped.
 *
 * The time can move while the list runs ({@link #retime}), for this run only. A step that takes so
 * long that the next one should have started gets one small buzz ({@link #behindAt}).
 *
 * Eating is a task too (ADR 0047), {@link #EAT}, with one difference: a log is what counts. Once food is
 * logged ({@link #ate}) it is "Eating breakfast" until it is swiped done, and swiped left before that it is
 * brought along ({@link #PACK}) rather than skipped.
 *
 * A step can be added while the list runs ({@link #add}, ADR 0048), for this run only.
 *
 * "Not starting yet" opens the checklist with no step's time counting ({@link #open}, ADR 0052). It
 * waits for Start on the list ({@link #begin}). A step swiped done without it was done, but nobody
 * knows how long it took.
 *
 * A task's small items (ADR 0035) are ticked or skipped one by one, and the task isn't done while
 * one is still open; skipping the task needs no answer about them.
 */
final class CommitmentRun {
    enum Phase { RINGING, SNOOZED, QUIET, STARTED, DONE }

    /** The current item when it is "I'm ready", not a task: only against a time to be ready by. */
    static final String ARRIVAL = "arrival";
    /** The current item when it is "Head out". */
    static final String LEAVE = "leave";
    /** The steps about food (lib/alarms/phone_ready.dart knows the same ids). */
    static final String EAT = "eat";
    static final String PACK = "pack";
    private static final String PACK_NAME = "Pack something to eat";
    private static final int PACK_MINUTES = 5;
    /** The most steps the server takes of one run (LIMITS.tasks in src/core/routines.ts). */
    private static final int MAX_TASKS = 20;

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
        /** On {@link #EAT}, when the food was logged; 0 before that. */
        long loggedAt;

        Task(String id, String name, int minutes) {
            this.id = id;
            this.name = name;
            this.minutes = minutes;
        }

        boolean open() {
            return "open".equals(status);
        }

        /** About food: only what was eaten or packed for this list counts on it. */
        boolean food() {
            return EAT.equals(id) || PACK.equals(id);
        }

        /** The eating step with nothing logged yet. */
        boolean toLog() {
            return EAT.equals(id) && open() && loggedAt == 0;
        }

        /** Its name now: "Eat breakfast" is "Eating breakfast" once logged. */
        String title() {
            return open() && loggedAt > 0 && name.startsWith("Eat ")
                    ? "Eating " + name.substring(4) : name;
        }

        /** Done, and not on this list. */
        boolean carried() {
            return earlierAt > 0 && at == earlierAt && "done".equals(status);
        }

        /** The step out of the door, where a commitment has one instead of a trip. */
        boolean goesOut() {
            return "out".equals(id) || name.toLowerCase(java.util.Locale.ROOT).startsWith("head out");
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
    /** "I'm ready" was tapped before the tasks were through. */
    boolean arrivalFirst;
    /** When it was over: "Head out" swiped, or without a trip the last task ended; 0 before that. */
    long leftAt;
    /** The task the falling-behind buzz was given for: one buzz each. */
    String nudgedFor;
    long arrivedAt;
    boolean noGym;
    /** The checklist is open, but its first step hasn't begun ("Not starting yet", ADR 0052). */
    private boolean waiting;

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
                if (before != null && !t.food() && "done".equals(before.status) && t.open()
                        && t.name.equals(before.name)) {
                    t.carry(before.at);
                }
            }
            carriedFirst();
            return;
        }
        boolean been = last.went() && !last.ofRoutine();
        long wentAt = last.leftAt > 0 ? last.leftAt : last.arrivedAt;
        boolean all = true;
        for (Task t : tasks) {
            if (t.food()) continue;
            if (been) {
                if (t.carried() && t.at <= wentAt) {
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

    /** It happened: headed out, ready, or said to have arrived before ADR 0046. */
    boolean went() {
        return leftAt > 0 || arrivedAt > 0;
    }

    /** Still to head out. */
    boolean toLeave() {
        return trip() && leftAt == 0;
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

    /** What the minutes count down to: leaving, or the start without a trip. */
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

    /** "I'm heading out", from the banner or the list: it is over, whatever is still open. */
    void headOut(long now) {
        if (!toLeave() || phase == Phase.DONE) return;
        leftAt = now;
        phase = Phase.DONE;
        nextAt = 0;
    }

    /**
     * The time to be there (or ready) moves by {@code minutes}, and when to leave and the end with it,
     * in this run only. Nothing without a time, or to one whose end is past.
     */
    void retime(int minutes, long now) {
        long by = minutes * 60_000L;
        if (phase == Phase.DONE || !countdown() || by == 0 || endAt() + by <= now) return;
        try {
            long leave = leaveAt();
            long end = endAt();
            alarm.put("startAt", startAt() + by).put("endAt", end + by);
            if (leave > 0) alarm.put("leaveAt", leave + by);
            // The day tells from this when a list made by hand is over.
            if (byHand()) once().put("endAt", once().optLong("endAt") + by);
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
        nudgedFor = null;
    }

    // --- Falling behind (ADR 0046) --------------------------------------------------------------

    /** What the buzz says: the step to start now, and what it costs not to. */
    static final class Behind {
        /** "Brush teeth now" */
        final String title;
        /** "or Shower won't fit" */
        final String text;

        Behind(String title, String text) {
            this.title = title;
            this.text = text;
        }
    }

    /** The task to start next: the open one after the current one, or null. While waiting, the current. */
    private Task nextTask() {
        Task current = asTask(current());
        if (waiting()) return current;
        if (current == null) return null;
        for (Task t : tasks) if (t.open() && t != current) return t;
        return null;
    }

    /**
     * When to say that the next task should be starting: the last moment that still leaves time for it
     * and all after it, or, when that is past already, once the current one has had its minutes. 0
     * when there is nothing to say: no time to make, nothing after the current task, said already, or
     * so close to leaving that "Leave in 5 min" says it. While waiting to start it is the last moment
     * that leaves time for every step.
     */
    long behindAt() {
        if (phase != Phase.STARTED || !countdown()) return 0;
        Task current = asTask(current());
        if (current == null || nextTask() == null || current.id.equals(nudgedFor)) return 0;
        int all = CommitmentText.sum(taskMinutes());
        long at = waiting() ? target() - all * 60_000L
                : Math.max(target() - (all - current.minutes) * 60_000L,
                        current.startedAt + current.minutes * 60_000L);
        long call = lastCall();
        long until = call > 0 ? call - CommitmentAlarms.LEAVE_SOON_MINUTES * 60_000L : target();
        return at < until ? at : 0;
    }

    /** The words for {@link #behindAt}, if the next task started at {@code now}. */
    Behind behind(long now) {
        Task current = asTask(current());
        Task next = nextTask();
        if (current == null || next == null) return null;
        String title = next.name + " now";
        // Getting out of the door can't be dropped: its minutes are kept, and it is never the cost.
        int left = CommitmentText.minutesUntil(target(), now);
        List<Task> after = new ArrayList<>();
        for (Task t : tasks) {
            if (!t.open() || t == current && t != next) continue;
            if (t.goesOut()) left -= t.minutes;
            else after.add(t);
        }
        int used = 0;
        List<Task> lost = new ArrayList<>();
        for (Task t : after) {
            used += t.minutes;
            if (used > left) lost.add(t);
        }
        if (lost.contains(next) || next.goesOut() && left < 0) {
            return new Behind(title, "You're " + (used - left) + " min behind");
        }
        if (lost.size() == 1) return new Behind(title, lost.get(0).name + " won't fit");
        if (!lost.isEmpty()) {
            return new Behind(title, lost.get(0).name + " and " + (lost.size() - 1)
                    + " more won't fit");
        }
        Task last = after.isEmpty() ? null : after.get(after.size() - 1);
        return new Behind(title, last == null || last == next ? "to stay on track"
                : "or " + last.name + " won't fit");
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

    /** The current task's id, {@link #LEAVE}, {@link #ARRIVAL}, or null once nothing is left. */
    String current() {
        if (phase == Phase.DONE) return null;
        Task tapped = asTask(currentId);
        if (arrivalFirst && toBeReady()) return ARRIVAL;
        if (tapped != null && tapped.open()) return tapped.id;
        Task first = firstOpen();
        if (first != null && !LEAVE.equals(currentId)) return first.id;
        return trip() ? LEAVE : toBeReady() ? ARRIVAL : null;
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

    /** "Not starting yet": the checklist opens, and its first task waits for {@link #begin}. */
    void open(long now) {
        waiting = !onlyName();
        start(now);
    }

    /** Start on a waiting checklist: the current task's time counts from now. */
    void begin(long now) {
        if (phase != Phase.STARTED || !waiting) return;
        waiting = false;
        startedAt = now;
        // Said for not having started.
        nudgedFor = null;
        markStarted(now);
    }

    /** The current task hasn't begun. Eating begins with a log, so it never waits for Start. */
    boolean waiting() {
        Task current = asTask(current());
        return waiting && current != null && !EAT.equals(current.id);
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
        // Everything was done before: there is nothing to wait for.
        endIfAllDone(now);
    }

    /**
     * Swipe right on the current item: the task is done, or it's time to go. A task with small items still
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
        if (t.toLog()) return;
        if (t.itemsLeft() == 0) {
            // Started without saying so: its own time stays unknown, the next one's counts.
            waiting = false;
            end(t, "done", now);
        }
        endIfAllDone(now);
    }

    /** Without a trip, or a time to be ready by, it is over after its last step. */
    private void endIfAllDone(long now) {
        if (trip() || toBeReady() || firstOpen() != null) return;
        phase = Phase.DONE;
        nextAt = 0;
        if (!alone()) leftAt = now;
        else if (doneCount() > 0) arrivedAt = now;
        else noGym = true;
    }

    /**
     * Swipe left on the current item: the task is skipped. Nothing on "Head out" or "I'm ready":
     * "Not today" is behind the list's dots. Eating is brought along instead, and once logged it can
     * only be finished.
     */
    void skip(long now) {
        String current = current();
        Task t = asTask(current);
        if (t == null || t.loggedAt > 0) return;
        if (EAT.equals(t.id) && t.earlierAt == 0) {
            eat("bring", PACK_NAME, PACK_MINUTES, now);
            return;
        }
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

    /**
     * When to eat changes (ADR 0047): "before" puts the eating step first and current, "bring" a step to
     * pack food last, "later" neither. Nothing once food is logged or packed.
     */
    void eat(String way, String name, int minutes, long now) {
        if (phase == Phase.DONE) return;
        for (Task t : tasks) {
            if (t.food() && (t.loggedAt > 0 || "done".equals(t.status))) return;
        }
        // A step that goes was never done: it leaves no trace, on the list or in what is kept of it.
        for (int i = tasks.size() - 1; i >= 0; i--) if (tasks.get(i).food()) tasks.remove(i);
        if (task(currentId) == null && !LEAVE.equals(currentId)) currentId = null;
        if ("before".equals(way)) {
            Task before = asTask(current());
            Task eat = new Task(EAT, name, minutes);
            tasks.add(before == null ? indexAfterLastClosed() : tasks.indexOf(before), eat);
            currentId = eat.id;
            arrivalFirst = false;
        } else if ("bring".equals(way)) {
            tasks.add(lastPlace(), new Task(PACK, name, minutes));
        }
        markStarted(now);
        endIfAllDone(now);
    }

    /** The end of the list, or before the step out of the door, where it ends on one. */
    private int lastPlace() {
        int at = tasks.size();
        while (at > 0 && tasks.get(at - 1).open() && tasks.get(at - 1).goesOut()) at--;
        return at;
    }

    /**
     * A step thought of along the way, with an {@code id} of its own (ADR 0048): last, in this checklist
     * only. Current only when nothing before it is open. One place is kept for food, so what is done
     * always fits what the server takes.
     */
    void add(String id, String name, int minutes, long now) {
        if (phase == Phase.DONE) return;
        int own = 0;
        for (Task t : tasks) if (!t.food()) own++;
        if (own >= MAX_TASKS - 1) return;
        tasks.add(lastPlace(), new Task(id, name, minutes));
        markStarted(now);
    }

    /**
     * Food was logged, eaten {@code minutesAgo}. The eating step is under way, and current; or done, if
     * that was longer ago than eating takes. False when there is no such step to do.
     */
    boolean ate(int minutesAgo, long now) {
        Task t = task(EAT);
        if (phase == Phase.DONE || t == null || !t.toLog()) return false;
        t.loggedAt = now - minutesAgo * 60_000L;
        if (minutesAgo >= t.minutes) {
            boolean current = t.id.equals(current());
            t.status = "done";
            t.at = now;
            if (current) {
                currentId = null;
                markStarted(now);
            }
            endIfAllDone(now);
            return true;
        }
        begin(now);
        t.startedAt = t.loggedAt;
        currentId = t.id;
        arrivalFirst = false;
        return true;
    }

    /** "Not today", at any point: what was done stays done, and the checklist is over. */
    void notToday() {
        if (phase == Phase.DONE && !unanswered()) return;
        noGym = true;
        phase = Phase.DONE;
        nextAt = 0;
    }

    /**
     * Undo on how it ended: the checklist carries on where it was. After "No gym today" or "Head out"
     * nothing else changes; where the last task ended it, that one is open again.
     */
    void reopen(long now) {
        if (phase != Phase.DONE || !noGym && leftAt == 0) return;
        if (leftAt > 0 && !trip()) {
            for (Task t : tasks) {
                if (t.at != leftAt || t.carried()) continue;
                t.status = "open";
                t.at = 0;
                currentId = t.id;
            }
        }
        leftAt = 0;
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

    /** Over, with neither "Head out" nor "Not today". */
    boolean unanswered() {
        return phase == Phase.DONE && !went() && !noGym;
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

    /** Where a tapped task goes when none is current: after the done and skipped ones. */
    private int indexAfterLastClosed() {
        int at = 0;
        for (int i = 0; i < tasks.size(); i++) if (!tasks.get(i).open()) at = i + 1;
        return at;
    }

    /** A tap on "I'm ready" before the tasks are through: it becomes current. */
    void pickArrival() {
        if (phase != Phase.DONE && toBeReady()) arrivalFirst = true;
    }

    private void markStarted(long now) {
        if (waiting) return;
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
        if (leftAt > 0) body.put("leftAt", leftAt);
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
                .put("waiting", waiting())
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
                .put("earlierAt", t.earlierAt)
                .put("loggedAt", t.loggedAt);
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
                    .put("waiting", waiting)
                    .put("nudgedFor", nudgedFor == null ? JSONObject.NULL : nudgedFor)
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
            run.waiting = o.optBoolean("waiting");
            run.nudgedFor = o.isNull("nudgedFor") ? null : o.optString("nudgedFor", null);
            // On the way when the app was updated to end there (ADR 0046).
            if (run.leftAt > 0) run.phase = Phase.DONE;
            JSONArray list = o.optJSONArray("tasks");
            for (int i = 0; list != null && i < list.length(); i++) {
                JSONObject t = list.getJSONObject(i);
                Task task = new Task(t.getString("id"), t.getString("name"), t.getInt("minutes"));
                readItems(t, task);
                task.status = t.optString("status", "open");
                task.startedAt = t.optLong("startedAt");
                task.at = t.optLong("at");
                task.earlierAt = t.optLong("earlierAt");
                task.loggedAt = t.optLong("loggedAt");
                run.tasks.add(task);
            }
            return run;
        } catch (JSONException | IllegalArgumentException e) {
            return null;
        }
    }
}
