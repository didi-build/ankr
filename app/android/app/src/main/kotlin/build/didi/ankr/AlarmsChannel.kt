// The phone's nudge alarms, as the Flutter side plans them (lib/alarms/alarm_planner.dart,
// ADR 0029 decision 7). Dart works out the list from the data on the phone and hands it over
// whenever it changes; the Java alarm code (NudgeAlarms) keeps it and arms an exact alarm for each
// nudge, so they ring with the app closed and with no signal.

package build.didi.ankr

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class AlarmsChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setNudges" -> {
                val text = call.argument<String>("list")
                val list = text?.let { NudgeList.parse(it) }
                if (list == null) {
                    result.error("bad_list", "not a nudge list this app reads", null)
                    return
                }
                val changed = NudgeAlarms.replace(context, list)
                if (changed) {
                    NudgeStore(context).saveLink(
                        "app planned ${list.nudges.size} nudges" +
                            (list.nudges.firstOrNull()?.let { ", next ${it.id}" } ?: ""),
                    )
                }
                result.success(changed)
            }
            "clear" -> {
                NudgeAlarms.forget(context)
                NudgeStore(context).saveLink("signed out: nudges cleared")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/alarms"
    }
}
