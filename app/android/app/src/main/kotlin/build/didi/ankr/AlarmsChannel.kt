// The phone's nudge alarms, as the Flutter side plans them (lib/alarms/alarm_planner.dart,
// ADR 0029 decision 7). Dart works out the list from the data on the phone and hands it over
// whenever it changes; the Java alarm code (NudgeAlarms) keeps it and arms an exact alarm for each
// nudge, so they ring with the app closed and with no signal.
//
// Also what My rhythm and the Account sheet ask of the alarms (lib/alarms/phone_alarms.dart):
// what Android allows, its permission step, a test nudge, the Developer log and the app version.
//
// And the routine alarm plan (lib/alarms/routine_planner.dart, ADR 0031), kept in
// RoutinePlanStore.

package build.didi.ankr

import android.content.Context
import android.content.Intent
import android.os.Process
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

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
            "setRoutines" -> {
                // The wake alarm and commitment alarms for the week (ADR 0031).
                val plan = call.argument<String>("plan")
                if (plan == null || !RoutinePlanStore(context).save(plan)) {
                    result.error("bad_plan", "not a routine plan this app reads", null)
                    return
                }
                WakeAlarms.arm(context)
                CommitmentAlarms.arm(context)
                result.success(null)
            }
            "clearRoutines" -> {
                RoutinePlanStore(context).clear()
                WakeAlarms.forget(context)
                CommitmentAlarms.forget(context)
                RunOutbox.forget(context)
                result.success(null)
            }
            // Mornings the alarm code kept for the app to send: a JSON array of
            // {id, day, updatedAt, body}, then the ones it has taken ({id, updatedAt}).
            "takeRuns" -> result.success(RunOutbox.pendingRuns(context))
            // The get-ready checklist the app draws, and its steps (CommitmentAlarms).
            "readyRun" -> result.success(
                call.argument<String>("run")?.let { CommitmentAlarms.readyRun(context, it) }
            )
            // The checklist running now, whichever it is, for the header over the app (ADR 0045).
            "readyNow" -> result.success(CommitmentAlarms.readyNow(context))
            "readyAct" -> {
                val run = call.argument<String>("run")
                val action = call.argument<String>("action")
                if (run == null || action == null) {
                    result.error("bad_args", "run and action are needed", null)
                    return
                }
                result.success(
                    CommitmentAlarms.readyAct(
                        context,
                        run,
                        action,
                        call.argument<String>("task"),
                        call.argument<Int>("at") ?: -1,
                    )
                )
            }
            // When to eat, on a running list, and a log that counts for it (ADR 0047).
            "readyEat" -> {
                val run = call.argument<String>("run")
                val way = call.argument<String>("way")
                val name = call.argument<String>("name")
                val minutes = call.argument<Int>("minutes")
                if (run == null || way == null || name == null || minutes == null) {
                    result.error("bad_args", "run, way, name and minutes are needed", null)
                    return
                }
                result.success(CommitmentAlarms.readyEat(context, run, way, name, minutes))
            }
            // A step added while the list runs (ADR 0048).
            "readyAdd" -> {
                val run = call.argument<String>("run")
                val name = call.argument<String>("name")
                val minutes = call.argument<Int>("minutes")
                if (run == null || name == null || minutes == null) {
                    result.error("bad_args", "run, name and minutes are needed", null)
                    return
                }
                result.success(CommitmentAlarms.readyAdd(context, run, name, minutes))
            }
            "readyAte" -> result.success(
                CommitmentAlarms.readyAte(context, call.argument<Int>("minutesAgo") ?: 0)
            )
            // A list started by hand, with no alarm (ADR 0042).
            "readyBegin" -> {
                val alarm = call.argument<String>("alarm")
                if (alarm == null) {
                    result.error("bad_args", "alarm is needed", null)
                    return
                }
                result.success(CommitmentAlarms.begin(context, org.json.JSONObject(alarm)))
            }
            // The checklist floats over other apps while the app is in the background (ReadyFloat).
            "readyFloat" -> {
                call.argument<String>("run")?.let { ReadyFloat.show(context, it) }
                result.success(null)
            }
            "readyHide" -> {
                ReadyFloat.hide(context)
                result.success(null)
            }
            "doneRuns" -> {
                val taken = call.argument<String>("runs")
                if (taken != null) RunOutbox.drop(context, taken)
                result.success(null)
            }
            "perms" -> result.success(AppLinks.perms(context))
            "ask" -> {
                val what = call.argument<String>("permission")
                if (what !in setOf("notifications", "overlay", "fullscreen")) {
                    result.error("bad_args", "permission is notifications, overlay or fullscreen", null)
                    return
                }
                context.startActivity(
                    Intent(context, PermissionActivity::class.java)
                        .putExtra(PermissionActivity.EXTRA_ASK, what)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "testCommitment" -> {
                val alarm = call.argument<String>("alarm")
                if (alarm == null) {
                    result.error("bad_alarm", "no alarm to test", null)
                } else {
                    CommitmentAlarms.test(context, org.json.JSONObject(alarm), TEST_DELAY_MS)
                    result.success(null)
                }
            }
            "testNudge" -> {
                NudgeAlarms.ringTest(context, TEST_DELAY_MS)
                NudgeStore(context).saveLink("test nudge set from the Account sheet")
                result.success(null)
            }
            // Each alarm kind's sound name, for My rhythm's Sound rows (AlarmSounds).
            "sounds" -> result.success(
                AlarmSounds.KINDS.associateWith { AlarmSounds.title(context, it) },
            )
            "pickSound" -> {
                val kind = call.argument<String>("kind")
                if (kind == null || !AlarmSounds.known(kind)) {
                    result.error("bad_args", "kind is wake, commitment or food", null)
                } else {
                    SoundPickerActivity.open(context, kind)
                    result.success(null)
                }
            }
            "openDevLog" -> {
                context.startActivity(
                    Intent(context, DevLogActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "version" -> result.success(version())
            "opened" -> {
                // Once per process: from the app being opened to the first screen. An alarm or a
                // re-arm can start the process long before anyone opens the app, so the clock
                // starts at the later of the process start and the screen's creation.
                if (!openMeasured) {
                    openMeasured = true
                    val from = maxOf(Process.getStartUptimeMillis(), MainActivity.createdAt)
                    val ms = SystemClock.uptimeMillis() - from
                    NudgeStore(context).saveOpen("${clock()} opened in $ms ms")
                }
                result.success(null)
            }
            "frames" -> {
                val frames = call.argument<Int>("frames") ?: 0
                val slow = call.argument<Int>("slow") ?: 0
                val worst = call.argument<Int>("worstMs") ?: 0
                val share = if (frames == 0) 0.0 else slow * 100.0 / frames
                NudgeStore(context).saveFrames(
                    "${clock()} frames since open: $frames, over 16 ms: $slow " +
                        "(${String.format(Locale.US, "%.1f", share)}%), slowest $worst ms",
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun clock(): String = SimpleDateFormat("MMM d HH:mm:ss", Locale.US).format(Date())

    /** "v0.30.145": the version name, whose last part is the build number (ADR 0034). */
    private fun version(): String? = try {
        "v${context.packageManager.getPackageInfo(context.packageName, 0).versionName}"
    } catch (e: Exception) {
        null
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/alarms"
        private const val TEST_DELAY_MS = 10_000L

        /** True once this process's open time is noted. */
        private var openMeasured = false
    }
}
