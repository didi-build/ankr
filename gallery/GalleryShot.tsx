import { useEffect, useState } from "react";
import { galleryEntries } from "./registry.js";
import { galleryScreens } from "./screens.js";
import { SHOT_ATTRIBUTES, SHOT_MODE_CLASS } from "./shot-mode.js";

/**
 * Stops every scroll container on the page from being user-scrollable, keeping where it is
 * scrolled to. Chromium draws a user-scrollable box (`overflow: auto` or `scroll`) on a layer of
 * its own, and rounded-corner edges on that layer come out one or two shades apart from one render
 * to the next, which failed CI's render-determinism check at random (a different screen each run:
 * Settings, the open entry, the Days sheet). `overflow: hidden` clips the same box at the same
 * scroll position, and screenshots hide scrollbars anyway, so the picture is the same, drawn
 * without that layer. Render mode only: the app itself still scrolls.
 */
function pinScrollers(root: HTMLElement): void {
  const scrolls = (value: string) => value === "auto" || value === "scroll";
  for (const el of root.querySelectorAll<HTMLElement>("*")) {
    const style = getComputedStyle(el);
    if (!scrolls(style.overflowX) && !scrolls(style.overflowY)) continue;
    const { scrollLeft, scrollTop } = el;
    el.style.setProperty("overflow", "hidden", "important");
    el.scrollLeft = scrollLeft;
    el.scrollTop = scrollTop;
  }
}

/**
 * Turns the render mode on for the page, and says when its fonts have loaded and its scroll
 * containers are pinned (`pinScrollers`).
 */
function useShotMode(): boolean {
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let live = true;
    document.documentElement.classList.add(SHOT_MODE_CLASS);
    void document.fonts.ready.then(() => {
      // One frame later, so the components' own effects (such as the pager scrolling to the open
      // entry) have run before the scroll positions are kept.
      requestAnimationFrame(() => {
        if (!live) return;
        pinScrollers(document.body);
        setReady(true);
      });
    });
    return () => {
      live = false;
      document.documentElement.classList.remove(SHOT_MODE_CLASS);
    };
  }, []);

  return ready;
}

/** The render mode (./shot-mode.ts): one entry's variant in a plain frame, nothing else. */
export function GalleryShot({
  entryId,
  variantName,
}: {
  entryId: string;
  variantName: string;
}) {
  const ready = useShotMode();

  const entry = galleryEntries.find((e) => e.id === entryId);
  const variant = entry?.variants.find((v) => v.name === variantName);
  if (!entry || !variant) {
    return (
      <p {...{ [SHOT_ATTRIBUTES.missing]: "" }}>
        No gallery entry or variant by that name.
      </p>
    );
  }
  const Component = entry.component;
  return (
    <div
      className="gallery-shot"
      {...{
        [SHOT_ATTRIBUTES.shot]: entry.id,
        [SHOT_ATTRIBUTES.ready]: ready ? "true" : "false",
      }}
    >
      <Component {...variant.props} />
    </div>
  );
}

/**
 * The screen render mode (./shot-mode.ts, ADR 0120): one screen entry with its sample props, alone
 * on the page, which the render script screenshots whole.
 */
export function GalleryScreenShot({ source }: { source: string }) {
  const ready = useShotMode();

  const screen = galleryScreens.find((s) => s.source === source);
  if (!screen) {
    return <p {...{ [SHOT_ATTRIBUTES.missing]: "" }}>No screen entry in that file.</p>;
  }
  const Screen = screen.entry.component;
  return (
    <div
      {...{
        [SHOT_ATTRIBUTES.screenShot]: screen.entry.id,
        [SHOT_ATTRIBUTES.ready]: ready ? "true" : "false",
      }}
    >
      <Screen {...screen.entry.props} />
    </div>
  );
}
