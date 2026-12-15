// Draws the installed app's icons into public/icons/ (the web app manifest, public/manifest.webmanifest,
// and index.html point at them). Run it again only when the icon's look changes, and commit the PNGs:
//
//   node scripts/make-app-icons.ts
//
// The look follows Rhythm (design/BRIEF.md): the Sea glass accent `#14B8A6` as the ground and the
// dark on-accent `#042F2B` for the mark, a ship's anchor (ADR 0019). The plus is Rhythm's PlusIcon.
// Every mark stays inside the middle 80% circle, so Android's round or squircle mask (purpose
// "maskable") never cuts it, and the same files serve purpose "any".
//
// It uses the Chromium that playwright-core finds. Set CHROMIUM_PATH to use another build.
import { mkdirSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";

const root = fileURLToPath(new URL("..", import.meta.url));
const outDir = join(root, "public", "icons");

const ACCENT = "#14B8A6";
const ON_ACCENT = "#042F2B";

/** The app icon: a ship's anchor, the same mark as the landing page's logo. */
const appMark = (size: number) =>
  `<svg width="${size * 0.52}" height="${size * 0.52}" viewBox="0 0 24 24" fill="none"
    stroke="${ON_ACCENT}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="12" cy="5" r="3"/><path d="M12 22V8"/><path d="M8 11h8"/>
    <path d="M5 12H2a10 10 0 0 0 20 0h-3"/></svg>`;

/** The Log food shortcut: Rhythm's plus (components/rhythm-base/icons.tsx PlusIcon). */
const plusMark = (size: number) =>
  `<svg width="${size * 0.5}" height="${size * 0.5}" viewBox="0 0 24 24" fill="none"
    stroke="${ON_ACCENT}" stroke-width="2.6" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>`;

const icons: { file: string; size: number; mark: (size: number) => string }[] = [
  { file: "icon-192.png", size: 192, mark: appMark },
  { file: "icon-512.png", size: 512, mark: appMark },
  { file: "apple-touch-icon.png", size: 180, mark: appMark },
  { file: "shortcut-log-food-96.png", size: 96, mark: plusMark },
];

const page = (size: number, mark: string) => `<!doctype html><html><head><style>
  html, body { margin: 0; }
  body { width: ${size}px; height: ${size}px; background: ${ACCENT}; color: ${ON_ACCENT};
    display: grid; place-items: center; overflow: hidden; }
</style></head><body>${mark}</body></html>`;

const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH });
try {
  mkdirSync(outDir, { recursive: true });
  for (const icon of icons) {
    const tab = await browser.newPage({
      viewport: { width: icon.size, height: icon.size },
      deviceScaleFactor: 1,
    });
    await tab.setContent(page(icon.size, icon.mark(icon.size)));
    await tab.screenshot({ path: join(outDir, icon.file), omitBackground: false });
    await tab.close();
    console.log(`public/icons/${icon.file}`);
  }
} finally {
  await browser.close();
}
