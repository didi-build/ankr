package build.didi.ankr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** An alarm ringing, or In 30 min tapped on the notification. Not exported: only Ankr sends these. */
public class NudgeReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        Nudge nudge = Nudge.parse(intent.getStringExtra(NudgeAlarms.EXTRA_NUDGE));
        if (nudge == null) return;
        if (NudgeAlarms.ACTION_RING.equals(intent.getAction())) {
            NudgeAlarms.ring(context, nudge);
        } else if (NudgeAlarms.ACTION_SNOOZE.equals(intent.getAction())) {
            NudgeAlarms.snooze(context, nudge);
        }
    }
}
