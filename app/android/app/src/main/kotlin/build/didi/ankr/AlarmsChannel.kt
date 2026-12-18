// The phone's nudge alarms, as the Flutter side plans them (lib/alarms/alarm_planner.dart,
// ADR 0029 decision 7). Dart works out the list from the data on the phone and hands it over
// whenever it changes; the Java alarm code (NudgeAlarms) keeps it and arms an exact alarm for each
// nudge, so they ring with the app closed and with no signal.
//
// Also what My rhythm and the Account sheet ask of the alarms (lib/alarms/phone_alarms.dart):
// what Android allows, its permission step, a test nudge, the Developer log and the app version.

package build.didi.ankr

import android.content.Context
import android.content.Intent
import android.os.Build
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
            "perms" -> result.success(AppLinks.perms(context))
            "ask" -> {
                val what = call.argument<String>("channel")
                if (what != "notifications" && what != "alarms") {
                    result.error("bad_args", "channel is notifications or alarms", null)
                    return
                }
                context.startActivity(
                    Intent(context, PermissionActivity::class.java)
                        .putExtra(PermissionActivity.EXTRA_ASK, what)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "testNudge" -> {
                NudgeAlarms.ringTest(context, TEST_DELAY_MS)
                NudgeStore(context).saveLink("test nudge set from the Account sheet")
                result.success(null)
            }
            "openDevLog" -> {
                context.startActivity(
                    Intent(context, DevLogActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "version" -> result.success(version())
            else -> result.notImplemented()
        }
    }

    /** "v1.0.0 (24)": the app's version name and code. */
    private fun version(): String? = try {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        "v${info.versionName} ($code)"
    } catch (e: Exception) {
        null
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/alarms"
        private const val TEST_DELAY_MS = 10_000L
    }
}
