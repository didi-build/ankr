// App updates for the Flutter side (lib/update/phone_updates.dart, ADR 0034): which build is
// installed, and Android's installer for a downloaded APK. Only a build whose manifest asks for
// REQUEST_INSTALL_PACKAGES (src/selfUpdate) updates itself; any other answers null to "installed".

package build.didi.ankr

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Hands Android's installer the downloaded APK. A class of its own, so no plugin's provider clashes. */
class UpdateFileProvider : FileProvider()

class UpdatesChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "installed" -> result.success(installed())
            "install" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("bad_args", "path is needed", null)
                    return
                }
                try {
                    install(File(path))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("install_failed", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun installed(): Map<String, Any>? {
        val info = context.packageManager
            .getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
        val updatesItself = info.requestedPermissions
            ?.contains(Manifest.permission.REQUEST_INSTALL_PACKAGES) == true
        if (!updatesItself) return null
        @Suppress("DEPRECATION")
        return mapOf(
            "build" to info.versionCode,
            "folder" to File(context.cacheDir, "updates").path,
        )
    }

    /** Android's installer runs in its own task, so it stays (with Open) while Ankr is replaced. */
    private fun install(apk: File) {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.updates", apk)
        context.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/updates"
    }
}
