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
 * Android's permission step for My rhythm (ADR 0027, spec section 1, Permissions), started by
 * AlarmsChannel.kt with {@link #EXTRA_ASK}:
 *
 * - notifications: Android's "Allow notifications?" pop-up. When Android no longer shows it
 *   (denied twice), Ankr's notification settings instead.
 * - overlay: the Display over other apps page (the alarm's large banner).
 * - fullscreen: the Full screen alerts page (the anchor screen when locked, Android 14+).
 *
 * Each ask opens one page only, so My rhythm can show a line and a button for each permission
 * (Didi found one button walking through several pages confusing). Skipped when already on.
 *
 * When the flow ends it closes, and My rhythm (lib/screens/settings/settings_page.dart) reads what
 * Android now allows as the app comes back, then turns the switch on or leaves it off.
 */
public class PermissionActivity extends Activity {
    /** What to ask for: "notifications", "overlay" or "fullscreen". */
    static final String EXTRA_ASK = "build.didi.ankr.ASK";
    private static final int ASK_NOTIFICATIONS = 1;

    /** Settings pages still to open, in order. */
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
        String what = String.valueOf(getIntent().getStringExtra(EXTRA_ASK));
        NudgeStore store = new NudgeStore(this);
        if ("notifications".equals(what)) {
            store.saveLink("asking for notifications");
            askNotifications();
        } else if ("overlay".equals(what) || "fullscreen".equals(what)) {
            store.saveLink("asking for " + what + " (" + AppLinks.perms(this) + ")");
            if ("overlay".equals(what) && !Settings.canDrawOverlays(this)) {
                pages.add(Settings.ACTION_MANAGE_OVERLAY_PERMISSION);
            }
            if ("fullscreen".equals(what) && !NudgeAlarms.canShowFullScreen(this)) {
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

    /**
     * What to turn on, in the words the settings page uses: Samsung calls the full-screen switch
     * "Full screen alerts", Pixel "Full screen notifications". Names the app as the phone shows it
     * (Ankr next for test builds).
     */
    private String hint(String action) {
        String app = String.valueOf(getApplicationInfo().loadLabel(getPackageManager()));
        if (Settings.ACTION_MANAGE_OVERLAY_PERMISSION.equals(action)) {
            return "Turn on \"Display over other apps\" for " + app + ", then come back.";
        }
        if (Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT.equals(action)) {
            return "Turn on \"Full screen alerts\" for " + app + ", then come back.";
        }
        if (Settings.ACTION_APP_NOTIFICATION_SETTINGS.equals(action)) {
            return "Turn on notifications for " + app + ", then come back.";
        }
        return null;
    }

    private static String describe(Intent page) {
        String action = String.valueOf(page.getAction());
        String name = action.substring(action.lastIndexOf('.') + 1).toLowerCase(java.util.Locale.ROOT);
        return name + (page.getData() != null ? " for Ankr" : "");
    }

    /** Goes away, back to My rhythm, which reads what Android allows now. */
    private void backToSettings() {
        new NudgeStore(this).saveLink("back to My rhythm (" + AppLinks.perms(this) + ")");
        finish();
    }
}
