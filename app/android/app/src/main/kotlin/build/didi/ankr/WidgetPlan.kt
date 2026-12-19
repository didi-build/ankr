// The widget's plan (lib/view/home_widget.dart, ADR 0030) and what it says at a given moment.
// The rules live in Dart; here a phase is only picked by time, and a gap phase's "2h 40m" is worked
// out from the clock the way the app writes durations (lib/view/format.dart, `duration`).

package build.didi.ankr

import org.json.JSONObject

/** What the widget shows now. [tile] is the 1×1's two lines. */
data class WidgetLook(
    val big: String,
    val tile: String,
    val sub: String,
    val accent: Boolean,
    /** Today's log times, for the 2×2's knots; empty: a bare rope. */
    val knots: List<Long>,
    /** Where the rope ends, at the anchor. */
    val ropeEnd: Long,
)

class WidgetPlan private constructor(
    private val logs: List<Long>,
    private val phases: List<Phase>,
) {
    private class Phase(
        val at: Long,
        val since: Long?,
        val big: String?,
        val tile: String?,
        val sub: String,
        val accent: Boolean,
        val ropeEnd: Long?,
        /** The day hasn't started: no knots on the rope. */
        val bare: Boolean,
    )

    /** The look at [now]: the last phase that has started (the first one if none has). */
    fun lookAt(now: Long): WidgetLook {
        val phase = phases.lastOrNull { it.at <= now } ?: phases.first()
        val since = phase.since
        val big = if (since != null) duration(now - since) else phase.big ?: ""
        val tile = if (since != null) big.replaceFirst(' ', '\n') else phase.tile ?: big
        val knots = if (phase.bare) emptyList() else logs
        return WidgetLook(
            big = big,
            tile = tile,
            sub = phase.sub,
            accent = phase.accent,
            knots = knots,
            ropeEnd = phase.ropeEnd ?: now,
        )
    }

    /** When the words next change on their own: the next phase, or null. */
    fun nextPhaseAfter(now: Long): Long? = phases.firstOrNull { it.at > now }?.at

    companion object {
        private const val VERSION = 1

        /** No plan yet (or signed out): the morning's words. */
        val EMPTY = WidgetPlan(
            emptyList(),
            listOf(Phase(0, null, "Breakfast", "Next:\nbreakfast", "is next", false, null, true)),
        )

        /** Null for anything that isn't a version-1 widget plan. */
        fun parse(text: String): WidgetPlan? = try {
            val json = JSONObject(text)
            if (json.optString("type") != "ankr.widget" || json.optInt("version") != VERSION) {
                null
            } else {
                val logsJson = json.getJSONArray("logs")
                val logs = (0 until logsJson.length()).map { logsJson.getLong(it) }
                val phasesJson = json.getJSONArray("phases")
                val phases = (0 until phasesJson.length()).map { i ->
                    val p = phasesJson.getJSONObject(i)
                    Phase(
                        at = p.getLong("at"),
                        since = if (p.has("since")) p.getLong("since") else null,
                        big = if (p.has("big")) p.getString("big") else null,
                        tile = if (p.has("tile")) p.getString("tile") else null,
                        sub = p.optString("sub"),
                        accent = p.optBoolean("accent", false),
                        ropeEnd = if (p.has("ropeEnd")) p.getLong("ropeEnd") else null,
                        bare = p.optBoolean("bare", false),
                    )
                }
                if (phases.isEmpty()) null else WidgetPlan(logs, phases)
            }
        } catch (e: org.json.JSONException) {
            null
        }

        /** "48 min", "2h", "2h 30m": the app's `duration`. */
        fun duration(ms: Long): String {
            val minutes = if (ms <= 0) 0 else ms / 60_000
            if (minutes < 60) return "$minutes min"
            val h = minutes / 60
            val m = minutes % 60
            return if (m == 0L) "${h}h" else "${h}h ${m}m"
        }
    }
}
