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

    /** The big number: minutes until the start, or of steps left where there is no start. */
    static int bigNumber(CommitmentRun run, int minutesLeft) {
        return run.countdown() ? minutesLeft : sum(run.taskMinutes());
    }

    /** What follows it and "min": "until gym", "of steps left". */
    static String bigUnit(CommitmentRun run) {
        return run.countdown() ? "until " + WakeText.inLine(run.name()) : "of steps left";
    }

    /** "3 min ahead", "2 min behind", or "no rush" without a start. */
    static String pace(CommitmentRun run, int spare) {
        if (!run.countdown()) return "no rush";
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
