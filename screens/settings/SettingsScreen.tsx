import "../../components/rhythm-base/rhythm.css";
import "./SettingsScreen.css";
import type { ReactNode } from "react";
import { BackIcon } from "../../components/rhythm-base/icons.js";
import { PersonButton } from "../../components/person-button/PersonButton.js";
import {
  SettingsGrantLine,
  SettingsSection,
  SettingsStepperRow,
  SettingsSwitchRow,
  SettingsTextRow,
  SettingsValueRow,
} from "../../components/settings-list/SettingsList.js";

/** A switch on My rhythm that the person can flip. */
export type RhythmSwitch =
  | "nudges"
  | "notifications"
  | "bar"
  | "pinned"
  | "popup"
  | "notificationVibrate"
  | "alarms"
  | "alarmVibrate"
  | "louder";

export type SettingsScreenProps = {
  /** The person button: their Google name (or email) and profile photo. */
  person: { name: string; pictureUrl?: string };
  onOpenAccount?: () => void;
  onBack?: () => void;

  // Nudges: the logic (Settings canvas, C3_Rhythm).
  nudges: boolean;
  /** "3 h", "4 h" */
  nudgeAfter: string;
  softReminder: string;
  /** Each stepper's ends: that button does nothing. */
  nudgeAfterAt?: { least: boolean; most: boolean };
  softReminderAt?: { least: boolean; most: boolean };
  onStep?: (which: "nudgeAfter" | "softReminder", delta: -1 | 1) => void;
  /** "12:00 am", "30 min" */
  stopNudgesAt: string;
  snoozeFor: string;

  // The two ways a nudge reaches the phone. Their switches show off while Nudges is off.
  notifications: boolean;
  bar: boolean;
  pinned: boolean;
  popup: boolean;
  notificationSound: string;
  notificationVibrate: boolean;
  alarms: boolean;
  alarmSound: string;
  alarmVibrate: boolean;
  louder: boolean;
  /** Inside the Android app, when Android took the channel's permission away. */
  notificationsNeedPermission?: boolean;
  alarmsNeedPermission?: boolean;
  onGrant?: (channel: "notifications" | "alarms") => void;
  onToggle?: (which: RhythmSwitch) => void;
  /** Why the last change didn't save, in plain words. */
  saveNotice?: string;

  // Your day: the ideal day template.
  /** "8:30 to 9:30", "around 9:30" */
  gym: string;
  firstMeal: string;
  gentleAim: string;
  /** "9 pm", "5:00 am" */
  bedOfferAfter: string;
  newDayAt: string;

  /** The Account sheet, drawn over the page while open. */
  children?: ReactNode;
};

