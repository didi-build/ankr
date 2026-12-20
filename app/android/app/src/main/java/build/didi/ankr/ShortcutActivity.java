package build.didi.ankr;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.widget.Toast;

/**
 * The long-press shortcuts on Ankr's icon (AnkrApplication): Log food opens Add, Test nudge rings a
 * sample nudge in 10 seconds.
 *
 * Android starts a shortcut's intent with "clear task", which would close and restart the running
 * app (a blank frame while Flutter starts again). So the shortcut opens this screen-less activity in
 * a task of its own, which hands the page to the running app (MainActivity, onNewIntent) and goes
 * away.
 */
public class ShortcutActivity extends Activity {
    static final String ACTION_LOG_FOOD = "build.didi.ankr.LOG_FOOD";
    static final String ACTION_TEST_NUDGE = "build.didi.ankr.TEST_NUDGE";
    /** The Developer log, native, so it opens even when the app itself won't start. */
    static final String ACTION_DEV_LOG = "build.didi.ankr.DEV_LOG";
    private static final long TEST_DELAY_MS = 10_000;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        String action = String.valueOf(getIntent().getAction());
        if (ACTION_TEST_NUDGE.equals(action)) {
            NudgeAlarms.ringTest(this, TEST_DELAY_MS);
            new NudgeStore(this).saveLink("test nudge set from the icon's shortcut");
            Toast.makeText(this, "Test nudge in 10 seconds. Lock the phone to see it full screen.",
                    Toast.LENGTH_LONG).show();
        } else if (ACTION_DEV_LOG.equals(action)) {
            startActivity(new Intent(this, DevLogActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } else if (ACTION_LOG_FOOD.equals(action)) {
            startActivity(new Intent(Intent.ACTION_VIEW, AppLinks.page(this, "/add"))
                    .setClass(this, MainActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP));
        }
        finish();
    }
}
