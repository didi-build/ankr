package build.didi.ankr;

import android.app.Activity;
import android.app.Application;
import android.app.KeyguardManager;
import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.AudioPlaybackConfiguration;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;

import java.util.HashSet;
import java.util.Set;

/**
 * Brings a ringing alarm's screen back after another app's alarm covered it (ADR 0055). Android
 * shows one alarm screen at a time, and the phone's own clock can end up on top of Ankr's; once it
 * was dismissed, Ankr kept ringing with nothing on screen (Didi, 2027-01-01).
 *
 * While Ankr rings it looks once a second: another app's alarm sound is heard, then stays quiet for
 * {@link #SETTLE_CHECKS} checks, and if Ankr's screen isn't up by then it is shown again, once. It
 * never covers an alarm that still sounds, or a call. A screen left another way (Home) stays left.
 * An alarm that makes no sound can't be noticed; the ringing notification still opens the screen.
 */
final class ScreenKeeper {
    /** What rings: whether its screen or banner can be seen, and how to show it again. */
    interface Ringing {
        boolean shown();

        void show();

        void log(String step);
    }

    static final long CHECK_MS = 1_000;
    static final int SETTLE_CHECKS = 2;

    /** Ankr's activities that are visible now. */
    private static final Set<Class<?>> VISIBLE = new HashSet<>();

    private final Context context;
    private final Handler handler;
    private final Ringing ringing;
    private boolean otherHeard;
    private int quietChecks;

    private ScreenKeeper(Context context, Handler handler, Ringing ringing) {
        this.context = context;
        this.handler = handler;
        this.ringing = ringing;
    }

    /** Keeps {@code ringing}'s screen until {@code handler}'s callbacks are removed. */
    static void start(Context context, Handler handler, Ringing ringing) {
        // Android 8 and up say what other apps play.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        ScreenKeeper keeper = new ScreenKeeper(context, handler, ringing);
        handler.postDelayed(keeper::check, CHECK_MS);
    }

    private void check() {
        handler.postDelayed(this::check, CHECK_MS);
        AudioManager audio = context.getSystemService(AudioManager.class);
        if (audio == null) return;
        if (otherAlarmSounds(audio)) {
            if (!otherHeard) ringing.log("another app's alarm is sounding too");
            otherHeard = true;
            quietChecks = 0;
            return;
        }
        if (!otherHeard || audio.getMode() != AudioManager.MODE_NORMAL) return;
        if (++quietChecks < SETTLE_CHECKS) return;
        otherHeard = false;
        quietChecks = 0;
        boolean shown = ringing.shown();
        ringing.log("the other alarm stopped: " + (shown ? "screen still up" : "screen back"));
        if (!shown) ringing.show();
    }

    /** More alarm sounds play than Ankr's own. Android doesn't say whose each one is. */
    private static boolean otherAlarmSounds(AudioManager audio) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false;
        int alarms = 0;
        for (AudioPlaybackConfiguration playing : audio.getActivePlaybackConfigurations()) {
            if (playing.getAudioAttributes().getUsage() == AudioAttributes.USAGE_ALARM) alarms++;
        }
        return alarms > RingService.sounds() + AlarmSound.sounds();
    }

    /** Whether {@code screen} can be seen now. */
    static boolean visible(Class<? extends Activity> screen) {
        return VISIBLE.contains(screen);
    }

    /** Whether the phone is locked: a banner over other apps is then hidden. */
    static boolean locked(Context context) {
        KeyguardManager keyguard = context.getSystemService(KeyguardManager.class);
        return keyguard != null && keyguard.isKeyguardLocked();
    }

    /** Follows which of Ankr's screens are visible, from the app's start. */
    static void follow(Application app) {
        app.registerActivityLifecycleCallbacks(new Application.ActivityLifecycleCallbacks() {
            @Override
            public void onActivityStarted(Activity activity) {
                VISIBLE.add(activity.getClass());
            }

            @Override
            public void onActivityStopped(Activity activity) {
                VISIBLE.remove(activity.getClass());
            }

            @Override
            public void onActivityCreated(Activity activity, Bundle state) {}

            @Override
            public void onActivityResumed(Activity activity) {}

            @Override
            public void onActivityPaused(Activity activity) {}

            @Override
            public void onActivitySaveInstanceState(Activity activity, Bundle state) {}

            @Override
            public void onActivityDestroyed(Activity activity) {}
        });
    }
}
