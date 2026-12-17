package build.didi.ankr;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;

/**
 * Settings' "Alarm while using the phone" row (ankr://alarm-settings, ADR 0026): opens Android's
 * "Display over other apps" switch for Ankr, then goes away. With it on, a nudge takes over the
 * screen even while the phone is in use; off, Android shows its banner instead.
 */
public class OverlaySettingsActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Intent overlay = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:" + getPackageName()));
        try {
            startActivity(overlay);
        } catch (ActivityNotFoundException e) {
            // Some phones have no per-app page: open the list of apps instead.
            try {
                startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION));
            } catch (ActivityNotFoundException ignored) {
                // Nothing to open on this phone.
            }
        }
        finish();
    }
}
