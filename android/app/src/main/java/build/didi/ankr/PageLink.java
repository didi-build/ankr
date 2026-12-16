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
 * One per process: Chrome's session must outlive the launcher activity, which closes as soon as
 * the page is shown. The page only hears from the app while Ankr is open in it.
 *
 * The channel, following https://developer.chrome.com/docs/android/post-message-twa:
 * 1. Ask Chrome to check the site lets this app use an origin (assetlinks.json's use_as_origin).
 * 2. When a page has loaded, ask for a channel from android-app://build.didi.ankr to the site.
 * 3. When it is ready, say hello: the page gets a message event with a port, and posts each new
 *    list on that port (src/app/nudge-channel.ts). Lists arrive in onPostMessage.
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
    private CustomTabsSession session;
    private boolean binding;
    private boolean validated;
    private boolean channelAsked;
    private Activity waitingActivity;
    private Uri waitingUri;

    private PageLink(Context app) {
        this.app = app;
        this.store = new NudgeStore(app);
        this.siteOrigin = Uri.parse("https://" + app.getString(R.string.hostName));
    }

    /** Shows {@code uri} full screen, then closes {@code from}. */
    synchronized void open(Activity from, Uri uri) {
        if (session != null) {
            launch(from, uri);
            return;
        }
        waitingActivity = from;
        waitingUri = uri;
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

    private void launch(Activity from, Uri uri) {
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
        public void onCustomTabsServiceConnected(ComponentName name, CustomTabsClient client) {
            synchronized (PageLink.this) {
                binding = false;
                client.warmup(0);
                session = client.newSession(callback);
                Activity from = waitingActivity;
                Uri uri = waitingUri;
                waitingActivity = null;
                waitingUri = null;
                if (session == null) {
                    status("Chrome refused a session");
                    if (from != null) from.finish();
                    return;
                }
                validated = false;
                channelAsked = false;
                session.validateRelationship(
                        CustomTabsService.RELATION_USE_AS_ORIGIN, siteOrigin, null);
                if (from != null) launch(from, uri);
            }
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            synchronized (PageLink.this) {
                session = null;
                binding = false;
                status("closed (Chrome disconnected)");
            }
        }
    };

    private final CustomTabsCallback callback = new CustomTabsCallback() {
        @Override
        public void onRelationshipValidationResult(
                int relation, Uri requestedOrigin, boolean result, Bundle extras) {
            synchronized (PageLink.this) {
                validated = result;
                if (!result) status("refused (assetlinks.json has no use_as_origin for this app)");
                askForChannel();
            }
        }

        @Override
        public void onNavigationEvent(int navigationEvent, Bundle extras) {
            if (navigationEvent != NAVIGATION_FINISHED) return;
            synchronized (PageLink.this) {
                // A newly loaded page has no port yet: ask again.
                channelAsked = false;
                askForChannel();
            }
        }

        @Override
        public void onMessageChannelReady(Bundle extras) {
            synchronized (PageLink.this) {
                if (session == null) return;
                int sent = session.postMessage(HELLO, null);
                status(sent == CustomTabsService.RESULT_SUCCESS ? "open" : "open, hello failed");
            }
        }

        @Override
        public void onPostMessage(String message, Bundle extras) {
            NudgeList list = NudgeList.parse(message);
            if (list == null) {
                Log.w(TAG, "ignored a message that isn't a nudge list");
                return;
            }
            NudgeAlarms.replace(app, list);
        }
    };

    /** Asks for the channel once per page, after Chrome has checked the app may use its origin. */
    private void askForChannel() {
        if (session == null || !validated || channelAsked) return;
        channelAsked = session.requestPostMessageChannel(APP_ORIGIN, siteOrigin, new Bundle());
        if (!channelAsked) status("Chrome refused the channel");
    }

    private void status(String status) {
        Log.i(TAG, "link: " + status);
        store.saveLink(status);
    }
}
