package build.didi.ankr;

import android.graphics.Color;

/**
 * A commitment alarm's numbers and words (ADR 0031; the rules are src/core/routines.ts): minutes
 * left, time to spare, each task's risk colour, and whether "In 5 min" is still offered.
 */
final class CommitmentText {
    static final int SNOOZE_MINUTES = 5;
    static final int FITS = 0;
    static final int WONT_FINISH = 1;
    static final int WONT_REACH = 2;
    /** Olive-gold: you'd start it but not finish it. */
    static final int GOLD = Color.parseColor("#B09C00");
    /** Red: you'd never reach it; also "N min short". */
    static final int RED = Color.parseColor("#A33B30");

    private CommitmentText() {}

    /** Whole minutes until {@code at}, rounded up, never below 0. */
    static int minutesLeft(long at, long now) {
        return (int) Math.max(0, (at - now + 59_999) / 60_000);
    }

    /** Whole minutes until {@code at}, rounded up; negative once past it. */
    static int minutesUntil(long at, long now) {
        return at >= now ? minutesLeft(at, now) : -(int) ((now - at) / 60_000);
    }

    /**
     * Minutes left on {@code run}'s countdown: until leaving, then until the start (ADR 0043).
     * Below 0 only with a trip or against a time, where being past it is said; the gym's stays at 0.
     */
    static int left(CommitmentRun run, long now) {
        return run.trip() || run.aimed() ? minutesUntil(run.target(), now)
                : minutesLeft(run.target(), now);
    }

    /**
     * Ahead or behind with {@code left} minutes to go: before leaving, what the open tasks leave;
     * on the way, how early you left, and never ahead once it started.
     */
    static int spare(CommitmentRun run, int left) {
        if (run.trip() && run.left()) {
            return Math.min(minutesUntil(run.leaveAt(), run.leftAt), left);
        }
        return spare(left, run.taskMinutes());
    }

    /** The big number: minutes to go, or of steps left where there is no start. */
    static int bigNumber(CommitmentRun run, int left) {
        return run.countdown() ? Math.abs(left) : sum(run.taskMinutes());
    }

    /** What follows it and "min": "until gym", "until you leave", "of steps left". */
    static String bigUnit(CommitmentRun run, int left) {
        if (!run.countdown()) return "of steps left";
        if (run.toLeave()) return left < 0 ? "past leaving" : "until you leave";
        if (run.aimed()) {
            return left < 0 ? "past the time"
                    : run.toBeReady() ? "left to get ready" : "until you're due";
        }
        if (left < 0) return "past the start";
        return run.oneTime() ? "until it starts" : "until " + run.inLine();
    }

    /** "Leave in 5 min", "Time to leave" or "3 min past leaving"; "5 min left" to be ready. */
    static String lastCall(CommitmentRun run, int left) {
        if (run.toBeReady()) return left > 0 ? left + " min left" : "Time to be ready";
        return left > 0 ? "Leave in " + left + " min"
                : left == 0 ? "Time to leave" : -left + " min past leaving";
    }

    /** "I'm at the gym", "I'm there" for something set just once, "I'm ready". */
    static String arrivalLabel(CommitmentRun run) {
        if (run.toBeReady()) return "I'm ready";
        return run.oneTime() || run.aimed() ? "I'm there" : "I'm at the " + run.inLine();
    }

    /** "3 min ahead", "2 min behind", or "no rush" without a start. */
    static String pace(CommitmentRun run, int spare) {
        if (!run.countdown()) return "no rush";
        if ((run.trip() || run.aimed()) && spare == 0) return "right on time";
        return spare >= 0 ? spare + " min ahead" : -spare + " min behind";
    }

    static int sum(int[] minutes) {
        int total = 0;
        for (int m : minutes) total += m;
        return total;
    }

    /** Spare (positive) or short (negative): minutes left less every task (paceMinutes). */
    static int spare(int minutesLeft, int[] tasks) {
        return minutesLeft - sum(tasks);
    }

    /** Each task, in order: fits, would start but not finish, or wouldn't be reached (taskRisks). */
    static int[] risks(int[] tasks, int minutesLeft) {
        int[] risks = new int[tasks.length];
        int start = 0;
        for (int i = 0; i < tasks.length; i++) {
            int end = start + tasks[i];
            risks[i] = end <= minutesLeft ? FITS : start < minutesLeft ? WONT_FINISH : WONT_REACH;
            start = end;
        }
        return risks;
    }

    /** "In 5 min" until it would make you run short (the build plan's default). */
    static boolean canSnooze(int minutesLeft, int[] tasks) {
        return spare(minutesLeft, tasks) >= SNOOZE_MINUTES;
    }

    /** "5 min to spare", "No time to spare" or "3 min short". */
    static String spareText(int spare) {
        if (spare > 0) return spare + " min to spare";
        if (spare == 0) return "No time to spare";
        return -spare + " min short";
    }
}
