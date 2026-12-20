package build.didi.ankr;

import android.app.Notification;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.media.AudioAttributes;
import android.media.MediaPlayer;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;

/**
 * The wake alarm ringing (ADR 0031): a foreground service, so it keeps ringing with the screen
 * off, the app closed or the full-screen screen turned off in Android's settings. It shows the
 * ringing notification (full screen over the lock screen), opens {@link WakeActivity} over other
 * apps when allowed, plays the phone's alarm sound on the alarm volume, starting quiet and louder
 * each ring, and vibrates. Stops on Snooze, the sun slid up, or {@link WakeAlarms#RING_MS}.
 */
public class WakeRingService extends Service {
    private static final String ACTION_START = "build.didi.ankr.WAKE_RING_START";
    private static final String ACTION_STOP = "build.didi.ankr.WAKE_RING_STOP";
    private static final String EXTRA_RING = "build.didi.ankr.WAKE_RING_NUMBER";
    private static final long RAMP_MS = 30_000;
    private static final long STEP_MS = 250;
    private static final long[] VIBRATION = {0, 800, 600, 800, 1200};

    private final Handler main = new Handler(Looper.getMainLooper());
    private MediaPlayer player;
    private Vibrator vibrator;
    private long started;
    private float startVolume;

    /** Rings; {@code ring} is how many times it has rung before (louder each time). */
    static void start(Context context, int ring) {
        Intent intent = new Intent(context, WakeRingService.class)
                .setAction(ACTION_START)
                .putExtra(EXTRA_RING, ring);
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent);
            } else {
                context.startService(intent);
            }
        } catch (RuntimeException e) {
            // Not allowed to start from here: the notification and screen still show.
            WakeAlarms.log(context, "ringing service not started: " + e);
            WakeAlarms.notifications(context).notify(WakeAlarms.NOTIFICATION_ID,
                    WakeAlarms.ringing(context, WakeAlarms.run(context)));
            if (WakeAlarms.canOpenScreen(context)) WakeAlarms.openScreen(context);
        }
    }

    static void stop(Context context) {
        context.stopService(new Intent(context, WakeRingService.class));
    }

    /** Where the sound starts, of the alarm volume: quiet first, louder each ring. */
    static float startVolume(int ring) {
        return Math.min(0.9f, 0.1f + 0.2f * Math.max(0, ring));
    }

    /** The volume {@code elapsed} ms in, from {@code start} up to full at {@link #RAMP_MS}. */
    static float volumeAt(float start, long elapsed) {
        float u = Math.max(0, Math.min(1, elapsed / (float) RAMP_MS));
        return start + (1 - start) * u * u;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null || !ACTION_START.equals(intent.getAction())) {
            stopSelf();
            return START_NOT_STICKY;
        }
        Notification notification = WakeAlarms.ringing(this, WakeAlarms.run(this));
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(WakeAlarms.NOTIFICATION_ID, notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED);
            } else {
                startForeground(WakeAlarms.NOTIFICATION_ID, notification);
            }
        } catch (RuntimeException e) {
            WakeAlarms.log(this, "ringing in the foreground refused: " + e);
            WakeAlarms.notifications(this).notify(WakeAlarms.NOTIFICATION_ID, notification);
        }
        if (WakeAlarms.canOpenScreen(this)) WakeAlarms.openScreen(this);
        main.removeCallbacksAndMessages(null);
        play(intent.getIntExtra(EXTRA_RING, 0));
        vibrate();
        main.postDelayed(() -> WakeAlarms.timedOut(this), WakeAlarms.RING_MS);
        return START_NOT_STICKY;
    }

    @Override
    public void onDestroy() {
        main.removeCallbacksAndMessages(null);
        quiet();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private void play(int ring) {
        quiet();
        try {
            MediaPlayer p = new MediaPlayer();
            p.setAudioAttributes(alarmAudio());
            p.setDataSource(this, sound());
            p.setLooping(true);
            startVolume = startVolume(ring);
            p.setVolume(startVolume, startVolume);
            p.prepare();
            p.start();
            player = p;
            started = System.currentTimeMillis();
            main.postDelayed(this::step, STEP_MS);
        } catch (Exception e) {
            // A missing or broken sound: log it; the alarm still vibrates and shows.
            WakeAlarms.log(this, "alarm sound failed: " + e);
            quiet();
        }
    }

    private void step() {
        if (player == null) return;
        float v = volumeAt(startVolume, System.currentTimeMillis() - started);
        try {
            player.setVolume(v, v);
        } catch (IllegalStateException e) {
            return;
        }
        if (v < 1) main.postDelayed(this::step, STEP_MS);
    }

    @SuppressWarnings("deprecation")
    private void vibrate() {
        vibrator = getSystemService(Vibrator.class);
        if (vibrator == null || !vibrator.hasVibrator()) return;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(VIBRATION, 0), alarmAudio());
        } else {
            vibrator.vibrate(VIBRATION, 0, alarmAudio());
        }
    }

    private void quiet() {
        if (player != null) {
            try {
                player.stop();
            } catch (IllegalStateException ignored) {
                // Never started.
            }
            player.release();
            player = null;
        }
        if (vibrator != null) vibrator.cancel();
    }

    private static AudioAttributes alarmAudio() {
        return new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
    }

    /** The phone's alarm sound, or its notification sound on a phone that has none. */
    private static Uri sound() {
        Uri sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM);
        return sound != null ? sound : RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION);
    }
}
