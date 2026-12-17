package build.didi.ankr;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.widget.Toast;

/**
 * The links My rhythm opens in the app (ADR 0027, spec section 1, Permissions):
 *
 * - ankr://permission/notifications: Android's "Allow notifications?" pop-up. When Android no
 *   longer shows it (denied twice), Ankr's notification settings instead.
 * - ankr://permission/alarms: Android has no pop-up for these, so the settings pages in turn:
 *   Display over other apps (the large banner), then Full screen notifications (the anchor
 *   screen, Android 14+). Each is skipped when already on.
 * - ankr://test-nudge: a test nudge in 10 seconds.
 *
 * After a permission flow it reopens My rhythm with what Android now allows
 * ({@code /settings?android=<version>&perms=...}), and the page turns the switch on or leaves it
 * off. Asks nothing a person doesn't then confirm in Android, so any page may open it.
 */
public class PermissionActivity extends Activity {
    private static final int ASK_NOTIFICATIONS = 1;
    private static final long TEST_DELAY_MS = 10_000;

    /** Settings pages still to open for the alarms flow, in order. */
    private final java.util.ArrayDeque<String> pages = new java.util.ArrayDeque<>();
    /** True while one of Android's settings pages is open over this screen. */
    private boolean away;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Uri data = getIntent().getData();
        String host = data == null ? "" : String.valueOf(data.getHost());
        String what = data == null ? "" : String.valueOf(data.getLastPathSegment());
        NudgeStore store = new NudgeStore(this);
        if ("test-nudge".equals(host)) {
            NudgeAlarms.ringTest(this, TEST_DELAY_MS);
            store.saveLink("test nudge set from My rhythm");
            Toast.makeText(this, "Test nudge in 10 seconds", Toast.LENGTH_SHORT).show();
            finish();
            return;
        }
        if ("notifications".equals(what)) {
            store.saveLink("asking for notifications");
            askNotifications();
        } else if ("alarms".equals(what)) {
            store.saveLink("asking for alarms (over other apps, full screen)");
            if (!Settings.canDrawOverlays(this)) pages.add(Settings.ACTION_MANAGE_OVERLAY_PERMISSION);
            if (!NudgeAlarms.canShowFullScreen(this)) {
                pages.add(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT);
            }
            nextPage();
        } else {
            finish();
        }
    }

    private void askNotifications() {
        if (AppLinks.notificationsAllowed(this)) {
            backToSettings();
            return;
        }
        NudgeStore store = new NudgeStore(this);
        boolean canAsk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                && (!store.askedNotifications()
                        || shouldShowRequestPermissionRationale(
                                Manifest.permission.POST_NOTIFICATIONS));
        if (canAsk) {
            store.saveAskedNotifications();
            requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS},
                    ASK_NOTIFICATIONS);
            return;
        }
        // Android won't ask again (or notifications were turned off in its settings): open
        // Ankr's notification settings.
        pages.add(Settings.ACTION_APP_NOTIFICATION_SETTINGS);
        nextPage();
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        if (code != ASK_NOTIFICATIONS) return;
        boolean granted = results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED;
        new NudgeStore(this).saveLink("notifications " + (granted ? "allowed" : "not allowed"));
        backToSettings();
    }

    @Override
    protected void onResume() {
        super.onResume();
        // Back from a settings page: the next one, or back to My rhythm.
        if (away) {
            away = false;
            nextPage();
        }
    }

    /** Opens the next settings page, or goes back to My rhythm when there's none left. */
    private void nextPage() {
        while (!pages.isEmpty()) {
            String action = pages.poll();
            Intent page = new Intent(action);
            if (Settings.ACTION_APP_NOTIFICATION_SETTINGS.equals(action)) {
                page.putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName());
            } else {
                page.setData(Uri.parse("package:" + getPackageName()));
            }
            try {
                startActivity(page);
                away = true;
                return;
            } catch (ActivityNotFoundException e) {
                // No such page on this phone: try the next one.
            }
        }
        backToSettings();
    }

    /** Reopens My rhythm with what Android allows now, then goes away. */
    private void backToSettings() {
        new NudgeStore(this).saveLink("back to My rhythm (" + AppLinks.perms(this) + ")");
        startActivity(new Intent(Intent.ACTION_VIEW, AppLinks.page(this, "/settings"))
                .setClass(this, LauncherActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        finish();
    }
}