/** My rhythm: pushed from Today's sliders button; back returns to Today. */
export function SettingsScreen(p: SettingsScreenProps) {
  const toggle = (which: RhythmSwitch) => () => p.onToggle?.(which);
  return (
    <div className="r-screen">
      <header className="r-settings-head">
        <button
          type="button"
          className="r-bare r-press r-settings-back"
          onClick={p.onBack}
        >
          <BackIcon size={18} />
          Today
        </button>
        <h1 className="r-headline">My rhythm</h1>
        <div className="r-settings-person">
          <PersonButton {...p.person} onClick={p.onOpenAccount} />
        </div>
      </header>
      <main className="r-settings-main">
        {p.saveNotice && (
          <p className="r-settings-notice" role="alert">
            {p.saveNotice}
          </p>
        )}

        <SettingsSection
          footnote={
            p.nudges
              ? "The plan behind every reminder: when it comes, the softer one after, and how long a snooze lasts."
              : "Off: no reminders. Your rhythm still shows on Today."
          }
        >
          <SettingsSwitchRow
            label="Nudges"
            title
            on={p.nudges}
            onToggle={toggle("nudges")}
          />
          {p.nudges && (
            <>
              <SettingsStepperRow
                label="Nudge me after"
                value={p.nudgeAfter}
                atLeast={p.nudgeAfterAt?.least}
                atMost={p.nudgeAfterAt?.most}
                onLess={() => p.onStep?.("nudgeAfter", -1)}
                onMore={() => p.onStep?.("nudgeAfter", 1)}
              />
              <SettingsStepperRow
                label="Soft reminder at"
                value={p.softReminder}
                atLeast={p.softReminderAt?.least}
                atMost={p.softReminderAt?.most}
                onLess={() => p.onStep?.("softReminder", -1)}
                onMore={() => p.onStep?.("softReminder", 1)}
              />
              <SettingsValueRow label="Stop nudges at" value={p.stopNudgesAt} />
              <SettingsValueRow label="Snooze for" value={p.snoozeFor} />
            </>
          )}
        </SettingsSection>

        <SettingsSection footnote={notificationsNote(p)}>
          <SettingsSwitchRow
            label="Notifications"
            hint="In your notification bar and as a pop-up."
            title
            on={p.notifications}
            onToggle={toggle("notifications")}
          />
          {p.notifications && p.notificationsNeedPermission && (
            <SettingsGrantLine
              text="Android isn’t letting Ankr show notifications."
              action="Grant permission"
              onAction={() => p.onGrant?.("notifications")}
            />
          )}
          {p.notifications && (
            <>
              <SettingsSwitchRow
                label="In the notification bar"
                hint="Waits in your list when you pull down from the top."
                on={p.bar}
                onToggle={toggle("bar")}
              />
              {p.bar && (
                <SettingsSwitchRow
                  label="Keep it pinned"
                  hint="Stays at the top of your notifications and lock screen, like music that’s playing, until you log or snooze."
                  nested
                  on={p.pinned}
                  onToggle={toggle("pinned")}
                />
              )}
              <SettingsSwitchRow
                label="Pop-up"
                hint={
                  p.alarms
                    ? "While alarms are on, the alarm’s large banner shows instead."
                    : "Slides down over the app you are using."
                }
                on={p.popup}
                onToggle={toggle("popup")}
              />
              <SettingsTextRow label="Sound" value={p.notificationSound} />
              <SettingsSwitchRow
                label="Vibrate"
                on={p.notificationVibrate}
                onToggle={toggle("notificationVibrate")}
              />
            </>
          )}
        </SettingsSection>

        <SettingsSection footnote={alarmsNote(p)}>
          <SettingsSwitchRow
            label="Alarms"
            hint="Rings until you answer."
            title
            on={p.alarms}
            onToggle={toggle("alarms")}
          />
          {p.alarms && p.alarmsNeedPermission && (
            <SettingsGrantLine
              text="Android isn’t letting Ankr ring alarms."
              action="Grant permission"
              onAction={() => p.onGrant?.("alarms")}
            />
          )}
          {p.alarms && (
            <>
              <SettingsTextRow label="Sound" value={p.alarmSound} />
              <SettingsSwitchRow
                label="Vibrate"
                on={p.alarmVibrate}
                onToggle={toggle("alarmVibrate")}
              />
              <SettingsSwitchRow
                label="Start quiet, then louder"
                hint="Volume rises over about 20 seconds."
                on={p.louder}
                onToggle={toggle("louder")}
              />
            </>
          )}
        </SettingsSection>

        <SettingsSection
          title="Your day"
          lede="A guide, not a rulebook. Plans move with you."
          footnote={`Your day starts with your first log and ends at bed. A log before ${p.newDayAt.replace(/:00 /, " ")} stays with the day before.`}
        >
          <SettingsValueRow label="Gym" value={p.gym} />
          <SettingsValueRow label="First meal" value={p.firstMeal} />
          <SettingsValueRow label="Gentle aim" value={p.gentleAim} />
          <SettingsValueRow
            label="Offer “Going to bed” after"
            value={p.bedOfferAfter}
          />
          <SettingsValueRow label="New day starts at" value={p.newDayAt} />
        </SettingsSection>
      </main>
      {p.children}
    </div>
  );
}

function notificationsNote(p: SettingsScreenProps): string {
  if (p.notifications) {
    return "Turning Notifications on turns both on. Turn either one off on its own.";
  }
  if (!p.nudges) return "Off because nudges are off.";
  return p.alarms
    ? "Off: no banners. Alarms still ring."
    : "Off: nothing in your notification bar or as a pop-up.";
}

function alarmsNote(p: SettingsScreenProps): string {
  if (p.alarms) {
    return "Locked phone: the full anchor screen. In use: a large banner over the app. Turning Alarms on asks to display over other apps.";
  }
  if (!p.nudges) return "Off because nudges are off.";
  return p.notifications
    ? "Off: nudges come as a banner only."
    : "Off: nudges don’t ring.";
}
