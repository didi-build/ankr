package build.didi.ankr;

import android.content.Context;
import android.content.SharedPreferences;

import java.io.PrintWriter;
import java.io.StringWriter;

/**
 * Keeps the app's last crash, so the Test nudge can show it: the APK is sideloaded, so there is no
 * Play Console crash report, and Didi can't read logcat on the phone.
 */
final class CrashLog {
    private static final String FILE = "ankr.crash";
    private static final String LAST = "last";
    private static final int MAX_CHARS = 1500;

    private CrashLog() {}

    /** Records any crash, then lets Android handle it as before. */
    static void install(Context context) {
        Context app = context.getApplicationContext();
        Thread.UncaughtExceptionHandler previous = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((thread, error) -> {
            try {
                save(app, error);
            } catch (Throwable ignored) {
                // Never let the log hide the crash.
            }
            if (previous != null) previous.uncaughtException(thread, error);
        });
    }

    static void save(Context context, Throwable error) {
        StringWriter trace = new StringWriter();
        error.printStackTrace(new PrintWriter(trace));
        String time = new java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US)
                .format(new java.util.Date());
        String text = time + " " + trace;
        if (text.length() > MAX_CHARS) text = text.substring(0, MAX_CHARS);
        prefs(context).edit().putString(LAST, text).commit();
    }

    /** The last crash, or null. */
    static String last(Context context) {
        return prefs(context).getString(LAST, null);
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(FILE, Context.MODE_PRIVATE);
    }
}
