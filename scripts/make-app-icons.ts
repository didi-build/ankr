// Draws the installed app's icons into public/icons/ (the web app manifest, public/manifest.webmanifest,
// and index.html point at them). Run it again only when the icon's look changes, and commit the PNGs:
//
//   node scripts/make-app-icons.ts
//
// The look follows Rhythm (design/BRIEF.md): the Tangerine accent `#FF5B1F` as the ground and the
// near-black on-accent `#160A04` for the mark, set in Hanken Grotesk 800 from the bundled font file.
// Every mark stays inside the middle 80% circle, so Android's round or squircle mask (purpose
// "maskable") never cuts it, and the same files serve purpose "any".
//
// It uses the Chromium that playwright-core finds. Set CHROMIUM_PATH to use another build.
import { mkdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";

const root = fileURLToPath(new URL("..", import.meta.url));
const outDir = join(root, "public", "icons");
const font = readFileSync(
  join(root, "components/rhythm-base/fonts/hanken-grotesk-latin-800-normal.woff2"),
).toString("base64");

const ACCENT = "#FF5B1F";
const ON_ACCENT = "#160A04";

/** The app icon: a bold "A" for Ankr. */
const appMark = (size: number) =>
  `<span style="font: 800 ${Math.round(size * 0.5)}px/1 'Hanken Grotesk'; letter-spacing: -0.02em;
    transform: translateY(-2%)">A</span>`;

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
  @font-face { font-family: "Hanken Grotesk"; font-weight: 800;
    src: url(data:font/woff2;base64,${font}) format("woff2"); }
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
    await tab.evaluate(() => document.fonts.ready);
    await tab.screenshot({ path: join(outDir, icon.file), omitBackground: false });
    await tab.close();
    console.log(`public/icons/${icon.file}`);
  }
} finally {
  await browser.close();
}
