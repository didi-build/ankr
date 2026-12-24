// The widget while a get-ready checklist runs (ADR 0031 decision 11; board screen 8, locked by
// Didi 2026-12-20): instead of the time since you ate, "GETTING READY · 22 min until gym ·
// 3 min ahead · Now: Pack my gym bag" with a done bar, and a tap opens the checklist. It goes
// back to the rope once you're there (or not going). Read from the checklist the phone keeps
// (CommitmentRun), so it is right with the app closed.

package build.didi.ankr

import android.content.Context

/** What the widget shows while getting ready. */
data class ReadyLook(
    val runId: String,
    /** "gym", as it reads mid-sentence. */
    val place: String,
    /** Minutes until the start, negative once late; of steps left where there is no start. */
    val minutesLeft: Int,
    /** Whether there is a start to count down to (ADR 0042). */
    val countdown: Boolean,
    /** "3 min ahead", "2 min behind", "no rush". */
    val pace: String,
    val behind: Boolean,
    /** "Pack my gym bag", "I'm at the gym". */
    val now: String,
    /** Done over all tasks, 0 to 1. */
    val progress: Float,
) {
    /** "22", or "+4" once late. */
    val number: String get() = if (minutesLeft >= 0) "$minutesLeft" else "+${-minutesLeft}"

    /** "min until gym", "min late for gym", "min of steps left". */
    val unit: String
        get() = when {
            !countdown -> "min of steps left"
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
            val startAt = run.startAt()
            val ms = startAt - now
            val left = if (ms >= 0) ((ms + 59_999) / 60_000).toInt() else -((-ms) / 60_000).toInt()
            val spare = CommitmentText.spare(maxOf(left, 0), run.taskMinutes())
            val current = run.current()
            val place = WakeText.inLine(run.name())
            val nowName = when (current) {
                null -> ""
                CommitmentRun.ARRIVAL -> "I'm at the $place"
                else -> run.tasks.firstOrNull { it.id == current }?.name ?: ""
            }
            val total = run.tasks.size
            return ReadyLook(
                runId = run.id,
                place = place,
                minutesLeft = CommitmentText.bigNumber(run, left),
                countdown = run.countdown(),
                pace = CommitmentText.pace(run, spare),
                behind = run.countdown() && spare < 0,
                now = nowName,
                progress = if (total == 0) 0f else run.doneCount().toFloat() / total,
            )
        }
    }
}
