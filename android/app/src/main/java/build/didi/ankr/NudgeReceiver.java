package build.didi.ankr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * An alarm ringing, In 30 min tapped on the notification, a ringing nudge going quiet, or the
 * 15-minute fetch. Not exported: only Ankr sends these.
 */
public class NudgeReceiver extends BroadcastReceiver {
    /** How long a nudge waits for a fresh list before ringing anyway. */
    private static final int CHECK_BEFORE_RING_MS = 5_000;

    @Override
    public void onReceive(Context context, Intent intent) {
        if (NudgeFetch.ACTION_FETCH.equals(intent.getAction())) {
            NudgeFetch.inBackground(this, context, 15_000, null);
            return;
        }
        if (NudgeAlarms.ACTION_DISMISSED.equals(intent.getAction())) {
            AlarmSound.stop();
            return;
        }
        Nudge nudge = Nudge.parse(intent.getStringExtra(NudgeAlarms.EXTRA_NUDGE));
        if (nudge == null) return;
        if (NudgeAlarms.ACTION_RING.equals(intent.getAction())) {
            if (nudge.id.endsWith(":test")) {
                NudgeAlarms.ring(context, nudge);
                return;
            }
            // A log since the last fetch moves the plan: check first, then ring only a nudge the
            // fresh list still has. No signal: ring as planned.
            Context app = context.getApplicationContext();
            NudgeFetch.inBackground(this, context, CHECK_BEFORE_RING_MS, () -> {
                if (NudgeAlarms.stillPlanned(app, nudge)) {
                    NudgeAlarms.ring(app, nudge);
                } else {
                    new NudgeStore(app).saveLink("skipped " + nudge.id + " (no longer planned)");
                }
            });
        } else if (NudgeAlarms.ACTION_SNOOZE.equals(intent.getAction())) {
            NudgeAlarms.snooze(context, nudge);
        } else if (NudgeAlarms.ACTION_QUIET.equals(intent.getAction())) {
            NudgeAlarms.quiet(context, nudge);
        }
    }
}
