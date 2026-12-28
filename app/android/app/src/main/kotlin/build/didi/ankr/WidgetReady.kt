// The widget while a get-ready checklist runs (ADR 0031 decision 11; board screen 8, locked by
// Didi 2026-12-20; its water kept since ADR 0045): instead of the time since you ate, "22 min until
// gym · 3 min ahead · Pack my gym bag" with a done bar, over the water that logs food. It goes
// back to the rope once you're there (or not going). Read from the checklist the phone keeps
// (CommitmentRun), so it is right with the app closed.

package build.didi.ankr

import android.content.Context

/** What the widget shows while getting ready. */
data class ReadyLook(
    val runId: String,
    /** "gym", as it reads mid-sentence; "to leave" while there is a trip to leave for (ADR 0043). */
    val place: String,
    /** Minutes until leaving or the start, negative once late; of steps left where there is no start. */
    val minutesLeft: Int,
    /** Whether there is a start to count down to (ADR 0042). */
    val countdown: Boolean,
    /** "3 min ahead", "2 min behind", "no rush". */
    val pace: String,
    val behind: Boolean,
    /** "Pack my gym bag", "Head out". */
    val now: String,
    /** Done over all tasks, 0 to 1. */
    val progress: Float,
    /** Still to leave: the minutes are until then. */
    val leaving: Boolean = false,
    /** Against a time (ADR 0044), what the minutes are: "left to get ready", "until you're due". */
    val aim: String? = null,
    /** What to log now, when eating is the step: "breakfast" (ADR 0047). */
    val log: String? = null,
) {
    /** "22", or "+4" once late. */
    val number: String get() = if (minutesLeft >= 0) "$minutesLeft" else "+${-minutesLeft}"

    /** "min until gym", "min late for gym", "min of steps left". */
    val unit: String
        get() = when {
            !countdown -> "min of steps left"
            leaving -> if (minutesLeft >= 0) "min until you leave" else "min past leaving"
            aim != null -> "min $aim"
            minutesLeft >= 0 -> "min until $place"
            else -> "min late for $place"
        }

    companion object {
        /** The running checklist at [now], or null when none runs. */
        fun at(context: Context, now: Long): ReadyLook? {
            val run = CommitmentAlarms.run(context) ?: return null
            if (run.phase != CommitmentRun.Phase.STARTED) return null
            // Long past its end: a checklist left open doesn't hold the widget all day.
            val end = run.alarm.optLong("endAt")
            if (end > 0 && now > end) return null
            val left = CommitmentText.minutesUntil(run.target(), now)
            val pastCounts = run.trip() || run.aimed()
            val spare = CommitmentText.spare(run, if (pastCounts) left else maxOf(left, 0))
            val current = run.current()
            val nowName = when (current) {
                null -> ""
                CommitmentRun.ARRIVAL -> CommitmentText.READY
                CommitmentRun.LEAVE -> "Head out"
                else -> run.tasks.firstOrNull { it.id == current }?.title() ?: ""
            }
            val toLog = run.tasks.firstOrNull { it.id == current && it.toLog() }
            val total = run.total()
            return ReadyLook(
                runId = run.id,
                place = when {
                    run.toLeave() -> "to leave"
                    run.toBeReady() -> "to be ready"
                    run.aimed() -> "to be there"
                    else -> run.inLine()
                },
                minutesLeft = if (run.countdown()) left else CommitmentText.bigNumber(run, left),
                leaving = run.toLeave(),
                aim = if (run.aimed()) CommitmentText.bigUnit(run, left) else null,
                countdown = run.countdown(),
                pace = CommitmentText.pace(run, spare),
                behind = run.countdown() && spare < 0,
                now = nowName,
                log = toLog?.name?.removePrefix("Eat ")?.removePrefix("a "),
                progress = if (total == 0) 0f else run.doneCount().toFloat() / total,
            )
        }
    }
}
