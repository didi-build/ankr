package build.didi.ankr

import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var credentials: CredentialsChannel? = null
    private var device: DeviceChannel? = null
    private var alarms: AlarmsChannel? = null
    private var links: LinksChannel? = null
    private var widget: WidgetChannel? = null
    private var startup: StartupChannel? = null
    private var updates: UpdatesChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        createdAt = SystemClock.uptimeMillis()
        StartupChannel.begin(this)
        super.onCreate(savedInstanceState)
        StartupChannel.step(this, "engine attached")
        nudgeSeen(intent)
        StartupChannel.step(this, "nudge check done")
        // A relaunch after Android closed the app keeps its old intent: open its page only once.
        if (savedInstanceState == null) links?.opened(intent?.data)
    }

    /** Flutter drew its first frame (for the startup steps in the Developer log). */
    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        StartupChannel.frame(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        nudgeSeen(intent)
        links?.opened(intent.data)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        credentials = CredentialsChannel(this, messenger)
        device = DeviceChannel(applicationContext, messenger)
        alarms = AlarmsChannel(applicationContext, messenger)
        links = LinksChannel(messenger)
        widget = WidgetChannel(applicationContext, messenger)
        startup = StartupChannel(applicationContext, messenger)
        updates = UpdatesChannel(applicationContext, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        credentials?.close()
        credentials = null
        device?.close()
        device = null
        alarms?.close()
        alarms = null
        links?.close()
        links = null
        widget?.close()
        widget = null
        startup?.close()
        startup = null
        updates?.close()
        updates = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /**
     * Opening Ankr (from its icon or a nudge) means the nudge was seen: stop it ringing. A pinned
     * nudge stays until a log or snooze; Log food from a nudge clears it. Its alarms stay.
     */
    private fun nudgeSeen(intent: Intent?) {
        val target = intent?.data
        val logging = intent?.getBooleanExtra(AppLinks.EXTRA_FROM_NUDGE, false) == true &&
            target != null && AppLinks.isPage(target) && target.path == "/add"
        NudgeAlarms.seen(this, logging)
    }

    companion object {
        /** When the app's screen was last created (uptime ms), for the open time in the log. */
        @Volatile
        var createdAt = 0L
    }
}
