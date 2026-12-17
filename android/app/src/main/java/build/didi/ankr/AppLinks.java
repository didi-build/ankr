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
 * The pages the app opens, each with ?android=<versionCode> so the page knows it runs in the app,
 * and &perms= with what Android allows Ankr now (ADR 0027), so My rhythm can show its switches
 * truthfully.
 */
final class AppLinks {
    static final String VERSION_PARAM = "android";
    static final String PERMS_PARAM = "perms";
    /** Set on intents from a nudge, so opening the page also clears the nudge. */
    static final String EXTRA_FROM_NUDGE = "build.didi.ankr.FROM_NUDGE";

    private AppLinks() {}

    /**
     * The start page, https://ankr.didi.build/?android=<versionCode>&perms=... (app/build.gradle's
     * launchUrl, plus the permissions).
     */
    static Uri start(Context context) {
        return withPerms(context, launchUrl(context));
    }

    private static Uri launchUrl(Context context) {
        return Uri.parse(context.getString(R.string.launchUrl));
    }

    /**
     * {@code path} on the site, with the app's version and any extra query (key, value pairs).
     * The perms are added when it opens ({@link #withVersion}), so they're never stale.
     */
    static Uri page(Context context, String path, String... query) {
        Uri start = launchUrl(context);
        Uri.Builder b = start.buildUpon().path(path).clearQuery();
        for (int i = 0; i + 1 < query.length; i += 2) b.appendQueryParameter(query[i], query[i + 1]);
        return b.appendQueryParameter(VERSION_PARAM, start.getQueryParameter(VERSION_PARAM)).build();
    }

    private static Uri withPerms(Context context, Uri uri) {
        if (uri.getQueryParameter(PERMS_PARAM) != null) return uri;
        return uri.buildUpon().appendQueryParameter(PERMS_PARAM, perms(context)).build();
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

    /** True when {@code uri} is a page of the site (the only kind the app opens). */
    static boolean isSite(Context context, Uri uri) {
        return uri != null
                && "https".equals(uri.getScheme())
                && context.getString(R.string.hostName).equals(uri.getHost());
    }

    /** {@code uri} with the app's version and perms added, if it doesn't carry them. */
    static Uri withVersion(Context context, Uri uri) {
        if (uri.getQueryParameter(VERSION_PARAM) == null) {
            uri = uri.buildUpon()
                    .appendQueryParameter(VERSION_PARAM,
                            launchUrl(context).getQueryParameter(VERSION_PARAM))
                    .build();
        }
        return withPerms(context, uri);
    }

    /** An intent that opens {@code uri} in the app, from a nudge. */
    static Intent open(Context context, Uri uri) {
        return new Intent(Intent.ACTION_VIEW, uri)
                .setClass(context, LauncherActivity.class)
                .putExtra(EXTRA_FROM_NUDGE, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    }
}
