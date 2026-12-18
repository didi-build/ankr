package build.didi.ankr;

import android.Manifest;
import android.app.AlarmManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;

/**
 * The app's own pages, as the nudges open them: {@code ankr://app/add} (Log food),
 * {@code ankr://app/} (Today) and {@code ankr://app/?bed=<day>} (Going to bed). MainActivity hands
 * the page to the Flutter side (ADR 0029). Before the port these were pages of the site, opened
 * through Chrome.
 */
final class AppLinks {
    static final String SCHEME = "ankr";
    static final String HOST = "app";
    /** Set on intents from a nudge, so opening the app also clears the nudge. */
    static final String EXTRA_FROM_NUDGE = "build.didi.ankr.FROM_NUDGE";

    private AppLinks() {}

    /** {@code path} in the app, with any extra query (key, value pairs). */
    static Uri page(Context context, String path, String... query) {
        Uri.Builder b = new Uri.Builder().scheme(SCHEME).authority(HOST).path(path);
        for (int i = 0; i + 1 < query.length; i += 2) b.appendQueryParameter(query[i], query[i + 1]);
        return b.build();
    }

    /** True for one of the app's own pages. */
    static boolean isPage(Uri uri) {
        return uri != null && SCHEME.equals(uri.getScheme()) && HOST.equals(uri.getHost());
    }

    /** An intent that opens {@code uri} in the app, from a nudge. */
    static Intent open(Context context, Uri uri) {
        return new Intent(Intent.ACTION_VIEW, uri)
                .setClass(context, MainActivity.class)
                .putExtra(EXTRA_FROM_NUDGE, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
    }

    /**
     * What Android allows Ankr now, comma-separated: notifications, overlay (the large banner),
     * fullscreen (the anchor screen), exact (nudges on time). Empty when none.
     */
    static String perms(Context context) {
        StringBuilder s = new StringBuilder();
        if (notificationsAllowed(context)) s.append("notifications,");
        if (Settings.canDrawOverlays(context)) s.append("overlay,");
        if (NudgeAlarms.canShowFullScreen(context)) s.append("fullscreen,");
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S
                || (am != null && am.canScheduleExactAlarms())) s.append("exact,");
        if (s.length() > 0) s.setLength(s.length() - 1);
        return s.toString();
    }

    /** Notifications allowed: the Android 13+ permission and Ankr's notification switch. */
    static boolean notificationsAllowed(Context context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                        != PackageManager.PERMISSION_GRANTED) {
            return false;
        }
        return NudgeAlarms.notifications(context).areNotificationsEnabled();
    }
}
