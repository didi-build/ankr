// The home screen widget's plan, as the Flutter side builds it (lib/home_widget/widget_planner.dart,
// ADR 0030). Dart hands over a new plan whenever today changes; the widget keeps it and redraws
// from it with the app closed. Signing out clears it.

package build.didi.ankr

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class WidgetChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setPlan" -> {
                val text = call.argument<String>("plan")
                if (text == null || WidgetPlan.parse(text) == null) {
                    result.error("bad_plan", "not a widget plan this app reads", null)
                    return
                }
                AnkrWidget.savePlan(context, text)
                result.success(null)
            }
            "clear" -> {
                AnkrWidget.savePlan(context, null)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/widget"
    }
}
