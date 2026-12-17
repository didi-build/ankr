package build.didi.ankr;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.graphics.Color;
import android.net.Uri;
import android.util.Log;
import android.widget.Toast;

import androidx.browser.customtabs.CustomTabColorSchemeParams;
import androidx.browser.customtabs.CustomTabsCallback;
import androidx.browser.customtabs.CustomTabsClient;
import androidx.browser.customtabs.CustomTabsServiceConnection;
import androidx.browser.customtabs.CustomTabsSession;
import androidx.browser.trusted.ScreenOrientation;
import androidx.browser.trusted.TrustedWebActivityIntentBuilder;

import java.util.Arrays;

/**
 * Opens the site full screen (a Trusted Web Activity, ADR 0021) on a new Chrome session for each
 * launch, then closes the launcher.
 *
 * The nudge list no longer comes from the page (ADR 0025 replaces ADR 0022's postMessage channel,
 * which never delivered on Didi's phone): {@link NudgeFetch} fetches it from the server with the
 * app's own key. Until that works, launches open the page through the server's connect step
 * ({@link LauncherActivity}), which registers the key.
 *
 * One per process: the session must outlive the launcher activity.
 */
final class PageLink {
    private static final String TAG = "AnkrPageLink";
    private static final int PAGE_COLOR = Color.parseColor("#F4F4F2");

    private static PageLink instance;

    static synchronized PageLink get(Context context) {
        if (instance == null) instance = new PageLink(context.getApplicationContext());
        return instance;
    }

    private final Context app;
    private CustomTabsClient client;
    private boolean binding;
    private Activity waitingActivity;
    private Uri waitingUri;

    private PageLink(Context app) {
        this.app = app;
    }

    /** Shows {@code uri} full screen on a new Chrome session, then closes {@code from}. */
    synchronized void open(Activity from, Uri uri) {
        waitingActivity = from;
        waitingUri = uri;
        if (client != null) {
            launchWaiting();
            return;
        }
        if (binding) return;
        String browser = browser();
        binding = browser != null
                && CustomTabsClient.bindCustomTabsService(app, browser, connection);
        if (!binding) {
            Toast.makeText(from, "Ankr needs Google Chrome to open.", Toast.LENGTH_LONG).show();
            Log.w(TAG, "no Custom Tabs browser");
            waitingActivity = null;
            from.finish();
        }
    }

    /** Chrome if it is installed, otherwise the default browser. */
    private String browser() {
        String chrome = CustomTabsClient.getPackageName(app, Arrays.asList(
                "com.android.chrome", "com.chrome.beta", "com.chrome.dev"), true);
        return chrome != null ? chrome : CustomTabsClient.getPackageName(app, null);
    }

    private void launchWaiting() {
        Activity from = waitingActivity;
        Uri uri = waitingUri;
        waitingActivity = null;
        waitingUri = null;
        if (from == null || client == null) return;
        client.warmup(0);
        CustomTabsSession session = client.newSession(new CustomTabsCallback());
        if (session == null) {
            Log.w(TAG, "Chrome refused a session");
            from.finish();
            return;
        }
        CustomTabColorSchemeParams colors = new CustomTabColorSchemeParams.Builder()
                .setToolbarColor(PAGE_COLOR)
                .setNavigationBarColor(PAGE_COLOR)
                .setNavigationBarDividerColor(PAGE_COLOR)
                .build();
        new TrustedWebActivityIntentBuilder(uri)
                .setDefaultColorSchemeParams(colors)
                .setScreenOrientation(ScreenOrientation.PORTRAIT)
                .build(session)
                .launchTrustedWebActivity(from);
        from.finish();
    }

    private final CustomTabsServiceConnection connection = new CustomTabsServiceConnection() {
        @Override
        public void onCustomTabsServiceConnected(ComponentName name, CustomTabsClient connected) {
            synchronized (PageLink.this) {
                binding = false;
                client = connected;
                launchWaiting();
            }
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            synchronized (PageLink.this) {
                client = null;
                binding = false;
            }
        }
    };
}
