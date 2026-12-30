package build.didi.ankr;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.drawable.Icon;
import android.provider.Settings;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.UUID;

/**
 * Time commitment alarms (ADR 0031), the gym first: each rings at its start less its get-ready
 * tasks less its buffer, from the routine plan the app hands over (RoutinePlanStore), with the
 * app closed and after a reboot.
 *
 * - Ringing is {@link RingService} (sound, vibration, the notification). While the phone is in
 *   use and Ankr may draw over other apps, the banner drops in over the app
 *   ({@link CommitmentBanner}); otherwise the full screen shows ({@link CommitmentActivity}), over
 *   the lock screen through the full-screen intent.
 * - "In 5 min" rings again 5 minutes later, offered while it leaves enough time for every task.
 * - Start opens the get-ready checklist in the app (ankr://app/ready?run=…), which carries the run
 *   on. Unanswered for 10 minutes it snoozes itself if it can, else goes quiet, leaving the
 *   notification to start from.
 * - "Not starting yet" opens the same checklist with no step's time counting, until Start is tapped
 *   on it (ADR 0052).
 * - "Not today" in the app's checklist ends it at any point, and one left unfinished ends by itself
 *   when the commitment is over (ADR 0038).
 * - A list can also start with no alarm ({@link #begin}), and one set for later today rings from
 *   its own run (ADR 0042).
 * - With a trip (ADR 0043) the list counts down to leaving, and {@link LeaveSoon} says so
 *   {@value #LEAVE_SOON_MINUTES} minutes before.
 * - When the next step should be starting and this one isn't done, {@link FallingBehind} gives one
 *   small buzz (ADR 0046).
 * - Each change is kept for the app to send ({@link RunOutbox}).
 *
 * Each step is written to the Developer log ("commitment: …").
 */
final class CommitmentAlarms {
    static final String ACTION_RING = "build.didi.ankr.COMMITMENT_RING";
    static final String ACTION_TIMER = "build.didi.ankr.COMMITMENT_TIMER";
    static final String ACTION_SNOOZE = "build.didi.ankr.COMMITMENT_SNOOZE";
    static final String ACTION_OVER = "build.didi.ankr.COMMITMENT_OVER";
    /** Time to leave soon, and "I'm heading out" on its notification (ADR 0043). */
    static final String ACTION_LEAVE = "build.didi.ankr.COMMITMENT_LEAVE";
    static final String ACTION_HEAD_OUT = "build.didi.ankr.COMMITMENT_HEAD_OUT";
    /** The next step should be starting (ADR 0046). */
    static final String ACTION_BEHIND = "build.didi.ankr.COMMITMENT_BEHIND";
    /** On {@link CommitmentActivity}'s intent: start straight away (the notification's Start). */
    static final String EXTRA_START = "build.didi.ankr.COMMITMENT_START";
    /** The same, for the notification's "Not starting yet" (ADR 0052). */
    static final String EXTRA_NOT_YET = "build.didi.ankr.COMMITMENT_NOT_YET";
    static final String EXTRA_ID = "build.didi.ankr.COMMITMENT_ID";
    static final String EXTRA_DAY = "build.didi.ankr.COMMITMENT_DAY";
    static final String EXTRA_AT = "build.didi.ankr.COMMITMENT_AT";

    static final int NOTIFICATION_ID = 3;
    /** Its quiet note: apart from the ringing one, which goes when the service stops. */
    static final int NOTE_ID = 5;

    // Request codes, apart from the nudges' (0 to 9003) and the wake alarm's (9100 to 9104).
    private static final int PLANNED_ALARM = 9200;
    private static final int RUN_ALARM = 9201;
    private static final int OPEN_SCREEN = 9202;
    private static final int SNOOZE_BUTTON = 9203;
    private static final int START_BUTTON = 9204;
    private static final int OVER_ALARM = 9205;
    private static final int LEAVE_ALARM = 9206;
    // 9207 and 9208 are LeaveSoon's buttons, 9210 FallingBehind's tap.
    private static final int BEHIND_ALARM = 9209;

    private static final int NOT_YET_BUTTON = 9211;

    static final String NOT_YET = "Not starting yet";

    static final int LEAVE_SOON_MINUTES = 5;

    private static final String FILE = "ankr.commitments";
    private static final String RUN = "run";
    /** The planned alarms that rang, so none rings twice: "day|id|at" each. */
    private static final String RANG = "rang";

