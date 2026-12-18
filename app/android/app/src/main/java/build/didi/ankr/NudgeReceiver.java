package build.didi.ankr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * An alarm ringing, In 30 min tapped on the notification, or a ringing nudge going quiet. Not
 * exported: only Ankr sends these. The list the alarms ring from is handed over by the app itself
 * whenever its plan changes (AlarmsChannel.kt), so a nudge rings as armed.
 */
public class NudgeReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        if (NudgeAlarms.ACTION_DISMISSED.equals(intent.getAction())) {
            AlarmSound.stop();
            return;
        }
        Nudge nudge = Nudge.parse(intent.getStringExtra(NudgeAlarms.EXTRA_NUDGE));
        if (nudge == null) return;
        if (NudgeAlarms.ACTION_RING.equals(intent.getAction())) {
            // The app replaces the list whenever its plan changes, so an armed nudge that a log
            // has since moved is no longer in it: ring only one still planned (or a test).
            if (nudge.id.endsWith(":test") || NudgeAlarms.stillPlanned(context, nudge)) {
                NudgeAlarms.ring(context, nudge);
            } else {
                new NudgeStore(context).saveLink("skipped " + nudge.id + " (no longer planned)");
            }
        } else if (NudgeAlarms.ACTION_SNOOZE.equals(intent.getAction())) {
            NudgeAlarms.snooze(context, nudge);
        } else if (NudgeAlarms.ACTION_QUIET.equals(intent.getAction())) {
            NudgeAlarms.quiet(context, nudge);
        }
    }
}
