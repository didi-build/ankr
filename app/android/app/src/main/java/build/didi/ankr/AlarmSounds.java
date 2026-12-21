package build.didi.ankr;

import android.content.Context;
import android.content.SharedPreferences;
import android.media.Ringtone;
import android.media.RingtoneManager;
import android.net.Uri;

/**
 * A sound for each kind of alarm (Didi, 2026-12-21): the wake alarm, commitment alarms and food
 * nudges that ring as alarms. Picked in My rhythm with Android's own sound list
 * ({@link SoundPickerActivity}) and kept on this phone, since the sounds are this phone's files.
 * Not picked: the phone's alarm sound, as before.
 */
final class AlarmSounds {
    static final String WAKE = "wake";
    static final String COMMITMENT = "commitment";
    static final String FOOD = "food";
    static final String[] KINDS = {WAKE, COMMITMENT, FOOD};

    private static final String PREFS = "ankr.sounds";

    private AlarmSounds() {}

    /** The sound to play for {@code kind}. */
    static Uri uri(Context context, String kind) {
        String picked = prefs(context).getString(kind, null);
        if (picked != null) return Uri.parse(picked);
        return fallback();
    }

    /** True when {@code kind} has a sound of its own (not the phone's alarm sound). */
    static boolean picked(Context context, String kind) {
        return prefs(context).getString(kind, null) != null;
    }

    static void set(Context context, String kind, Uri sound) {
        SharedPreferences.Editor e = prefs(context).edit();
        if (sound == null) {
            e.remove(kind);
        } else {
            e.putString(kind, sound.toString());
        }
        e.apply();
    }

    /** "Ship's bell", or "Phone's alarm sound" when none was picked. */
    static String title(Context context, String kind) {
        if (!picked(context, kind)) return "Phone’s alarm sound";
        try {
            Ringtone r = RingtoneManager.getRingtone(context, uri(context, kind));
            String title = r == null ? null : r.getTitle(context);
            return title == null || title.isEmpty() ? "Picked sound" : title;
        } catch (RuntimeException e) {
            return "Picked sound";
        }
    }

    /** The phone's alarm sound, or its notification sound on a phone that has none. */
    static Uri fallback() {
        Uri sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM);
        return sound != null ? sound : RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION);
    }

    static boolean known(String kind) {
        for (String k : KINDS) if (k.equals(kind)) return true;
        return false;
    }

    private static SharedPreferences prefs(Context context) {
        return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }
}