    private CommitmentAlarms() {}

    // --- What the app hands over ----------------------------------------------------------

    /** A new plan (or a reboot): arms the next commitment alarm, and a snoozed one's timer. */
    static void arm(Context context) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am == null) return;
        long now = System.currentTimeMillis();
        closeIfOver(context);
        CommitmentRun run = run(context);
        setOverTimer(context, run);
        am.cancel(runIntent(context));
        boolean waiting = run != null && (run.phase == CommitmentRun.Phase.SNOOZED
                || run.byHand() && run.phase == CommitmentRun.Phase.QUIET);
        if (waiting && dropIfOff(context, run)) {
            run = null;
        } else if (run != null && run.phase == CommitmentRun.Phase.SNOOZED) {
            setRunTimer(context, Math.max(run.nextAt, now + 1_000));
        } else if (run != null && run.phase == CommitmentRun.Phase.RINGING && run.isTest()) {
            // A test cut off (an update or a crash): it doesn't come back.
            prefs(context).edit().remove(RUN).apply();
            run = null;
            log(context, "dropped an unanswered test alarm");
        } else if (run != null && run.phase == CommitmentRun.Phase.RINGING) {
            // Rebooted mid-ring: ring again straight away.
            setRunTimer(context, now + 1_000);
        }
        JSONObject next = nextPlanned(context, now, run);
        PendingIntent planned = plannedIntent(context, next);
        if (next == null) {
            am.cancel(planned);
            return;
        }
        long at = Math.max(next.optLong("at"), now + 1_000);
        WakeAlarms.setClock(am, at, planned, screenIntent(context));
        log(context, "armed " + next.optString("name") + " for " + next.optString("day")
                + " at " + WakeAlarms.clock(context, at));
    }

    /** Signed out, or alarms cleared: nothing rings, and a ringing alarm stops. */
    static void forget(Context context) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am != null) {
            am.cancel(plannedIntent(context, null));
            am.cancel(runIntent(context));
            am.cancel(overIntent(context));
            am.cancel(leaveIntent(context));
            am.cancel(behindIntent(context));
        }
        LeaveSoon.hide(context);
        FallingBehind.hide(context);
        RingService.stop(context, RingService.Kind.COMMITMENT);
        CommitmentBanner.hide(context);
        ReadyFloat.hide(context);
        clearNotes(context);
        prefs(context).edit().remove(RUN).remove(RANG).apply();
        AnkrWidget.refreshAll(context);
    }

    // --- The alarm, step by step -------------------------------------------------------------

    /** A planned commitment alarm went off: rings unless the plan has changed since. */
    static void ringPlanned(Context context, String id, String day, long at) {
        JSONObject alarm = plannedAlarm(context, id, day, at);
        CommitmentRun run = run(context);
        if (alarm == null) {
            log(context, "skipped " + id + " on " + day + " (no longer planned)");
        } else if (hasRung(context, alarm, run)) {
            log(context, "skipped " + alarm.optString("name") + " (already rang)");
        } else {
            CommitmentRun fresh = freshRun(alarm);
            fresh.carryFrom(run);
            fresh.rangAt = System.currentTimeMillis();
            // A list started by hand has no time of its own to end at soon, so it ends here.
            if (run != null && run.byHand()) endUnfinished(context, run);
            markRung(context, alarm);
            startRinging(context, fresh);
        }
        arm(context);
    }

    /** A run of {@code alarm}, under the id the app gave it when it was set by hand. */
    private static CommitmentRun freshRun(JSONObject alarm) {
        String id = alarm.optString("runId");
        return CommitmentRun.fresh(id.isEmpty() ? UUID.randomUUID().toString() : id,
                alarm.optString("day"), alarm);
    }

    /**
     * Starts {@code alarm}'s list now, with no alarm (ADR 0042). The phone keeps one list at a
     * time, so one in progress ends as "Not today" does, with what was done of it kept. Returns the
     * checklist.
     */
    static String begin(Context context, JSONObject alarm) {
        CommitmentRun next = freshRun(alarm);
        CommitmentRun last = run(context);
        if (last != null && !last.id.equals(next.id)) endUnfinished(context, last);
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am != null) am.cancel(runIntent(context));
        stopShowing(context);
        ReadyFloat.hide(context);
        clearNotes(context);
        LeaveSoon.hide(context);
        FallingBehind.hide(context);
        next.start(System.currentTimeMillis());
        save(context, next);
        log(context, "started " + next.name() + " by hand");
        arm(context);
        return readyRun(context, next.id);
    }

    private static void endUnfinished(Context context, CommitmentRun run) {
        if (run.isTest() || run.phase == CommitmentRun.Phase.DONE) return;
        run.notToday();
        save(context, run);
    }

    // --- Which alarms rang ---------------------------------------------------------------------

    /**
     * One set again for another time today is another alarm, by hand or just once (ADR 0051); a
     * weekly one rings once a day.
     */
    private static String ringKey(JSONObject alarm) {
        String run = alarm.optString("runId");
        String id = run.isEmpty() ? alarm.optString("id") : run;
        boolean ownTime = !run.isEmpty() || alarm.optBoolean("oneTime");
        return alarm.optString("day") + "|" + id
                + (ownTime ? "|" + alarm.optLong("startAt") : "");
    }

    /**
     * Whether {@code alarm} rang already, or its commitment is on its way or done today without
     * it: the usual gym alarm stays quiet once the gym list is open.
     */
    private static boolean hasRung(Context context, JSONObject alarm, CommitmentRun run) {
        if (rang(context).contains(ringKey(alarm))) return true;
        if (run == null || run.isTest() || !alarm.optString("runId").isEmpty()
                || !run.day.equals(alarm.optString("day"))
                || !run.commitmentId().equals(alarm.optString("id"))) {
            return false;
        }
        // Just once: only its own ring at this time counts, not one before it was moved.
        if (alarm.optBoolean("oneTime") && !run.byHand()) return false;
        return !run.byHand() || run.phase == CommitmentRun.Phase.STARTED || run.went();
    }

    private static java.util.Set<String> rang(Context context) {
        return prefs(context).getStringSet(RANG, new java.util.HashSet<>());
    }

    /** Remembers {@code alarm}, and drops the days before it. */
    private static void markRung(Context context, JSONObject alarm) {
        java.util.Set<String> kept = new java.util.HashSet<>();
        for (String key : rang(context)) {
            if (key.compareTo(alarm.optString("day")) >= 0) kept.add(key);
        }
        kept.add(ringKey(alarm));
        prefs(context).edit().putStringSet(RANG, kept).apply();
    }

    /**
     * Settings' Test alarm: rings {@code alarm} (the app's testAlarmFor, marked test) in
     * {@code delayMs}, through the snooze timer, so the alarm, the checklist and the float all run
     * as they would. Replaces any run in progress.
     */
    static void test(Context context, JSONObject alarm, long delayMs) {
        CommitmentRun run = CommitmentRun.fresh(UUID.randomUUID().toString(),
                alarm.optString("day"), alarm);
        long at = System.currentTimeMillis() + delayMs;
        run.phase = CommitmentRun.Phase.SNOOZED;
        run.nextAt = at;
        RingService.stop(context, RingService.Kind.COMMITMENT);
        CommitmentBanner.hide(context);
        ReadyFloat.hide(context);
        clearNotes(context);
        save(context, run);
        setRunTimer(context, at);
        log(context, "test: " + run.name() + " rings in " + (delayMs / 1000) + " s");
    }

    /** The snooze ran out, or a ring was cut off by a reboot: rings again. */
    static void timer(Context context) {
        CommitmentRun run = run(context);
        if (run == null) return;
        if (run.phase == CommitmentRun.Phase.SNOOZED && dropIfOff(context, run)) return;
        if (run.phase == CommitmentRun.Phase.SNOOZED || run.phase == CommitmentRun.Phase.RINGING) {
            startRinging(context, run);
        }
    }

    /**
     * A snoozed alarm for a commitment since taken off its day in My rhythm (Didi dropped
     * Monday's gym after it rang, 2026-12-21) doesn't ring again: the run goes. So does one set by
     * hand that was taken off, moved or started another way. True if it went.
     */
    private static boolean dropIfOff(Context context, CommitmentRun run) {
        if (run.isTest()) return false;
        JSONArray alarms = alarms(context);
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a != null && "commitment".equals(a.optString("kind"))
                    && ringKey(run.alarm).equals(ringKey(a))) {
                return false;
            }
        }
        prefs(context).edit().remove(RUN).apply();
        notifications(context).cancel(NOTE_ID);
        log(context, run.name() + " is off today: its snoozed alarm won't ring");
        return true;
    }

    /**
     * The commitment is over and its checklist was never finished: it ends, and leaves the screen,
     * the widget and the notifications. Checked by its timer, and wherever the checklist is read,
     * since Android may run the timer late.
     */
    static void closeIfOver(Context context) {
        CommitmentRun run = run(context);
        if (run == null || !run.endIfOver(System.currentTimeMillis())) return;
        save(context, run);
        LeaveSoon.hide(context);
        FallingBehind.hide(context);
        clearNotes(context);
        log(context, run.name() + " is over: its checklist closed by itself");
    }

    private static void startRinging(Context context, CommitmentRun run) {
        run.phase = CommitmentRun.Phase.RINGING;
        run.nextAt = 0;
        save(context, run);
        notifications(context).cancel(NOTE_ID);
        LeaveSoon.hide(context);
        log(context, "ringing " + run.name() + " (" + run.snoozedMinutes + " min snoozed)");
        RingService.start(context, RingService.Kind.COMMITMENT,
                run.snoozedMinutes / CommitmentText.SNOOZE_MINUTES);
    }

    /** "In 5 min", while it still leaves time for every task. */
    static void snooze(Context context) {
        CommitmentRun run = run(context);
        if (run == null || run.phase != CommitmentRun.Phase.RINGING) return;
        long now = System.currentTimeMillis();
        if (!run.canSnooze(now)) return;
        run.snoozedMinutes += CommitmentText.SNOOZE_MINUTES;
        run.phase = CommitmentRun.Phase.SNOOZED;
        run.nextAt = now + CommitmentText.SNOOZE_MINUTES * 60_000L;
        save(context, run);
        stopShowing(context);
        setRunTimer(context, run.nextAt);
        String again = "Rings again at " + WakeAlarms.clock(context, run.nextAt);
        showNote(context, run, run.countdown() ? again + " · "
                + CommitmentText.spareText(CommitmentText.spare(run,
                        CommitmentText.left(run, run.nextAt))) : again);
        log(context, "snoozed 5 min");
    }

    /** Start: the checklist opens in the app, which carries the run on. */
    static void start(Context context) {
        start(context, false);
    }

    /**
     * Starts the checklist. {@code inPlace} (Start on the banner, Didi 2026-12-20): it floats over
     * the app in use instead of opening Ankr, when Display over other apps allows; otherwise, and
     * from the full screen, the checklist opens in the app.
     */
    static void start(Context context, boolean inPlace) {
        open(context, inPlace, true);
    }

    /** "Not starting yet": the checklist opens as with Start, but waits for Start on it (ADR 0052). */
    static void notYet(Context context, boolean inPlace) {
        open(context, inPlace, false);
    }

    private static void open(Context context, boolean inPlace, boolean begins) {
        CommitmentRun run = run(context);
        if (run == null || run.phase == CommitmentRun.Phase.STARTED
                || run.phase == CommitmentRun.Phase.DONE) {
            return;
        }
        if (begins) run.start(System.currentTimeMillis());
        else run.open(System.currentTimeMillis());
        save(context, run);
        setOverTimer(context, run);
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am != null) am.cancel(runIntent(context));
        stopShowing(context);
        clearNotes(context);
        log(context, (begins ? "started " : "opened, not started: ") + run.name());
        if (run.onlyName()) {
            // Nothing to tick: it is on the day.
            android.widget.Toast.makeText(context, run.name() + " logged",
                    android.widget.Toast.LENGTH_SHORT).show();
            return;
        }
        if (inPlace && run.phase == CommitmentRun.Phase.STARTED
                && Settings.canDrawOverlays(context)) {
            ReadyFloat.show(context, run.id);
            return;
        }
        openReady(context, run.id);
    }

    /** Opens run {@code id}'s checklist in the app. */
    static void openReady(Context context, String id) {
        try {
            context.startActivity(AppLinks.open(context,
                    AppLinks.page(context, "/ready", "run", id)));
        } catch (RuntimeException e) {
            log(context, "checklist not opened: " + e);
        }
    }

    /** "I'm heading out" or "I'm ready", from {@link LeaveSoon}: either ends the list. */
    static void go(Context context) {
        CommitmentRun run = run(context);
        if (run != null) {
            readyAct(context, run.id, run.toBeReady() ? "ready" : "headOut", null, -1);
        }
        ReadyFloat.refresh(context);
    }

    /** The current step has gone on into the next one's time: one buzz, unless things moved on. */
    static void behind(Context context) {
        CommitmentRun run = run(context);
        if (run == null) return;
        long now = System.currentTimeMillis();
        long at = run.behindAt();
        if (at == 0 || now < at) {
            setOverTimer(context, run);
            return;
        }
        CommitmentRun.Behind words = run.behind(now);
        if (words == null) return;
        run.nudgedFor = run.current();
        // Only the phone needs to know: nothing the app or the server keeps has changed.
        keep(context, run);
        FallingBehind.show(context, run, words);
        log(context, "behind: " + words.title + ", " + words.text);
    }

    // --- The checklist (the app's screen and the floating card, ReadyFloat) -------------------------

    /** The checklist of run {@code runId} as the app draws it, or null if it isn't the current one. */
    static String readyRun(Context context, String runId) {
        closeIfOver(context);
        CommitmentRun run = run(context);
        if (run == null || !run.id.equals(runId)) return null;
        try {
            return run.snapshot().toString();
        } catch (JSONException e) {
            return null;
        }
    }

    /** The checklist running now as the app draws it, or null: none started, or it is over (ADR 0045). */
    static String readyNow(Context context) {
        closeIfOver(context);
        CommitmentRun run = run(context);
        return run == null || run.phase != CommitmentRun.Phase.STARTED ? null
                : readyRun(context, run.id);
    }

    /**
     * One step on the checklist: "start" (a waiting one begins, ADR 0052), "done" or "skip" (the current item), "pick" ({@code taskId}
     * becomes current), "undo" (done {@code taskId} is open and current again), "arrival" ("I'm
     * ready" becomes current), "leave" ("Head out" becomes current), "headOut" and "ready" (over),
     * "retime" (the time moves by {@code at} minutes, for this run), and "itemDone", "itemSkip" or "itemOpen" for {@code taskId}'s
     * small item at {@code at}, and "move" ({@code taskId} is dragged to place {@code at}).
     * "notToday" ends it at any point, and "reopen" takes that back, or "Head out" (ADR 0038, 0046).
     * "done" and "skip" may name the item they were meant for in {@code taskId}: if another is
     * current by now (the notification's "I'm heading out"), nothing happens.
     * Returns the checklist after it, or null if run {@code runId} isn't the current one.
     */
    static String readyAct(Context context, String runId, String action, String taskId, int at) {
        CommitmentRun run = run(context);
        if (run == null || !run.id.equals(runId)) return null;
        if (taskId != null && ("done".equals(action) || "skip".equals(action))
                && !taskId.equals(run.current())) {
            return readyRun(context, runId);
        }
        long now = System.currentTimeMillis();
        if (run.phase != CommitmentRun.Phase.STARTED && run.phase != CommitmentRun.Phase.DONE) {
            // Opened from Today or a link before Start was pressed: that counts as Start.
            if (!"notToday".equals(action)) run.start(now);
            stopShowing(context);
            clearNotes(context);
        }
        switch (action) {
            case "start":
                run.begin(now);
                break;
            case "done":
                run.done(now);
                break;
            case "skip":
                run.skip(now);
                break;
            case "pick":
                if (taskId != null) run.pick(taskId, now);
                break;
            case "arrival":
                run.pickArrival();
                break;
            case "leave":
                run.pickLeave();
                break;
            case "headOut":
                run.headOut(now);
                break;
            case "ready":
                run.ready(now);
                break;
            case "retime":
                run.retime(at, now);
                // Said for the time as it was.
                LeaveSoon.hide(context);
                break;
            case "undo":
                if (taskId != null) run.undo(taskId, now);
                break;
            case "itemDone":
                run.markItem(taskId, at, "done");
                break;
            case "itemSkip":
                run.markItem(taskId, at, "skipped");
                break;
            case "itemOpen":
                run.markItem(taskId, at, "open");
                break;
            case "notToday":
                run.notToday();
                break;
            case "reopen":
                run.reopen(now);
                break;
            case "move":
                run.move(taskId, at, now);
                break;
            default:
                return readyRun(context, runId);
        }
        changed(context, run);
        return readyRun(context, runId);
    }

    /**
     * When to eat changes on run {@code runId} (ADR 0047): {@code way} is "before", "bring" or "later", with
     * the step's name and minutes. Returns the checklist after it, or null if it isn't the current one.
     */
    static String readyEat(Context context, String runId, String way, String name, int minutes) {
        CommitmentRun run = run(context);
        if (run == null || !run.id.equals(runId)) return null;
        run.eat(way, name, minutes, System.currentTimeMillis());
        changed(context, run);
        return readyRun(context, runId);
    }

    /**
     * A step called {@code name} is added to run {@code runId}, for this run only (ADR 0048). Returns the
     * checklist after it, or null if it isn't the current one.
     */
    static String readyAdd(Context context, String runId, String name, int minutes) {
        CommitmentRun run = run(context);
        if (run == null || !run.id.equals(runId)) return null;
        run.add("added-" + UUID.randomUUID(), name, minutes, System.currentTimeMillis());
        changed(context, run);
        return readyRun(context, runId);
    }

    /**
     * Food was logged, eaten {@code minutesAgo}: the current run's eating step counts it, also while its
     * alarm still rings. Returns the checklist if it changed and is started, else null.
     */
    static String readyAte(Context context, int minutesAgo) {
        CommitmentRun run = run(context);
        if (run == null || !run.ate(minutesAgo, System.currentTimeMillis())) return null;
        if (run.phase != CommitmentRun.Phase.STARTED && run.phase != CommitmentRun.Phase.DONE) {
            save(context, run);
            return null;
        }
        changed(context, run);
        return readyRun(context, run.id);
    }

    /** After a step on the checklist: keeps it, and sets or stops what follows from it. */
    private static void changed(Context context, CommitmentRun run) {
        save(context, run);
        if (run.lastCall() == 0 || run.phase == CommitmentRun.Phase.DONE) LeaveSoon.hide(context);
        FallingBehind.hide(context);
        if (run.phase == CommitmentRun.Phase.DONE) {
            log(context, run.noGym ? "no " + run.name() + " today" : run.name() + ": list done");
            arm(context);
        } else {
            setOverTimer(context, run);
        }
    }

    /** Rang 10 minutes with no answer: snoozes itself if it can, else goes quiet. */
    static void timedOut(Context context) {
        CommitmentRun run = run(context);
        if (run == null || run.phase != CommitmentRun.Phase.RINGING) return;
        if (!run.alone() && run.canSnooze(System.currentTimeMillis())) {
            log(context, "no answer while ringing: snoozing");
            snooze(context);
            return;
        }
        run.phase = CommitmentRun.Phase.QUIET;
        save(context, run);
        setOverTimer(context, run);
        stopShowing(context);
        showNote(context, run, "Rang at " + WakeAlarms.clock(context, run.rangAt)
                + " · tap to start");
        log(context, "no answer while ringing: quiet");
    }

    private static void stopShowing(Context context) {
        RingService.stop(context, RingService.Kind.COMMITMENT);
        CommitmentBanner.hide(context);
    }

    /** The current alarm's run, or null. */
    static CommitmentRun run(Context context) {
        return CommitmentRun.parse(prefs(context).getString(RUN, null));
    }

    // --- Showing -------------------------------------------------------------------------------

    /** While ringing: the banner over the app in use, else the full screen. */
    static void present(Context context) {
        CommitmentRun run = run(context);
        if (run == null) return;
        if (NudgeAlarms.canTakeOverScreen(context)) {
            CommitmentBanner.show(context, run);
        } else if (Settings.canDrawOverlays(context)) {
            try {
                context.startActivity(screen(context));
            } catch (RuntimeException e) {
                log(context, "screen not opened: " + e);
            }
        }
    }

    /** The ringing notification, held by the service; full screen unless the banner shows. */
    static Notification ringing(Context context) {
        WakeAlarms.createChannels(context);
        CommitmentRun run = run(context);
        String name = run == null ? "Get ready" : run.name();
        long now = System.currentTimeMillis();
        // A notification-style commitment (ADR 0032) is a card in the bar: no banner, no full
        // screen.
        boolean card = run != null && AlarmStyle.asCard(run.alarm);
        boolean banner = !card && NudgeAlarms.canTakeOverScreen(context);
        Notification.Builder b = WakeAlarms.builder(context,
                        banner || card ? WakeAlarms.RING_SHOWN_CHANNEL : WakeAlarms.RING_CHANNEL)
                .setContentTitle("Time to get ready")
                .setCategory(Notification.CATEGORY_ALARM)
                .setOngoing(true)
                .setContentIntent(screenIntent(context));
        if (run != null) {
            int left = CommitmentText.left(run, now);
            int[] tasks = run.taskMinutes();
            String until = CommitmentText.bigNumber(run, left) + " min "
                    + CommitmentText.bigUnit(run, left);
            if (run.oneTime()) {
                b.setContentTitle(name + " at " + WakeAlarms.clock(context, run.startAt()));
            }
            if (run.onlyName()) b.setContentTitle(name);
            b.setContentText(run.alone() ? name + " · " + CommitmentText.sum(tasks) + " min of steps"
                    : run.onlyName() ? until
                    : until + " · " + CommitmentText.spareText(CommitmentText.spare(left, tasks)));
            if (run.canSnooze(now)) {
                b.addAction(action(context, "In 5 min", snoozeIntent(context)));
            }
        }
        b.addAction(action(context, "Start", startIntent(context)));
        if (run != null && !run.onlyName()) {
            b.addAction(action(context, NOT_YET, notYetIntent(context)));
        }
        if (!banner && !card) b.setFullScreenIntent(screenIntent(context), true);
        return b.build();
    }

    private static void showNote(Context context, CommitmentRun run, String text) {
        NudgeAlarms.createChannel(context);
        Notification.Builder b = WakeAlarms.builder(context, NudgeAlarms.QUIET_CHANNEL)
                .setContentTitle(run.name() + " at " + WakeAlarms.clock(context, run.startAt()))
                .setContentText(text)
                .setContentIntent(screenIntent(context))
                .setOngoing(true)
                .addAction(action(context, "Start", startIntent(context)));
        if (!run.onlyName()) b.addAction(action(context, NOT_YET, notYetIntent(context)));
        notifications(context).notify(NOTE_ID, b.build());
    }

    private static Notification.Action action(Context context, String label, PendingIntent pi) {
        return new Notification.Action.Builder(
                Icon.createWithResource(context, R.drawable.ic_nudge), label, pi).build();
    }

    private static void clearNotes(Context context) {
        notifications(context).cancel(NOTIFICATION_ID);
        notifications(context).cancel(NOTE_ID);
    }

    static Intent screen(Context context) {
        return new Intent(context, CommitmentActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_USER_ACTION);
    }

    static PendingIntent screenIntent(Context context) {
        return PendingIntent.getActivity(context, OPEN_SCREEN, screen(context),
                WakeAlarms.flags());
    }

    static PendingIntent snoozeIntent(Context context) {
        Intent intent = new Intent(context, CommitmentReceiver.class).setAction(ACTION_SNOOZE);
        return PendingIntent.getBroadcast(context, SNOOZE_BUTTON, intent, WakeAlarms.flags());
    }

    /**
     * The notification's Start: through the screen, since Android lets a notification open an
     * activity but not a receiver that opens one.
     */
    static PendingIntent startIntent(Context context) {
        Intent intent = screen(context).putExtra(EXTRA_START, true);
        return PendingIntent.getActivity(context, START_BUTTON, intent, WakeAlarms.flags());
    }

    private static PendingIntent notYetIntent(Context context) {
        Intent intent = screen(context).putExtra(EXTRA_NOT_YET, true);
        return PendingIntent.getActivity(context, NOT_YET_BUTTON, intent, WakeAlarms.flags());
    }

    // --- Alarms --------------------------------------------------------------------------------

    private static void setRunTimer(Context context, long at) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am == null) return;
        WakeAlarms.setClock(am, at, runIntent(context), screenIntent(context));
    }

    /**
     * Ends {@code run} when its commitment is over; a few minutes late is fine, so not exact. Before
     * that, says when it is almost time to leave or to be ready, and when the next step should be
     * starting, to the minute.
     */
    private static void setOverTimer(Context context, CommitmentRun run) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am == null) return;
        am.cancel(overIntent(context));
        am.cancel(leaveIntent(context));
        am.cancel(behindIntent(context));
        if (run == null || (run.phase != CommitmentRun.Phase.STARTED
                && run.phase != CommitmentRun.Phase.QUIET)) {
            return;
        }
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, run.endAt(), overIntent(context));
        long soon = run.lastCall() - LEAVE_SOON_MINUTES * 60_000L;
        if (soon > System.currentTimeMillis()) {
            WakeAlarms.setClock(am, soon, leaveIntent(context), screenIntent(context));
        }
        long behind = run.behindAt();
        if (behind > System.currentTimeMillis()) setExact(am, behind, behindIntent(context));
    }

    /** To the minute, without the clock icon an alarm puts in the status bar. */
    private static void setExact(AlarmManager am, long at, PendingIntent operation) {
        try {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation);
        } catch (SecurityException e) {
            // Exact alarms not allowed (Android 12 without the permission): a little late.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation);
        }
    }

    private static PendingIntent behindIntent(Context context) {
        Intent intent = new Intent(context, CommitmentReceiver.class).setAction(ACTION_BEHIND);
        return PendingIntent.getBroadcast(context, BEHIND_ALARM, intent, WakeAlarms.flags());
    }

    private static PendingIntent leaveIntent(Context context) {
        Intent intent = new Intent(context, CommitmentReceiver.class).setAction(ACTION_LEAVE);
        return PendingIntent.getBroadcast(context, LEAVE_ALARM, intent, WakeAlarms.flags());
    }

    private static PendingIntent overIntent(Context context) {
        Intent intent = new Intent(context, CommitmentReceiver.class).setAction(ACTION_OVER);
        return PendingIntent.getBroadcast(context, OVER_ALARM, intent, WakeAlarms.flags());
    }

    private static PendingIntent runIntent(Context context) {
        Intent intent = new Intent(context, CommitmentReceiver.class).setAction(ACTION_TIMER);
        return PendingIntent.getBroadcast(context, RUN_ALARM, intent, WakeAlarms.flags());
    }

    private static PendingIntent plannedIntent(Context context, JSONObject alarm) {
        Intent intent = new Intent(context, CommitmentReceiver.class).setAction(ACTION_RING);
        if (alarm != null) {
            intent.putExtra(EXTRA_ID, alarm.optString("id"))
                    .putExtra(EXTRA_DAY, alarm.optString("day"))
                    .putExtra(EXTRA_AT, alarm.optLong("at"));
        }
        return PendingIntent.getBroadcast(context, PLANNED_ALARM, intent, WakeAlarms.flags());
    }

    /** The plan's next commitment alarm after now, other than the one already rung. */
    private static JSONObject nextPlanned(Context context, long now, CommitmentRun run) {
        JSONArray alarms = alarms(context);
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a == null || !"commitment".equals(a.optString("kind"))) continue;
            // Still to start: a ring time already past (set close to the start) rings at once.
            if (a.optLong("startAt", a.optLong("at")) <= now) continue;
            if (hasRung(context, a, run)) continue;
            return a;
        }
        return null;
    }

    private static JSONObject plannedAlarm(Context context, String id, String day, long at) {
        if (id == null || day == null) return null;
        JSONArray alarms = alarms(context);
        for (int i = 0; i < alarms.length(); i++) {
            JSONObject a = alarms.optJSONObject(i);
            if (a != null && "commitment".equals(a.optString("kind"))
                    && id.equals(a.optString("id")) && day.equals(a.optString("day"))
                    && a.optLong("at") == at) {
                return a;
            }
        }
        return null;
    }

    private static JSONArray alarms(Context context) {
        JSONObject plan = new RoutinePlanStore(context).plan();
        JSONArray alarms = plan == null ? null : plan.optJSONArray("alarms");
        return alarms != null ? alarms : new JSONArray();
    }

    // --- Keeping ------------------------------------------------------------------------------

    private static void save(Context context, CommitmentRun run) {
        try {
            // A test stays on the phone: the app's history only has real mornings.
            if (!run.isTest()) {
                run.updatedAt = RunOutbox.keep(context, run.id, run.day, run.updatedAt, run.body());
            }
        } catch (JSONException e) {
            throw new IllegalStateException(e);
        }
        keep(context, run);
        // The widget shows the checklist while it runs (WidgetReady.kt), and the rope after.
        AnkrWidget.refreshAll(context);
    }

    private static void keep(Context context, CommitmentRun run) {
        prefs(context).edit().putString(RUN, run.toJsonString()).apply();
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(FILE, Context.MODE_PRIVATE);
    }

    private static android.app.NotificationManager notifications(Context context) {
        return WakeAlarms.notifications(context);
    }

    static void log(Context context, String step) {
        new NudgeStore(context).saveLink("commitment: " + step);
    }
}
