package build.didi.ankr

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var credentials: CredentialsChannel? = null
    private var device: DeviceChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        credentials = CredentialsChannel(this, messenger)
        device = DeviceChannel(applicationContext, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        credentials?.close()
        credentials = null
        device?.close()
        device = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
