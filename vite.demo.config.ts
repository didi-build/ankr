// The prototype build (demo/): the real app on in-memory data, for a shareable artifact page.
// `npm run build:prototype` writes dist/demo/index.html: one self-contained file (docs/prototype.md).
import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import { defineConfig, type Plugin } from "vite";

/**
 * Puts the built script and styles inside index.html, so the prototype is one file. The artifact
 * page then opens with one request instead of seven, which is what made it slow to appear.
 */
function inlineIntoHtml(): Plugin {
  return {
    name: "ankr-demo-inline",
    apply: "build",
    enforce: "post",
    generateBundle(_options, bundle) {
      const html = Object.values(bundle).find((f) => f.fileName === "index.html");
      if (!html || html.type !== "asset") return;
      let page = String(html.source);
      for (const [name, file] of Object.entries(bundle)) {
        if (file.type === "chunk" && file.isEntry) {
          page = page.replace(
            new RegExp(
              `<script type="module" crossorigin src="[^"]*${name}"></script>`,
            ),
            () =>
              `<script type="module">${file.code.replace(/<\/script/g, "<\\/script")}</script>`,
          );
          delete bundle[name];
        } else if (file.type === "asset" && name.endsWith(".css")) {
          page = page.replace(
            new RegExp(`<link rel="stylesheet" crossorigin href="[^"]*${name}">`),
            () => `<style>${String(file.source)}</style>`,
          );
          delete bundle[name];
        }
      }
      html.source = page;
    },
  };
}

const root = fileURLToPath(new URL("./demo", import.meta.url));

export default defineConfig({
  root,
  base: "./",
  plugins: [react(), inlineIntoHtml()],
  build: {
    // Fonts go into the styles as data, so nothing is fetched after the page itself.
    assetsInlineLimit: 100_000,
    outDir: fileURLToPath(new URL("./dist/demo", import.meta.url)),
    emptyOutDir: true,
  },
});
