import type { AccountSheetProps } from "./AccountSheet.js";
import type { SettingsScreenProps } from "./SettingsScreen.js";

/** My rhythm as Didi uses it: nudges on, both ways on, with the ideal day template. */
export const RHYTHM: SettingsScreenProps = {
  person: { name: "Didi" },
  nudges: true,
  nudgeAfter: "3 h",
  softReminder: "4 h",
  nudgeAfterAt: { least: false, most: false },
  softReminderAt: { least: true, most: false },
  stopNudgesAt: "12:00 am",
  snoozeFor: "30 min",
  notifications: true,
  bar: true,
  pinned: true,
  popup: true,
  notificationSound: "Soft chime",
  notificationVibrate: true,
  alarms: true,
  alarmSound: "Ship’s bell",
  alarmVibrate: true,
  louder: true,
  gym: "8:30 to 9:30",
  firstMeal: "around 9:30",
  gentleAim: "3 meals, 2 snacks",
  bedOfferAfter: "9 pm",
  newDayAt: "5:00 am",
};

/** The Account sheet inside the Android app. */
export const ACCOUNT: AccountSheetProps = {
  person: { name: "Didi" },
  exportHref: "/api/account/export",
  privacyHref: "/privacy",
  androidApp: { value: "v19, up to date" },
  testNudgeHref: "intent://test-nudge#Intent;scheme=ankr;package=build.didi.ankr;end",
  devLogHref: "intent://dev-log#Intent;scheme=ankr;package=build.didi.ankr;end",
  appVersion: "v19",
};
