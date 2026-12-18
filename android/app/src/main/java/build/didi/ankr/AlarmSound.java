package build.didi.ankr;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.MediaPlayer;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;

/**
 * My rhythm's "Start quiet, then louder" (ADR 0028): the app plays the alarm itself, on the
 * alarm volume and looping, from {@link #START_VOLUME} up to full over {@link #RAMP_MS}. A
 * notification channel can only play its sound at one volume, so these nudges ring on a channel
 * without sound.
 *
 * Only used while Ankr shows a screen of its own (the large banner or the anchor screen), which
 * keeps the app running while it rings; otherwise the channel's own sound rings at full volume.
 * Stops on any answer (log, snooze, Not now, a swipe), when Ankr opens, or after
 * {@link NudgeAlarms#RING_MS}. One sound at a time.
 */
final class AlarmSound {
    /** Where the sound starts, of the alarm volume. */
    static final float START_VOLUME = 0.1f;
    /** How long it takes to reach the full alarm volume. */
    static final long RAMP_MS = 30_000;
    private static final long STEP_MS = 250;

    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static MediaPlayer player;
    private static PowerManager.WakeLock wake;
    private static long started;

    private AlarmSound() {}

    /** Starts the sound, quiet, replacing any. Safe from any thread. */
    static void start(Context context) {
        Context app = context.getApplicationContext();
        MAIN.post(() -> {
            stopNow();
            try {
                MediaPlayer p = new MediaPlayer();
                p.setAudioAttributes(new AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build());
                p.setDataSource(app, sound());
                p.setLooping(true);
                p.setVolume(START_VOLUME, START_VOLUME);
                p.prepare();
                p.start();
                player = p;
                started = System.currentTimeMillis();
                PowerManager power = app.getSystemService(PowerManager.class);
                if (power != null) {
                    wake = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ankr:alarm-sound");
                    wake.acquire(NudgeAlarms.RING_MS + 5_000);
                }
                MAIN.postDelayed(AlarmSound::step, STEP_MS);
                // Never longer than a nudge rings, even if the quiet timer is lost.
                MAIN.postDelayed(AlarmSound::stopNow, NudgeAlarms.RING_MS + 2_000);
            } catch (Exception e) {
                // A missing or broken sound file: log it; the nudge still vibrates and shows.
                stopNow();
                new NudgeStore(app).saveLink("alarm sound failed: " + e);
            }
        });
    }

    /** Stops the sound, if one plays. Safe from any thread. */
    static void stop() {
        MAIN.post(AlarmSound::stopNow);
    }

    /** The volume {@code elapsed} ms in: a gentle start that speeds up, full at RAMP_MS. */
    static float volumeAt(long elapsed) {
        float u = Math.max(0, Math.min(1, elapsed / (float) RAMP_MS));
        return START_VOLUME + (1 - START_VOLUME) * u * u;
    }

    private static void step() {
        if (player == null) return;
        float v = volumeAt(System.currentTimeMillis() - started);
        try {
            player.setVolume(v, v);
        } catch (IllegalStateException e) {
            stopNow();
            return;
        }
        if (v < 1) MAIN.postDelayed(AlarmSound::step, STEP_MS);
    }

    private static void stopNow() {
        MAIN.removeCallbacksAndMessages(null);
        if (player != null) {
            try {
                player.stop();
            } catch (IllegalStateException ignored) {
                // Never started.
            }
            player.release();
            player = null;
        }
        if (wake != null && wake.isHeld()) wake.release();
        wake = null;
    }

    /** The phone's alarm sound, or its notification sound on a phone that has none. */
    private static Uri sound() {
        Uri sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM);
        return sound != null ? sound : RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION);
    }
}
