package build.didi.ankr;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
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
 * 2. Ask for a channel from the site's origin (the one checked; Chrome refused
 *    android-app://build.didi.ankr on Didi's phone) to the site, while the app is in front
 *    (Chrome refuses an app in the background), and again after a page load if it isn't open.
 *    Chrome binds to the app's PostMessageService (AndroidManifest.xml) to carry the messages.
 * 3. When it is ready, say hello: the page gets a message event with a port, and posts each new
 *    list on that port (src/app/nudge-channel.ts). Lists arrive in onPostMessage.
 */
final class PageLink {
    private static final String TAG = "AnkrPageLink";
    static final Uri APP_ORIGIN = Uri.parse("android-app://build.didi.ankr");
    private static final String HELLO = "{\"type\":\"ankr.hello\",\"version\":1}";
    private static final int PAGE_COLOR = Color.parseColor("#F4F4F2");
    /** How long to wait for Chrome's check before showing the page anyway. */
    private static final long VALIDATION_WAIT_MS = 2000;

    private static PageLink instance;

    static synchronized PageLink get(Context context) {
        if (instance == null) instance = new PageLink(context.getApplicationContext());
        return instance;
    }

    private final Context app;
    private final NudgeStore store;
    private final Uri siteOrigin;
    private final Handler main = new Handler(Looper.getMainLooper());
    private CustomTabsSession session;
    private boolean binding;
    /** Chrome's answer to the use_as_origin check: null while it is checking. */
    private Boolean validated;
    private boolean channelOpen;
    /** Whether anything came back from the page on the current channel. */
    private boolean heard;
    /** How many times the channel was asked for again on this page (at most once). */
    private int reasked;
    private Activity waitingActivity;
    private Uri waitingUri;

    private PageLink(Context app) {
        this.app = app;
        this.store = new NudgeStore(app);
        this.siteOrigin = Uri.parse("https://" + app.getString(R.string.hostName));
    }

    /**
     * Shows {@code uri} full screen, then closes {@code from}.
     *
     * Chrome only opens a channel for an app that is in front, so the channel is asked for here,
     * while {@code from} is still showing, before the page covers it. The first time, that means
     * waiting for Chrome's use_as_origin check (at most {@link #VALIDATION_WAIT_MS}).
     */
    synchronized void open(Activity from, Uri uri) {
        waitingActivity = from;
        waitingUri = uri;
        if (session != null) {
            if (validated != null) launchWaiting();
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

    /** Asks for the channel (while the launcher is still in front), then shows the page. */
    private void launchWaiting() {
        Activity from = waitingActivity;
        Uri uri = waitingUri;
        waitingActivity = null;
        waitingUri = null;
        if (from == null || session == null) return;
        askForChannel("before the page opened");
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
                if (session == null) {
                    status("Chrome refused a session");
                    Activity from = waitingActivity;
                    waitingActivity = null;
                    if (from != null) from.finish();
                    return;
                }
                validated = null;
                channelOpen = false;
                status("connected to " + name.getPackageName());
                session.validateRelationship(
                        CustomTabsService.RELATION_USE_AS_ORIGIN, siteOrigin, null);
                main.postDelayed(() -> {
                    synchronized (PageLink.this) {
                        if (validated == null) {
                            status("Chrome's check took too long");
                            validated = false;
                            launchWaiting();
                        }
                    }
                }, VALIDATION_WAIT_MS);
            }
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            synchronized (PageLink.this) {
                session = null;
                binding = false;
                channelOpen = false;
                status("closed (Chrome disconnected)");
            }
        }
    };

    private final CustomTabsCallback callback = new CustomTabsCallback() {
        @Override
        public void onRelationshipValidationResult(
                int relation, Uri requestedOrigin, boolean result, Bundle extras) {
            synchronized (PageLink.this) {
                boolean first = validated == null;
                validated = result;
                status(result ? "Chrome's check passed" : "Chrome's check failed (use_as_origin)");
                if (first) launchWaiting();
            }
        }

        @Override
        public void onNavigationEvent(int navigationEvent, Bundle extras) {
            if (navigationEvent != NAVIGATION_FINISHED) return;
            synchronized (PageLink.this) {
                status("page loaded");
                heard = false;
                reasked = 0;
                // A second try once the page has loaded, in case the first one came too early.
                if (!channelOpen) {
                    askForChannel("after the page loaded");
                } else {
                    // The channel opened before Ankr's script was listening (Didi's v7 log: "open"
                    // came before "page loaded", and no list followed), so the first hello was
                    // lost. Say hello again to each loaded page, once now and once its script has
                    // had time to start; the page answers each with its last list, which changes
                    // nothing when it is the same.
                    hello("after the page loaded");
                    main.postDelayed(() -> {
                        synchronized (PageLink.this) {
                            hello("2 s after the page loaded");
                        }
                    }, 2000);
                    // Chrome may hand the page its port only with the channel's first message, which
                    // came before the page listened (Didi's v8 log: hellos sent, nothing back). If
                    // the page hasn't answered 4 s after loading, open a new channel: its first
                    // message reaches the loaded page.
                    main.postDelayed(() -> {
                        synchronized (PageLink.this) {
                            if (!heard && reasked == 0 && session != null) {
                                reasked++;
                                channelOpen = false;
                                askForChannel("again (no answer 4 s after the page loaded)");
                            }
                        }
                    }, 4000);
                }
            }
        }

        @Override
        public void onMessageChannelReady(Bundle extras) {
            synchronized (PageLink.this) {
                channelOpen = true;
                status("open");
                hello("when it opened");
            }
        }

        @Override
        public void onPostMessage(String message, Bundle extras) {
            synchronized (PageLink.this) {
                heard = true;
            }
            String refused = refusedOrigin(message);
            if (refused != null) {
                status("the page refused a port from '" + refused + "'");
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
    };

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
    private void hello(String when) {
        if (session == null || !channelOpen) return;
        int sent = session.postMessage(HELLO, null);
        status(sent == CustomTabsService.RESULT_SUCCESS
                ? "hello sent " + when
                : "hello failed " + when + " (" + sent + ")");
    }

    private void askForChannel(String when) {
        if (session == null) return;
        if (!Boolean.TRUE.equals(validated)) {
            status("skipped asking " + when + " (check not passed)");
            return;
        }
        // Post as the site, the origin Chrome just checked (use_as_origin). Chrome refused the app's
        // own origin on Didi's phone (2026-12-16), so that is only the fallback.
        boolean asked = session.requestPostMessageChannel(siteOrigin, siteOrigin, new Bundle());
        if (asked) {
            status("asked as the site " + when + ", waiting for Chrome");
            return;
        }
        asked = session.requestPostMessageChannel(APP_ORIGIN, siteOrigin, new Bundle());
        status(asked
                ? "asked as the app " + when + ", waiting for Chrome"
                : "Chrome refused the channel " + when + " (as the site and as the app)");
    }

    private void status(String status) {
        Log.i(TAG, "link: " + status);
        store.saveLink(status);
    }
}
