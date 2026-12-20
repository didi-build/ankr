package build.didi.ankr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * Alarms are lost on a reboot and an app update: arm the stored list and the routine alarms
 * again, and redraw the home screen widget (its tick is an alarm too).
 */
public class RearmReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (Intent.ACTION_BOOT_COMPLETED.equals(action)
                || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action)
                || "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED".equals(action)) {
            NudgeAlarms.arm(context);
            WakeAlarms.arm(context);
            CommitmentAlarms.arm(context);
            AnkrWidget.refreshAll(context);
        }
    }
}
