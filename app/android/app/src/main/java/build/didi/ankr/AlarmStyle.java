package build.didi.ankr;

import org.json.JSONObject;

/**
 * How a planned wake or commitment alarm reaches you (ADR 0032), from the plan's {@code style}
 * and {@code vibrate}. "alarm" (or a plan from before ADR 0032) rings as before: full screen or
 * banner, the sound looping louder. "notification" posts its card in the bar only, plays the sound
 * once and vibrates once; a tap opens the alarm's screen. Quiet stops never reach the phone.
 */
final class AlarmStyle {
    private AlarmStyle() {}

    /** True when {@code alarm} comes as a card in the bar, not a screen or banner. */
    static boolean asCard(JSONObject alarm) {
        return alarm != null && "notification".equals(alarm.optString("style"));
    }

    /** False only when the stop turned vibration off. */
    static boolean vibrates(JSONObject alarm) {
        return alarm == null || alarm.optBoolean("vibrate", true);
    }
}
