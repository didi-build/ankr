package build.didi.ankr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * The wake alarm's alarms and notification buttons (ADR 0031). Not exported: only Ankr sends
 * these.
 */
public class WakeReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (WakeAlarms.ACTION_RING.equals(action)) {
            WakeAlarms.ringPlanned(context, intent.getStringExtra(WakeAlarms.EXTRA_DAY),
                    intent.getLongExtra(WakeAlarms.EXTRA_AT, 0));
        } else if (WakeAlarms.ACTION_TIMER.equals(action)) {
            WakeAlarms.timer(context);
        } else if (WakeAlarms.ACTION_SNOOZE.equals(action)) {
            WakeAlarms.snooze(context);
        } else if (WakeAlarms.ACTION_STILL_UP.equals(action)) {
            WakeAlarms.stillUp(context);
        }
    }
}
