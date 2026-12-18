// Small facts about the phone for the Flutter side (lib/device.dart). For now one: the phone's
// time zone as an IANA name ("America/Toronto"), which the day rules read every log in.

package build.didi.ankr

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class DeviceChannel(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "timeZone" -> result.success(TimeZone.getDefault().id)
            else -> result.notImplemented()
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/device"
    }
}
