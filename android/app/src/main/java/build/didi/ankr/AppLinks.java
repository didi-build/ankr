package build.didi.ankr;

import android.content.Context;
import android.content.Intent;
import android.net.Uri;

/** The pages the app opens, each with ?android=<versionCode> so the page knows it runs in the app. */
final class AppLinks {
    static final String VERSION_PARAM = "android";
    /** Set on intents from a nudge, so opening the page also clears the nudge. */
    static final String EXTRA_FROM_NUDGE = "build.didi.ankr.FROM_NUDGE";

    private AppLinks() {}

    /** The start page, https://ankr.didi.build/?android=<versionCode> (app/build.gradle's launchUrl). */
    static Uri start(Context context) {
        return Uri.parse(context.getString(R.string.launchUrl));
    }

    /** {@code path} on the site, with the app's version and any extra query (key, value pairs). */
    static Uri page(Context context, String path, String... query) {
        Uri start = start(context);
        Uri.Builder b = start.buildUpon().path(path).clearQuery();
        for (int i = 0; i + 1 < query.length; i += 2) b.appendQueryParameter(query[i], query[i + 1]);
        return b.appendQueryParameter(VERSION_PARAM, start.getQueryParameter(VERSION_PARAM)).build();
    }

    /** True when {@code uri} is a page of the site (the only kind the app opens). */
    static boolean isSite(Context context, Uri uri) {
        return uri != null
                && "https".equals(uri.getScheme())
                && context.getString(R.string.hostName).equals(uri.getHost());
    }

    /** {@code uri} with the app's version added, if it doesn't carry one. */
    static Uri withVersion(Context context, Uri uri) {
        if (uri.getQueryParameter(VERSION_PARAM) != null) return uri;
        return uri.buildUpon()
                .appendQueryParameter(VERSION_PARAM, start(context).getQueryParameter(VERSION_PARAM))
                .build();
    }

    /** An intent that opens {@code uri} in the app, from a nudge. */
    static Intent open(Context context, Uri uri) {
        return new Intent(Intent.ACTION_VIEW, uri)
                .setClass(context, LauncherActivity.class)
                .putExtra(EXTRA_FROM_NUDGE, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    }
}
