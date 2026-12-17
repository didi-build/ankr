package build.didi.ankr;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.widget.Toast;

/**
 * Ankr's entry point: the launcher icon, the Log food shortcut, links to ankr.didi.build, and taps
 * on a nudge. It shows the page full screen through {@link PageLink}, then closes.
 *
 * Replaces android-browser-helper's LauncherActivity: it also starts the nudge list fetches
 * ({@link NudgeFetch}, ADR 0025).
 */
public class LauncherActivity extends Activity {
    static final String ACTION_TEST_NUDGE = "build.didi.ankr.TEST_NUDGE";
    private static final int ASK_NOTIFICATIONS = 1;
    private static final long TEST_DELAY_MS = 10_000;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Intent intent = getIntent();
        // Opening Ankr (from its icon, a shortcut or a nudge) means the nudge was seen: clear it, and
        // the badge on the icon with it. Its alarms and any snooze stay.
        NudgeAlarms.notifications(this).cancel(NudgeAlarms.NOTIFICATION_ID);
        if (ACTION_TEST_NUDGE.equals(intent.getAction())) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE
                    && !NudgeAlarms.canShowFullScreen(this)) {
                // Android 14+: full-screen nudges are a per-app switch. Open it, then test again.
                Toast.makeText(this, "Turn on full screen for Ankr, then try Test nudge again.",
                        Toast.LENGTH_LONG).show();
                startActivity(new Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                        Uri.parse("package:" + getPackageName())));
                finish();
                return;
            }
            NudgeAlarms.ringTest(this, TEST_DELAY_MS);
            Toast.makeText(this, "Test nudge in 10 seconds. Lock the phone to see it full screen.",
                    Toast.LENGTH_LONG).show();
            finish();
            return;
        }
        if (askForNotifications()) return;
        open();
    }

    /** Asks once (Android 13+) to show notifications; nudges need it. True while the ask shows. */
    private boolean askForNotifications() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return false;
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                == PackageManager.PERMISSION_GRANTED) return false;
        NudgeStore store = new NudgeStore(this);
        if (store.askedNotifications()) return false;
        store.saveAskedNotifications();
        requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS}, ASK_NOTIFICATIONS);
        return true;
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        if (code == ASK_NOTIFICATIONS) open();
    }

    private void open() {
        Uri data = getIntent().getData();
        Uri uri = AppLinks.isSite(this, data)
                ? AppLinks.withVersion(this, data)
                : AppLinks.start(this);
        // Until a fetch with the app's key works, open the page through the server's connect step,
        // which lets the key read the signed-in person's nudges and redirects to the page
        // (ADR 0025). Then fetch now, and every 15 minutes from a minute on.
        NudgeStore store = new NudgeStore(this);
        if (!store.keyConfirmed()) {
            String next = uri.getEncodedPath()
                    + (uri.getEncodedQuery() == null ? "" : "?" + uri.getEncodedQuery());
            uri = new Uri.Builder()
                    .scheme("https")
                    .authority(getString(R.string.hostName))
                    .path("/api/nudges/connect")
                    .appendQueryParameter("key", store.key())
                    .appendQueryParameter("next", next)
                    .build();
            store.saveLink("opened Ankr through the connect step");
        }
        NudgeFetch.soon(this);
        NudgeFetch.schedule(this);
        PageLink.get(this).open(this, uri);
    }
}
