package build.didi.ankr;

import android.app.Activity;
import android.app.AlarmManager;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.pm.PackageInfo;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.text.format.DateFormat;
import android.util.TypedValue;
import android.view.Gravity;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.util.Date;

/**
 * The Account sheet's "Developer log" row (AlarmsChannel.kt, openDevLog): what the app knows about its nudges, on one
 * plain screen, with Copy so Didi can paste it into a chat. Shows the app version, the switches
 * nudges need, the next alarm, the stored list, the recent steps and the last crash.
 *
 * Deliberately plain views only, so it opens even when the nudge screen is the thing that breaks.
 */
public class DevLogActivity extends Activity {
    private TextView text;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        int pad = dp(20);
        LinearLayout column = new LinearLayout(this);
        column.setOrientation(LinearLayout.VERTICAL);
        column.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText("Developer log");
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 26);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(Color.BLACK);
        column.addView(title);

        LinearLayout buttons = new LinearLayout(this);
        buttons.setOrientation(LinearLayout.HORIZONTAL);
        buttons.setGravity(Gravity.START);
        buttons.addView(button("Copy", this::copy));
        buttons.addView(button("Test nudge", this::testNudge));
        buttons.addView(button("Refresh", this::refresh));
        column.addView(buttons);

        text = new TextView(this);
        text.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        text.setTypeface(Typeface.MONOSPACE);
        text.setTextColor(Color.BLACK);
        text.setTextIsSelectable(true);
        text.setPadding(0, dp(12), 0, 0);
        column.addView(text);

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(Color.WHITE);
        // Android 15+ draws behind the bars: keep the text clear of them.
        scroll.setFitsSystemWindows(true);
        scroll.addView(column);
        setContentView(scroll);
        refresh();
    }

    private Button button(String label, Runnable onTap) {
        Button b = new Button(this);
        b.setText(label);
        b.setAllCaps(false);
        b.setOnClickListener(v -> onTap.run());
        return b;
    }

    private void refresh() {
        text.setText(report());
    }

    private void copy() {
        ClipboardManager clipboard = getSystemService(ClipboardManager.class);
        if (clipboard == null) return;
        clipboard.setPrimaryClip(ClipData.newPlainText("Ankr developer log", report()));
        Toast.makeText(this, "Copied", Toast.LENGTH_SHORT).show();
    }

    private void testNudge() {
        NudgeAlarms.ringTest(this, 10_000);
        new NudgeStore(this).saveLink("test nudge set from the developer log");
        Toast.makeText(this, "Test nudge in 10 seconds", Toast.LENGTH_SHORT).show();
        refresh();
    }

    private String report() {
        StringBuilder r = new StringBuilder();
        try {
            PackageInfo info = getPackageManager().getPackageInfo(getPackageName(), 0);
            r.append("Ankr ").append(info.versionName)
                    .append(" (").append(info.versionCode).append(")\n");
        } catch (Exception e) {
            r.append("Ankr (version unknown)\n");
        }
        r.append("Android ").append(Build.VERSION.RELEASE).append(" (API ")
                .append(Build.VERSION.SDK_INT).append("), ")
                .append(Build.MANUFACTURER).append(' ').append(Build.MODEL).append("\n\n");

        r.append("Switches\n");
        r.append("  notifications: ")
                .append(onOff(NudgeAlarms.notifications(this).areNotificationsEnabled())).append('\n');
        r.append("  full screen: ").append(onOff(NudgeAlarms.canShowFullScreen(this))).append('\n');
        r.append("  over other apps: ").append(onOff(Settings.canDrawOverlays(this))).append('\n');
        AlarmManager am = getSystemService(AlarmManager.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            r.append("  exact alarms: ").append(onOff(am.canScheduleExactAlarms())).append('\n');
        }
        AlarmManager.AlarmClockInfo next = am.getNextAlarmClock();
        r.append("  next alarm on the phone: ")
                .append(next == null ? "none" : time(next.getTriggerTime()))
                .append("\n\n");

        NudgeStore store = new NudgeStore(this);
        NudgeList list = store.list();
        if (list == null) {
            r.append("No list from the app yet.\n");
        } else {
            r.append("List received ").append(time(store.listAt())).append('\n');
            r.append("  settings: ").append(list.alerts == null
                    ? "none in the list (rings as alarms)" : list.alerts.describe())
                    .append('\n');
            r.append("  logs today: ").append(list.logs.size()).append('\n');
            for (Nudge n : list.all()) {
                r.append("  ").append(time(n.at)).append("  ").append(n.title);
                if (n.hasSince()) r.append("  (since ").append(n.sinceName).append(' ')
                        .append(time(n.sinceAt)).append(')');
                r.append('\n');
            }
        }
        Nudge snooze = store.snooze();
        if (snooze != null) r.append("Snoozed to ").append(time(snooze.at)).append('\n');

        r.append("\nSpeed\n");
        String opens = store.opens();
        r.append(opens.isEmpty() ? "  no open measured yet" : "  " + opens.replace("\n", "\n  "))
                .append('\n');
        String frames = store.frames();
        r.append("  ").append(frames.isEmpty() ? "no frames reported yet" : frames).append('\n');

        r.append("\nRecent steps\n").append(store.link()).append('\n');

        String crash = CrashLog.last(this);
        r.append("\nLast crash\n").append(crash == null ? "none" : crash).append('\n');
        return r.toString();
    }

    private String time(long at) {
        if (at <= 0) return "never";
        return DateFormat.format("MMM d HH:mm:ss", new Date(at)).toString();
    }

    private static String onOff(boolean on) {
        return on ? "on" : "off";
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
