// The routine alarm plan the app last handed over (lib/alarms/routine_plan.dart, ADR 0031): the
// wake alarm and commitment alarms for the next week, as JSON. Kept in its own preferences so the
// alarm code can arm from it with the app closed and after a reboot. The plan's alarms are armed
// by the wake and commitment alarm code (later steps of the build); until then it is only kept.

package build.didi.ankr

import android.content.Context
import org.json.JSONObject

class RoutinePlanStore(context: Context) {
    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Keeps [plan] if it is a routine plan; false (and nothing kept) otherwise. */
    fun save(plan: String): Boolean {
        val parsed = try {
            JSONObject(plan)
        } catch (e: Exception) {
            return false
        }
        if (parsed.optString("type") != TYPE) return false
        prefs.edit().putString(KEY_PLAN, plan).apply()
        return true
    }

    /** The plan kept, or null (never handed over, or cleared at sign-out). */
    fun plan(): JSONObject? = prefs.getString(KEY_PLAN, null)?.let {
        try {
            JSONObject(it)
        } catch (e: Exception) {
            null
        }
    }

    fun clear() {
        prefs.edit().remove(KEY_PLAN).apply()
    }

    companion object {
        private const val PREFS = "ankr_routines"
        private const val KEY_PLAN = "plan"
        const val TYPE = "ankr.routines"
    }
}
