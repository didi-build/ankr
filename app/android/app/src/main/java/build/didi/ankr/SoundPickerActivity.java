package build.didi.ankr;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Bundle;

/**
 * Opens Android's sound list for one kind of alarm ({@link AlarmSounds}) and keeps the pick. It
 * has no screen of its own; the app reads the new sound's name when it comes back.
 */
public class SoundPickerActivity extends Activity {
    static final String EXTRA_KIND = "kind";
    private static final int PICK = 1;

    static void open(Context context, String kind) {
        context.startActivity(new Intent(context, SoundPickerActivity.class)
                .putExtra(EXTRA_KIND, kind)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        if (savedInstanceState != null) return;
        String kind = getIntent().getStringExtra(EXTRA_KIND);
        if (!AlarmSounds.known(kind)) {
            finish();
            return;
        }
        Intent pick = new Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, title(kind))
                .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, AlarmSounds.fallback())
                .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI,
                        AlarmSounds.uri(this, kind));
        try {
            startActivityForResult(pick, PICK);
        } catch (RuntimeException e) {
            new NudgeStore(this).saveLink("sound list not opened: " + e);
            finish();
        }
    }

    @Override
    @SuppressWarnings("deprecation")
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == PICK && resultCode == RESULT_OK && data != null) {
            String kind = getIntent().getStringExtra(EXTRA_KIND);
            Uri picked = data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI);
            // "Default" means the phone's alarm sound: no sound of its own.
            boolean isDefault = picked == null || picked.equals(AlarmSounds.fallback())
                    || RingtoneManager.isDefault(picked);
            AlarmSounds.set(this, kind, isDefault ? null : picked);
            new NudgeStore(this).saveLink("sound for " + kind + ": "
                    + AlarmSounds.title(this, kind));
        }
        finish();
    }

    private static String title(String kind) {
        switch (kind) {
            case AlarmSounds.WAKE:
                return "Wake alarm sound";
            case AlarmSounds.COMMITMENT:
                return "Commitment alarm sound";
            default:
                return "Food alarm sound";
        }
    }
}
