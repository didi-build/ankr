// Seam: the installable app's static files (unit: reads public/manifest.webmanifest, the icon PNGs
// and index.html from the repo, no browser). Proves Chrome on Android can install Ankr (name,
// standalone display, 192 and 512 px icons, start URL), that opening the installed app lands on
// Today and the Log food shortcut on Add (the same paths the nav uses, src/app/pages/tabs.ts), and
// that every icon the manifest names is a PNG of the size it claims. Installing on a real phone is
// the manual check on staging (docs/runbooks/install-on-phone.md).
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

import { tabPath } from "../src/app/pages/tabs.ts";

const root = fileURLToPath(new URL("..", import.meta.url));
const publicDir = join(root, "public");

interface ManifestIcon {
  src: string;
  sizes: string;
  type: string;
  purpose?: string;
}
interface Manifest {
  id: string;
  name: string;
  short_name: string;
  start_url: string;
  scope: string;
  display: string;
  background_color: string;
  theme_color: string;
  icons: ManifestIcon[];
  shortcuts: { name: string; url: string; icons: ManifestIcon[] }[];
}

const manifest = JSON.parse(
  readFileSync(join(publicDir, "manifest.webmanifest"), "utf8"),
) as Manifest;

/** Width and height from a PNG's IHDR chunk. */
function pngSize(file: string): { width: number; height: number } {
  const bytes = readFileSync(file);
  expect(bytes.subarray(1, 4).toString("ascii")).toBe("PNG");
  return { width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20) };
}

describe("web app manifest", () => {
  it("meets Chrome's install rules and opens as a standalone app", () => {
    expect(manifest.name).toBe("Ankr");
    expect(manifest.short_name).toBe("Ankr");
    expect(manifest.display).toBe("standalone");
    expect(manifest.id).toBe("/");
    expect(manifest.scope).toBe("/");
    const anySizes = manifest.icons
      .filter((icon) => (icon.purpose ?? "any") === "any")
      .map((icon) => icon.sizes);
    expect(anySizes).toEqual(expect.arrayContaining(["192x192", "512x512"]));
    expect(manifest.icons.some((icon) => icon.purpose === "maskable")).toBe(true);
  });

  it("opens on Today, and its Log food shortcut opens Add", () => {
    expect(manifest.start_url).toBe(tabPath("today"));
    expect(manifest.shortcuts).toHaveLength(1);
    expect(manifest.shortcuts[0]!.name).toBe("Log food");
    expect(manifest.shortcuts[0]!.url).toBe(tabPath("add"));
  });

  it("opens on the splash's Sea glass, and the app's status bar is Rhythm's ground", () => {
    // The phone's own launch screen matches the splash index.html draws next (ADR 0024).
    expect(manifest.background_color).toBe("#14B8A6");
    expect(manifest.theme_color).toBe("#F4F4F2");
  });

  it("names only PNG icons that exist at the size they claim", () => {
    const all = [...manifest.icons, ...manifest.shortcuts.flatMap((s) => s.icons)];
    for (const icon of all) {
      expect(icon.type).toBe("image/png");
      const [width, height] = icon.sizes.split("x").map(Number);
      expect(pngSize(join(publicDir, icon.src))).toEqual({ width, height });
    }
  });
});

describe("index.html", () => {
  const html = readFileSync(join(root, "index.html"), "utf8");

  it("links the manifest and the icons", () => {
    expect(html).toContain('<link rel="manifest" href="/manifest.webmanifest" />');
    expect(html).toContain('href="/icons/icon-192.png"');
    expect(pngSize(join(publicDir, "icons/apple-touch-icon.png"))).toEqual({
      width: 180,
      height: 180,
    });
  });

  it("starts the status bar on the splash's Sea glass (src/app/splash.ts then sets the manifest's)", () => {
    expect(html).toContain(
      `<meta name="theme-color" content="${manifest.background_color}" />`,
    );
    expect(readFileSync(join(root, "src/app/splash.ts"), "utf8")).toContain(
      `const APP_THEME = "${manifest.theme_color}";`,
    );
  });
});
