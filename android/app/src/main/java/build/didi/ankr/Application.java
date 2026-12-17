package build.didi.ankr;

import android.content.Intent;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.graphics.drawable.Icon;
import android.os.Build;

import java.util.Collections;

public class Application extends android.app.Application {

    @Override
    public void onCreate() {
        super.onCreate();
        CrashLog.install(this);
        NudgeAlarms.createChannel(this);
        addTestNudgeShortcut();
    }

    /** Long-press Ankr's icon, Test nudge: rings a sample nudge in 10 seconds (see the runbook). */
    private void addTestNudgeShortcut() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return;
        ShortcutManager shortcuts = getSystemService(ShortcutManager.class);
        if (shortcuts == null) return;
        Intent intent = new Intent(LauncherActivity.ACTION_TEST_NUDGE)
                .setClass(this, LauncherActivity.class);
        ShortcutInfo test = new ShortcutInfo.Builder(this, "test-nudge")
                .setShortLabel("Test nudge")
                .setLongLabel("Ring a test nudge")
                .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
                .setIntent(intent)
                .build();
        shortcuts.setDynamicShortcuts(Collections.singletonList(test));
    }
}
