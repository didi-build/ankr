package build.didi.ankr;

import android.content.Intent;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.graphics.drawable.Icon;
import android.os.Build;

import java.util.Arrays;

/**
 * Starts before anything else in the app, including an alarm or a reboot with the app closed:
 * keeps a crash log (shown in the Developer log), makes the Nudges notification channel, so a
 * nudge can ring before the app was ever opened after an update, and adds the icon's long-press
 * shortcuts (Log food, Test nudge).
 */
public class AnkrApplication extends android.app.Application {
    @Override
    public void onCreate() {
        super.onCreate();
        CrashLog.install(this);
        ScreenKeeper.follow(this);
        NudgeAlarms.createChannel(this);
        addShortcuts();
    }

    private void addShortcuts() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return;
        ShortcutManager shortcuts = getSystemService(ShortcutManager.class);
        if (shortcuts == null) return;
        try {
            ShortcutInfo logFood = new ShortcutInfo.Builder(this, "log-food")
                    .setShortLabel("Log food")
                    .setLongLabel("Log food")
                    .setIcon(Icon.createWithResource(this, R.drawable.shortcut_log_food))
                    .setIntent(new Intent(ShortcutActivity.ACTION_LOG_FOOD)
                            .setClass(this, ShortcutActivity.class))
                    .setRank(0)
                    .build();
            ShortcutInfo test = new ShortcutInfo.Builder(this, "test-nudge")
                    .setShortLabel("Test nudge")
                    .setLongLabel("Ring a test nudge")
                    .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
                    .setIntent(new Intent(ShortcutActivity.ACTION_TEST_NUDGE)
                            .setClass(this, ShortcutActivity.class))
                    .setRank(1)
                    .build();
            ShortcutInfo log = new ShortcutInfo.Builder(this, "dev-log")
                    .setShortLabel("Developer log")
                    .setLongLabel("Developer log")
                    .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
                    .setIntent(new Intent(ShortcutActivity.ACTION_DEV_LOG)
                            .setClass(this, ShortcutActivity.class))
                    .setRank(2)
                    .build();
            shortcuts.setDynamicShortcuts(Arrays.asList(logFood, test, log));
        } catch (RuntimeException e) {
            // Some launchers refuse shortcuts (rate limits); the app works without them.
            new NudgeStore(this).saveLink("shortcuts not added: " + e);
        }
    }
}
