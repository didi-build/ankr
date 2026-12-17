package build.didi.ankr;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.util.Log;
import android.widget.Toast;

import androidx.browser.customtabs.CustomTabColorSchemeParams;
import androidx.browser.customtabs.CustomTabsCallback;
import androidx.browser.customtabs.CustomTabsClient;
import androidx.browser.customtabs.CustomTabsService;
import androidx.browser.customtabs.CustomTabsServiceConnection;
import androidx.browser.customtabs.CustomTabsSession;
import androidx.browser.trusted.ScreenOrientation;
import androidx.browser.trusted.TrustedWebActivityIntentBuilder;

import java.util.Arrays;

/**
 * Opens the site full screen (a Trusted Web Activity, ADR 0021) and keeps a postMessage channel to
 * the page, which hands over the nudge list (ADR 0022).
 *
 * The flow is Google's own sample, step for step
 * (https://github.com/GoogleChrome/android-browser-helper/tree/main/demos/twa-post-message):
 * 1. Bind Chrome once, then for EVERY launch warm it up and make a brand-new session, and show
 *    the page on that session straight away. Chrome ties a channel to one page load, and on some
 *    versions a session whose page reloaded never gets a working channel again
 *    (https://issues.chromium.org/issues/533785362), so a session is never reused.
 * 2. When the page has loaded (NAVIGATION_FINISHED), ask for a channel from the site's origin to
 *    the site. Chrome checks assetlinks.json's use_as_origin itself. Never before the page loads.
 * 3. When it is ready, say hello: the page gets a message event with a port, and posts each new
 *    list on that port (src/app/nudge-channel.ts). Lists arrive in onPostMessage.
 *
 * One per process: the session must outlive the launcher activity, which closes once the page is
 * shown. The page only hears from the app while Ankr is open in it.
 */
final class PageLink {
    private static final String TAG = "AnkrPageLink";
    static final Uri APP_ORIGIN = Uri.parse("android-app://build.didi.ankr");
    private static final String HELLO = "{\"type\":\"ankr.hello\",\"version\":1}";
    private static final int PAGE_COLOR = Color.parseColor("#F4F4F2");

    private static PageLink instance;

    static synchronized PageLink get(Context context) {
        if (instance == null) instance = new PageLink(context.getApplicationContext());
        return instance;
    }

    private final Context app;
    private final NudgeStore store;
    private final Uri siteOrigin;
    private CustomTabsClient client;
    private boolean binding;
    /** The current launch's session; callbacks from older sessions are ignored. */
    private CustomTabsSession session;
    private SessionCallback current;
    private boolean channelOpen;
    private Activity waitingActivity;
    private Uri waitingUri;

