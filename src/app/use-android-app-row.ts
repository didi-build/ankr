// The Android app row for this browser (src/app/android-app.ts), for Settings and the landing
// page. Starts as "none" and settles once Chrome answers whether the app is installed.

import { useEffect, useState } from "react";
import {
  androidAppRow,
  isAndroidAppInstalled,
  isAndroidBrowser,
  storedAndroidVersion,
  type AndroidAppRow,
} from "./android-app.ts";

export function useAndroidAppRow(): AndroidAppRow {
  const [row, setRow] = useState<AndroidAppRow>({ kind: "none" });
  useEffect(() => {
    let live = true;
    let appVersion: number | undefined;
    try {
      appVersion = storedAndroidVersion(sessionStorage);
    } catch {
      appVersion = undefined;
    }
    const onAndroid = isAndroidBrowser(navigator.userAgent);
    void (async () => {
      const appInstalled =
        onAndroid &&
        appVersion === undefined &&
        (await isAndroidAppInstalled(navigator));
      if (live) setRow(androidAppRow({ onAndroid, appVersion, appInstalled }));
    })();
    return () => {
      live = false;
    };
  }, []);
  return row;
}
