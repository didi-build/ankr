import "../../components/rhythm-base/rhythm.css";
import "../../components/timeline/Timeline.css";
import "../app-frame.css";
import "./OfflineScreen.css";
import { Fragment } from "react";
import { Chip } from "../../components/chip/Chip.js";
import { NavBar, type Tab } from "../../components/nav-bar/NavBar.js";
import type { Photo } from "../../components/photo-stack/photo.js";
import { PhotoStack } from "../../components/photo-stack/PhotoStack.js";
import { gapHeight } from "../../components/timeline/Timeline.js";
import { Toast } from "../../components/toast/Toast.js";

export type OfflineLog = {
  id: string;
  time: string;
  name: string;
  note: string;
  photos: Photo[];
  /** True while the log waits on the phone to sync. */
  onPhone: boolean;
  /** The gap to the log below it, if any. */
  gapBelow?: { minutes: number; label: string };
};

export type OfflineScreenProps = {
  /** "Your 2 newest logs are on this phone and will sync on their own." */
  summary: string;
  /** Newest first. */
  logs: OfflineLog[];
  /** A toast just after saving offline. */
  toast?: string;
  onNav?: (tab: Tab) => void;
};

/** What Days shows while the phone is offline: recent logs, the ones still on the phone marked. */
export function OfflineScreen({ summary, logs, toast, onNav }: OfflineScreenProps) {
  return (
    <div className="r-screen">
      <header className="r-off-head">
        <Chip tone="ink" size="md" dot>
          Offline
        </Chip>
        <h1 className="r-headline">All saved here</h1>
        <p className="r-sub">{summary}</p>
      </header>
      <main className="r-off-main">
        {logs.map((log) => (
          <Fragment key={log.id}>
            <div className="r-off-row" style={{ height: 76 }}>
              <span className="r-off-time r-tn">{log.time}</span>
              <span className="r-tl-dot" />
              <div className="r-off-card">
                <PhotoStack photos={log.photos} />
                <div className="r-off-card-text">
                  <span className="r-tl-name">{log.name}</span>
                  <span className="r-tl-note">{log.note}</span>
                </div>
                {log.onPhone ? (
                  <Chip tone="ink" size="sm" dot>
                    On phone
                  </Chip>
                ) : (
                  <Chip tone="muted" size="sm">
                    Synced
                  </Chip>
                )}
              </div>
            </div>
            {log.gapBelow !== undefined && (
              <div
                className="r-off-row"
                style={{ height: gapHeight(log.gapBelow.minutes) }}
              >
                <span />
                <span className="r-tl-rail" />
                <span className="r-tl-gap-label r-tn">{log.gapBelow.label}</span>
              </div>
            )}
          </Fragment>
        ))}
        <p className="r-off-foot">
          Everything works offline: add and look back. Nudges keep their times too.
        </p>
      </main>
      {toast !== undefined && (
        <div className="r-off-toast">
          <Toast message={toast} />
        </div>
      )}
      <div className="r-nav-space" aria-hidden="true" />
      <div className="r-app-nav">
        <NavBar active="days" onGo={onNav} />
      </div>
    </div>
  );
}
