// Small things the Flutter side asks of the phone (lib/device.dart): the phone's time zone as an
// IANA name ("America/Toronto"), saving a file to Downloads (Export my data), and opening a web
// page in the phone's browser (Privacy).

package build.didi.ankr

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.TimeZone

class DeviceChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "timeZone" -> result.success(TimeZone.getDefault().id)
            // Where ankr.db lives, answered here on the main thread: sqflite's own answer comes
            // from its background queue, which is part of what got stuck on Didi's phone.
            "databasePath" -> result.success(context.getDatabasePath("ankr.db").path)
            "saveDownload" -> {
                val name = call.argument<String>("name")
                val mime = call.argument<String>("mime") ?: "application/octet-stream"
                val bytes = call.argument<ByteArray>("bytes")
                if (name == null || bytes == null) {
                    result.error("bad_args", "name and bytes are needed", null)
                    return
                }
                try {
                    result.success(saveDownload(name, mime, bytes))
                } catch (e: Exception) {
                    result.error("save_failed", e.message, null)
                }
            }
            "openUrl" -> {
                val url = call.argument<String>("url")
                if (url == null) {
                    result.error("bad_args", "url is needed", null)
                    return
                }
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
            else -> result.notImplemented()
        }
    }

    /**
     * Saves [bytes] as [name] in the phone's Downloads (Android 10+, no permission needed), or in
     * the app's own downloads folder on older phones. Answers where it went, in words.
     */
    private fun saveDownload(name: String, mime: String, bytes: ByteArray): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = context.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IOException("Downloads refused the file")
            try {
                val stream = resolver.openOutputStream(uri)
                    ?: throw IOException("Downloads gave no stream")
                stream.use { it.write(bytes) }
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
            return "Downloads"
        }
        val dir = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: context.filesDir
        File(dir, name).writeBytes(bytes)
        return dir.path
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val NAME = "build.didi.ankr/device"
    }
}
