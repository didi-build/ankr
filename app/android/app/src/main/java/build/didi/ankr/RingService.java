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

import org.json.JSONObject;

/**
 * The wake alarm or a commitment alarm ringing (ADR 0031): a foreground service, so it keeps
 * ringing with the screen off, the app closed or full-screen alerts turned off in Android's
 * settings. It shows the alarm's ringing notification and its screen ({@link WakeAlarms},
 * {@link CommitmentAlarms}), plays the phone's alarm sound on the alarm volume, starting quiet and
 * louder each ring, and vibrates. Stops when the alarm is answered, or after
 * {@link WakeAlarms#RING_MS} ({@link Kind#timedOut}). One alarm rings at a time; a new one takes
 * over.
 */
public class RingService extends Service {
    /** Which alarm rings: each brings its own notification, screen and what a timeout does. */
    enum Kind {
        WAKE, COMMITMENT;

        /** The alarm's own notification, which the service holds while it rings. */
        int notificationId() {
            return this == WAKE ? WakeAlarms.NOTIFICATION_ID : CommitmentAlarms.NOTIFICATION_ID;
        }

        Notification notification(Context context) {
            return this == WAKE ? WakeAlarms.ringing(context, WakeAlarms.run(context))
                    : CommitmentAlarms.ringing(context);
        }

        /** The planned alarm that rings now (style, vibrate), or null. */
        JSONObject alarm(Context context) {
            if (this == WAKE) {
                WakeRun run = WakeAlarms.run(context);
                return run == null ? null : run.alarm;
            }
            CommitmentRun run = CommitmentAlarms.run(context);
            return run == null ? null : run.alarm;
        }

        void present(Context context) {
            // A notification-style stop stays a card in the bar (ADR 0032).
            if (AlarmStyle.asCard(alarm(context))) return;
            if (this == WAKE) {
                if (WakeAlarms.canOpenScreen(context)) WakeAlarms.openScreen(context);
            } else {
                CommitmentAlarms.present(context);
            }
        }

        /** Its screen or banner can be seen now. */
        boolean shown(Context context) {
            return this == WAKE ? ScreenKeeper.visible(WakeActivity.class)
                    : CommitmentAlarms.shown(context);
        }

        void timedOut(Context context) {
            if (this == WAKE) {
                WakeAlarms.timedOut(context);
            } else {
                CommitmentAlarms.timedOut(context);
            }
        }

        void log(Context context, String step) {
            if (this == WAKE) {
                WakeAlarms.log(context, step);
            } else {
                CommitmentAlarms.log(context, step);
            }
        }
    }

    private static final String ACTION_START = "build.didi.ankr.RING_START";
    private static final String EXTRA_KIND = "build.didi.ankr.RING_KIND";
    private static final String EXTRA_RING = "build.didi.ankr.RING_NUMBER";
    private static final long RAMP_MS = 30_000;
    private static final long STEP_MS = 250;
    private static final long[] VIBRATION = {0, 800, 600, 800, 1200};

    private final Handler main = new Handler(Looper.getMainLooper());
    private MediaPlayer player;
    private Vibrator vibrator;
    private long started;
    private float startVolume;

    private Kind kind = Kind.WAKE;

    /** A notification-style stop (ADR 0032): the sound and the vibration once, at full volume. */
    private boolean once;

