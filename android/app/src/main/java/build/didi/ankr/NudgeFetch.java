package build.didi.ankr;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.SystemClock;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.TimeZone;

/**
 * Fetches the nudge list from the server (GET /api/nudges, ADR 0025) with the app's own key, and
 * arms it. Runs when Ankr opens, every 15 minutes while the phone is awake, and right before a nudge
 * rings, so a log made since the last fetch silences a nudge that no longer applies. With no
 * signal, the alarms already armed ring as planned.
 */
final class NudgeFetch {
    static final String ACTION_FETCH = "build.didi.ankr.FETCH";
    static final int OK = 200;
    static final int NOT_CONNECTED = 401;
    /** No answer: no signal, a timeout, or a broken reply. */
    static final int FAILED = -1;
    private static final long EVERY_MS = AlarmManager.INTERVAL_FIFTEEN_MINUTES;
    /** The first periodic fetch after Ankr opens, giving the page time to register a new key. */
    private static final long FIRST_AFTER_MS = 60_000;
    private static final int FETCH_ALARM = 9002;

    private NudgeFetch() {}

    /**
     * Fetches and arms the list (blocking: never on the main thread). Returns {@link #OK},
     * {@link #NOT_CONNECTED} (the page hasn't registered the key yet) or {@link #FAILED}.
     */
    static int now(Context context, int timeoutMs) {
        NudgeStore store = new NudgeStore(context);
        HttpURLConnection http = null;
        try {
            String tz = URLEncoder.encode(TimeZone.getDefault().getID(), "UTF-8");
            URL url = new URL("https://" + context.getString(R.string.hostName)
                    + "/api/nudges?tz=" + tz);
            http = (HttpURLConnection) url.openConnection();
            http.setConnectTimeout(timeoutMs);
            http.setReadTimeout(timeoutMs);
            http.setUseCaches(false);
            http.setRequestProperty("Authorization", "Bearer " + store.key());
            int status = http.getResponseCode();
            if (status == NOT_CONNECTED) {
                store.saveKeyConfirmed(false);
                store.saveLink("fetch: not connected yet (open Ankr while signed in)");
                return NOT_CONNECTED;
            }
            if (status != OK) {
                store.saveLink("fetch: server answered " + status);
                return FAILED;
            }
            NudgeList list = NudgeList.parse(read(http.getInputStream()));
            if (list == null) {
                store.saveLink("fetch: a reply that isn't a list");
                return FAILED;
            }
            store.saveKeyConfirmed(true);
            boolean changed = NudgeAlarms.replace(context, list);
            store.saveLink("fetched " + list.all().size() + " nudges"
                    + (changed ? ", alarms updated" : ", no change"));
            return OK;
        } catch (Exception e) {
            store.saveLink("fetch failed (" + e.getClass().getSimpleName() + "), alarms kept");
            return FAILED;
        } finally {
            if (http != null) http.disconnect();
        }
    }

    /** Fetches off the main thread from a receiver, then lets the receiver finish. */
    static void inBackground(BroadcastReceiver receiver, Context context, int timeoutMs,
            Runnable after) {
        BroadcastReceiver.PendingResult pending = receiver.goAsync();
        Context app = context.getApplicationContext();
        new Thread(() -> {
            try {
                now(app, timeoutMs);
                if (after != null) after.run();
            } finally {
                pending.finish();
            }
        }, "ankr-fetch").start();
    }

    /** Fetches once off the main thread, for Ankr opening. */
    static void soon(Context context) {
        Context app = context.getApplicationContext();
        new Thread(() -> now(app, 10_000), "ankr-fetch").start();
    }

    /** Fetches every 15 minutes while the phone is awake (inexact, so it costs little battery). */
    static void schedule(Context context) {
        AlarmManager am = context.getSystemService(AlarmManager.class);
        if (am == null) return;
        PendingIntent fetch = PendingIntent.getBroadcast(context, FETCH_ALARM,
                new Intent(ACTION_FETCH).setClass(context, NudgeReceiver.class),
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        am.setInexactRepeating(AlarmManager.ELAPSED_REALTIME,
                SystemClock.elapsedRealtime() + FIRST_AFTER_MS, EVERY_MS, fetch);
    }

    private static String read(InputStream in) throws java.io.IOException {
        try (InputStream body = in) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buffer = new byte[8192];
            int n;
            while ((n = body.read(buffer)) != -1) {
                out.write(buffer, 0, n);
                if (out.size() > 256 * 1024) throw new java.io.IOException("too long");
            }
            return out.toString("UTF-8");
        }
    }
}