    private PageLink(Context app) {
        this.app = app;
        this.store = new NudgeStore(app);
        this.siteOrigin = Uri.parse("https://" + app.getString(R.string.hostName));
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

    /** Chrome if it is installed (it supports the channel), otherwise the default browser. */
    private String browser() {
        String chrome = CustomTabsClient.getPackageName(app, Arrays.asList(
                "com.android.chrome", "com.chrome.beta", "com.chrome.dev"), true);
        return chrome != null ? chrome : CustomTabsClient.getPackageName(app, null);
    }

    /** Makes a new session and shows the waiting page on it, as Google's sample does. */
    private void launchWaiting() {
        Activity from = waitingActivity;
        Uri uri = waitingUri;
        waitingActivity = null;
        waitingUri = null;
        if (from == null || client == null) return;
        client.warmup(0);
        SessionCallback callback = new SessionCallback();
        CustomTabsSession fresh = client.newSession(callback);
        if (fresh == null) {
            status("Chrome refused a session");
            from.finish();
            return;
        }
        session = fresh;
        current = callback;
        channelOpen = false;
        status("new session, showing the page");
        CustomTabColorSchemeParams colors = new CustomTabColorSchemeParams.Builder()
                .setToolbarColor(PAGE_COLOR)
                .setNavigationBarColor(PAGE_COLOR)
                .setNavigationBarDividerColor(PAGE_COLOR)
                .build();
        new TrustedWebActivityIntentBuilder(uri)
                .setDefaultColorSchemeParams(colors)
                .setScreenOrientation(ScreenOrientation.PORTRAIT)
                .build(fresh)
                .launchTrustedWebActivity(from);
        from.finish();
    }

    private final CustomTabsServiceConnection connection = new CustomTabsServiceConnection() {
        @Override
        public void onCustomTabsServiceConnected(ComponentName name, CustomTabsClient connected) {
            synchronized (PageLink.this) {
                binding = false;
                client = connected;
                status("connected to " + name.getPackageName() + " " + versionOf(name.getPackageName()));
                launchWaiting();
            }
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            synchronized (PageLink.this) {
                client = null;
                session = null;
                current = null;
                binding = false;
                channelOpen = false;
                status("closed (Chrome disconnected)");
            }
        }
    };

    /** The browser's version, for the step log (the channel's behaviour changed across Chrome versions). */
    private String versionOf(String packageName) {
        try {
            return app.getPackageManager().getPackageInfo(packageName, 0).versionName;
        } catch (Exception e) {
            return "(version unknown)";
        }
    }

    /** One per session, so a late event from an older launch's session changes nothing. */
    private final class SessionCallback extends CustomTabsCallback {
        private boolean stale() {
            return current != this;
        }

        @Override
        public void onRelationshipValidationResult(
                int relation, Uri requestedOrigin, boolean result, Bundle extras) {
            synchronized (PageLink.this) {
                if (stale()) return;
                status(result ? "Chrome's check passed" : "Chrome's check failed (use_as_origin)");
            }
        }

        @Override
        public void onNavigationEvent(int navigationEvent, Bundle extras) {
            if (navigationEvent != NAVIGATION_FINISHED) return;
            synchronized (PageLink.this) {
                if (stale()) return;
                status("page loaded");
                channelOpen = false;
                askForChannel();
            }
        }

        @Override
        public void onMessageChannelReady(Bundle extras) {
            synchronized (PageLink.this) {
                if (stale()) return;
                channelOpen = true;
                status("open");
                hello();
            }
        }

        @Override
        public void onPostMessage(String message, Bundle extras) {
            synchronized (PageLink.this) {
                if (stale()) return;
            }
            String refused = refusedOrigin(message);
            if (refused != null) {
                status("the page refused a port from '" + refused + "'");
                return;
            }
            if (message != null && message.contains("\"ankr.ack\"")) {
                status("the page got its port");
                return;
            }
            NudgeList list = NudgeList.parse(message);
            if (list == null) {
                status("a message that isn't a list");
                return;
            }
            status("list received");
            NudgeAlarms.replace(app, list);
        }
    }

    /** The origin the page saw, when it says it refused the port ({type: "ankr.refused"}). */
    private static String refusedOrigin(String message) {
        try {
            org.json.JSONObject o = new org.json.JSONObject(message);
            return "ankr.refused".equals(o.optString("type")) ? o.optString("origin") : null;
        } catch (org.json.JSONException e) {
            return null;
        }
    }

    /** Posts the hello that hands the page its port; the page answers with its list. */
    private void hello() {
        if (session == null || !channelOpen) return;
        int sent = session.postMessage(HELLO, null);
        status(sent == CustomTabsService.RESULT_SUCCESS ? "hello sent" : "hello failed (" + sent + ")");
    }

    /** Asks for a channel to the page that just loaded, posting as the site (use_as_origin). */
    private void askForChannel() {
        if (session == null) return;
        boolean asked = session.requestPostMessageChannel(siteOrigin, siteOrigin, new Bundle());
        if (asked) {
            status("asked as the site, waiting for Chrome");
            return;
        }
        asked = session.requestPostMessageChannel(APP_ORIGIN, siteOrigin, new Bundle());
        status(asked
                ? "asked as the app, waiting for Chrome"
                : "Chrome refused the channel (as the site and as the app)");
    }

    private void status(String status) {
        Log.i(TAG, "link: " + status);
        store.saveLink(status);
    }
}