    /** Rings; {@code ring} is how many times it has rung before (louder each time). */
    static void start(Context context, Kind kind, int ring) {
        Intent intent = new Intent(context, RingService.class)
                .setAction(ACTION_START)
                .putExtra(EXTRA_KIND, kind.name())
                .putExtra(EXTRA_RING, ring);
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent);
            } else {
                context.startService(intent);
            }
        } catch (RuntimeException e) {
            // Not allowed to start from here: the notification and screen still show.
            kind.log(context, "ringing service not started: " + e);
            WakeAlarms.notifications(context).notify(kind.notificationId(),
                    kind.notification(context));
            kind.present(context);
        }
    }

    /** Stops the ringing, if {@code kind} is what rings. */
    static void stop(Context context, Kind kind) {
        if (ringing != null && ringing != kind) return;
        context.stopService(new Intent(context, RingService.class));
    }

    /** What rings now, or null. */
    private static Kind ringing;

    private static boolean sounding;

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
        try {
            kind = Kind.valueOf(intent.getStringExtra(EXTRA_KIND));
        } catch (RuntimeException e) {
            kind = Kind.WAKE;
        }
        ringing = kind;
        Notification notification = kind.notification(this);
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(kind.notificationId(), notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED);
            } else {
                startForeground(kind.notificationId(), notification);
            }
        } catch (RuntimeException e) {
            kind.log(this, "ringing in the foreground refused: " + e);
            WakeAlarms.notifications(this).notify(kind.notificationId(), notification);
        }
        kind.present(this);
        main.removeCallbacksAndMessages(null);
        JSONObject alarm = kind.alarm(this);
        once = AlarmStyle.asCard(alarm);
        play(intent.getIntExtra(EXTRA_RING, 0));
        if (AlarmStyle.vibrates(alarm)) vibrate();
        if (!once) ScreenKeeper.start(this, main, keeping(kind));
        Kind timing = kind;
        main.postDelayed(() -> timing.timedOut(this), WakeAlarms.RING_MS);
        return START_NOT_STICKY;
    }

    /** {@code kind}'s screen, as {@link ScreenKeeper} brings it back. */
    private ScreenKeeper.Ringing keeping(Kind kind) {
        return new ScreenKeeper.Ringing() {
            @Override
            public boolean shown() {
                return kind.shown(RingService.this);
            }

            @Override
            public void show() {
                // Again as it is now: locked, the full screen; in use without Display over other
                // apps, a pop-up to tap.
                WakeAlarms.notifications(RingService.this).notify(kind.notificationId(),
                        kind.notification(RingService.this));
                kind.present(RingService.this);
            }

            @Override
            public void log(String step) {
                kind.log(RingService.this, step);
            }
        };
    }

    /** How many alarm sounds it plays now: 1 or 0. */
    static int sounds() {
        return sounding ? 1 : 0;
    }

    @Override
    public void onDestroy() {
        ringing = null;
        main.removeCallbacksAndMessages(null);
        quiet();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private void play(int ring) {
        play(ring, AlarmSounds.uri(this, kind == Kind.WAKE ? AlarmSounds.WAKE
                : AlarmSounds.COMMITMENT));
    }

    /** Plays {@code sound}; a picked sound that won't play falls back to the phone's alarm. */
    private void play(int ring, Uri sound) {
        quiet();
        try {
            MediaPlayer p = new MediaPlayer();
            p.setAudioAttributes(alarmAudio());
            p.setDataSource(this, sound);
            p.setLooping(!once);
            startVolume = once ? 1f : startVolume(ring);
            p.setVolume(startVolume, startVolume);
            p.prepare();
            p.start();
            player = p;
            sounding = true;
            p.setOnCompletionListener(done -> sounding = false);
            started = System.currentTimeMillis();
            main.postDelayed(this::step, STEP_MS);
        } catch (Exception e) {
            // A missing or broken sound: log it; the alarm still vibrates and shows.
            kind.log(this, "alarm sound failed: " + e);
            quiet();
            if (!sound.equals(AlarmSounds.fallback())) play(ring, AlarmSounds.fallback());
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
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createWaveform(VIBRATION, once ? -1 : 0),
                        alarmAudio());
            } else {
                vibrator.vibrate(VIBRATION, once ? -1 : 0, alarmAudio());
            }
        } catch (RuntimeException e) {
            // Vibration refused: the alarm still rings and shows. Never crash the ringing.
            kind.log(this, "vibration refused: " + e);
            vibrator = null;
        }
    }

    private void quiet() {
        sounding = false;
        if (player != null) {
            try {
                player.stop();
            } catch (IllegalStateException ignored) {
                // Never started.
            }
            player.release();
            player = null;
        }
        if (vibrator != null) {
            try {
                vibrator.cancel();
            } catch (RuntimeException ignored) {
                // Refused: nothing was vibrating.
            }
        }
    }

    private static AudioAttributes alarmAudio() {
        return new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
    }

}
