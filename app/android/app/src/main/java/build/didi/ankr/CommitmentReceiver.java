package build.didi.ankr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** A commitment alarm's alarms and buttons (ADR 0031). Not exported: only Ankr sends these. */
public class CommitmentReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (CommitmentAlarms.ACTION_RING.equals(action)) {
            CommitmentAlarms.ringPlanned(context,
                    intent.getStringExtra(CommitmentAlarms.EXTRA_ID),
                    intent.getStringExtra(CommitmentAlarms.EXTRA_DAY),
                    intent.getLongExtra(CommitmentAlarms.EXTRA_AT, 0));
        } else if (CommitmentAlarms.ACTION_TIMER.equals(action)) {
            CommitmentAlarms.timer(context);
        } else if (CommitmentAlarms.ACTION_SNOOZE.equals(action)) {
            CommitmentAlarms.snooze(context);
        } else if (CommitmentAlarms.ACTION_LEAVE.equals(action)) {
            LeaveSoon.show(context);
        } else if (CommitmentAlarms.ACTION_BEHIND.equals(action)) {
            CommitmentAlarms.behind(context);
        } else if (CommitmentAlarms.ACTION_HEAD_OUT.equals(action)) {
            CommitmentAlarms.go(context);
        } else if (CommitmentAlarms.ACTION_OVER.equals(action)) {
            CommitmentAlarms.closeIfOver(context);
            ReadyFloat.refresh(context);
        }
    }
}
