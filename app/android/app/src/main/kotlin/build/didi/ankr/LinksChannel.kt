// The app page a nudge opened (AppLinks.java: ankr://app/add, ankr://app/, ankr://app/?bed=<day>),
// kept until the Flutter side takes it (lib/links/app_links.dart). At launch Flutter asks once it
// has started; while the app runs, a new link tells Flutter "changed" and it takes it then.

package build.didi.ankr

import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class LinksChannel(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)
    private var waiting: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    /** Keeps [uri] if it is one of the app's own pages, and tells Flutter. */
    fun opened(uri: Uri?) {
        if (uri == null || !AppLinks.isPage(uri)) return
        waiting = uri.toString()
        channel.invokeMethod("changed", null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "take" -> {
                result.success(waiting)
                waiting = null
            }
            else -> result.notImplemented()
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/links"
    }
}
