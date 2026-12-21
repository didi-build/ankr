// Startup steps for the Developer log. Didi's phone got stuck on the plain Sea glass launch screen,
// with nothing in the log to say where. Each step of opening the app goes into Recent steps, from
// the screen's creation to the first Flutter frame, with the Flutter side's own steps in between
// (lib/startup_log.dart). If no frame has come after a few seconds, a watchdog thread writes what
// the main thread and the database thread are doing, so a hang names its own line.

package build.didi.ankr

import android.content.Context
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class StartupChannel(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "step" -> {
                step(context, "flutter: ${call.arguments}")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/startup"

        /** Uptime when this screen began opening; 0 before the first one. */
        @Volatile
        private var openedAt = 0L

        @Volatile
        private var firstFrame = false

        @Volatile
        private var lastStep = ""

        /** The screen is being created: start the clock and the watchdog. */
        fun begin(context: Context) {
            openedAt = SystemClock.uptimeMillis()
            firstFrame = false
            lastStep = ""
            step(context, "screen created")
            watch(context.applicationContext, openedAt)
        }

        /** Flutter drew its first frame on the screen. */
        fun frame(context: Context) {
            if (firstFrame) return
            firstFrame = true
            step(context, "first frame drawn")
        }

        fun step(context: Context, what: String) {
            lastStep = what
            val ms = if (openedAt == 0L) 0 else SystemClock.uptimeMillis() - openedAt
            NudgeStore(context).saveLink("startup: $what (+$ms ms)")
        }

        /** After 6 s and 20 s without a first frame, writes where startup stands. */
        private fun watch(context: Context, started: Long) {
            val thread = Thread({
                for (wait in longArrayOf(6_000, 14_000)) {
                    try {
                        Thread.sleep(wait)
                    } catch (e: InterruptedException) {
                        return@Thread
                    }
                    // A newer opening has its own watchdog.
                    if (openedAt != started || firstFrame) return@Thread
                    NudgeStore(context).saveLink(stuckReport())
                }
            }, "ankr-startup-watchdog")
            thread.isDaemon = true
            thread.start()
        }

        private fun stuckReport(): String {
            val ms = SystemClock.uptimeMillis() - openedAt
            val out = StringBuilder("startup: no frame after $ms ms, last step: $lastStep")
            out.append("\n  main thread: ").append(top(Looper.getMainLooper().thread))
            for ((thread, _) in Thread.getAllStackTraces()) {
                val name = thread.name
                if (name.startsWith("Sqflite") || name.contains("sqflite", ignoreCase = true)) {
                    out.append("\n  $name: ").append(top(thread))
                }
            }
            return out.toString()
        }

        /** The thread's state and its top frames, one line each. */
        private fun top(thread: Thread): String {
            val frames = thread.stackTrace.take(8)
            if (frames.isEmpty()) return thread.state.toString()
            return thread.state.toString() + frames.joinToString("") { "\n    at $it" }
        }
    }
}
