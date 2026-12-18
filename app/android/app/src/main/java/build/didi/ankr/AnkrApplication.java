package build.didi.ankr;

/**
 * Starts before anything else in the app, including an alarm or a reboot with the app closed:
 * keeps a crash log (shown in the Developer log) and makes the Nudges notification channel, so a
 * nudge can ring before the app was ever opened after an update.
 */
public class AnkrApplication extends android.app.Application {
    @Override
    public void onCreate() {
        super.onCreate();
        CrashLog.install(this);
        NudgeAlarms.createChannel(this);
    }
}
