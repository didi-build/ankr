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
    /** True once a settings page has been started for this flow. */
    private boolean away;
    /**
     * True once this screen has actually gone behind that page. The first onResume after
     * startActivity comes before the page covers us, so only a resume after a pause means the
     * person came back.
     */
    private boolean leftForPage;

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
            store.saveLink("asking for alarms (" + AppLinks.perms(this) + ")");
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
    protected void onPause() {
        super.onPause();
        if (away) leftForPage = true;
    }

    @Override
    protected void onResume() {
        super.onResume();
        // Back from a settings page: the next one, or back to My rhythm.
        if (away && leftForPage) {
            away = false;
            leftForPage = false;
            nextPage();
        }
    }

    /**
     * Opens the next settings page, or goes back to My rhythm when there's none left. Phones differ
     * (Samsung's One UI hides some per-app pages), so each page has fallbacks: the page for Ankr,
     * then the list it's in, then Ankr's notification settings or app info. A toast says what to
     * turn on.
     */
    private void nextPage() {
        NudgeStore store = new NudgeStore(this);
        while (!pages.isEmpty()) {
            String action = pages.poll();
            for (Intent page : candidates(action)) {
                try {
                    startActivity(page);
                    away = true;
                    leftForPage = false;
                    store.saveLink("opened " + describe(page));
                    String hint = hint(action);
                    if (hint != null) Toast.makeText(this, hint, Toast.LENGTH_LONG).show();
                    return;
                } catch (ActivityNotFoundException | SecurityException e) {
                    store.saveLink("no page for " + describe(page));
                }
            }
        }
        backToSettings();
    }

    /** The pages to try for {@code action}, best first. */
    private java.util.List<Intent> candidates(String action) {
        Uri pkg = Uri.parse("package:" + getPackageName());
        java.util.List<Intent> pages = new java.util.ArrayList<>();
        if (Settings.ACTION_APP_NOTIFICATION_SETTINGS.equals(action)) {
            pages.add(new Intent(action).putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName()));
        } else {
            pages.add(new Intent(action, pkg));
            pages.add(new Intent(action));
            if (Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT.equals(action)) {
                // Some phones keep the full-screen switch in the app's notification settings.
                pages.add(new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName()));
            }
        }
        pages.add(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg));
        return pages;
    }

    private static String hint(String action) {
        if (Settings.ACTION_MANAGE_OVERLAY_PERMISSION.equals(action)) {
            return "Turn on \"Display over other apps\" for Ankr, then come back.";
        }
        if (Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT.equals(action)) {
            return "Turn on \"Full screen notifications\" for Ankr, then come back.";
        }
        if (Settings.ACTION_APP_NOTIFICATION_SETTINGS.equals(action)) {
            return "Turn on notifications for Ankr, then come back.";
        }
        return null;
    }

    private static String describe(Intent page) {
        String action = String.valueOf(page.getAction());
        String name = action.substring(action.lastIndexOf('.') + 1).toLowerCase(java.util.Locale.ROOT);
        return name + (page.getData() != null ? " for Ankr" : "");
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
