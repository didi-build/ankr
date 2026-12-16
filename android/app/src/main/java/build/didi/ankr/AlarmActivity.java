package build.didi.ankr;

import android.app.Activity;
import android.app.KeyguardManager;
import android.app.PendingIntent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * A nudge full screen, like an alarm: it shows over the lock screen when a nudge rings on a locked
 * phone. Its buttons do what the notification's do; Not now leaves the nudge alone (like a swipe).
 */
public class AlarmActivity extends Activity {
    private static final int PAGE = Color.parseColor("#F4F4F2");
    private static final int INK = Color.parseColor("#111111");
    private static final int ACCENT = Color.parseColor("#14B8A6");
    private static final int ON_ACCENT = Color.parseColor("#042F2B");

    private Nudge nudge;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        nudge = Nudge.parse(getIntent().getStringExtra(NudgeAlarms.EXTRA_NUDGE));
        if (nudge == null) {
            finish();
            return;
        }
        showOverLockScreen();
        setContentView(layout());
    }

    @SuppressWarnings("deprecation")
    private void showOverLockScreen() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true);
            setTurnScreenOn(true);
        } else {
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
                    | WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON);
        }
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    private LinearLayout layout() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER_VERTICAL);
        root.setBackgroundColor(PAGE);
        int pad = dp(28);
        root.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText(nudge.title);
        title.setTextColor(INK);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 34);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        root.addView(title);

        TextView body = new TextView(this);
        body.setText(nudge.body);
        body.setTextColor(INK);
        body.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        body.setPadding(0, dp(12), 0, dp(36));
        root.addView(body);

        boolean first = true;
        for (String action : nudge.actions) {
            final PendingIntent pi = NudgeAlarms.buttonIntent(this, nudge, action);
            if (pi == null) continue;
            root.addView(button(NudgeAlarms.label(action), first, () -> tap(pi)));
            first = false;
        }
        root.addView(button("Not now", false, this::finish));
        return root;
    }

    private Button button(String text, boolean primary, Runnable onTap) {
        Button b = new Button(this);
        b.setText(text);
        b.setAllCaps(false);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        b.setTextColor(primary ? ON_ACCENT : INK);
        GradientDrawable shape = new GradientDrawable();
        shape.setCornerRadius(dp(28));
        shape.setColor(primary ? ACCENT : Color.TRANSPARENT);
        if (!primary) shape.setStroke(dp(1), INK);
        b.setBackground(shape);
        b.setOnClickListener(v -> onTap.run());
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, dp(56));
        lp.topMargin = dp(12);
        b.setLayoutParams(lp);
        return b;
    }

    /** Unlocks first (the page can't show over the lock screen), then does what the button does. */
    private void tap(PendingIntent pi) {
        KeyguardManager keyguard = getSystemService(KeyguardManager.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard.isKeyguardLocked()) {
            keyguard.requestDismissKeyguard(this, new KeyguardManager.KeyguardDismissCallback() {
                @Override
                public void onDismissSucceeded() {
                    send(pi);
                }
            });
        } else {
            send(pi);
        }
    }

    private void send(PendingIntent pi) {
        try {
            pi.send();
        } catch (PendingIntent.CanceledException ignored) {
            // The nudge was replaced meanwhile; nothing to do.
        }
        finish();
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
