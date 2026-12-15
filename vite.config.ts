import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import { defineConfig, type Plugin } from "vite";

const root = fileURLToPath(new URL(".", import.meta.url));

/**
 * In the dev server, `/gallery` redirects to `/gallery/`, as Cloudflare does for the built site;
 * without it the dev server's single-page fallback would show the landing page there.
 */
function galleryTrailingSlash(): Plugin {
  return {
    name: "gallery-trailing-slash",
    configureServer(server) {
      server.middlewares.use((request, response, next) => {
        const url = request.url ?? "";
        if (url === "/gallery" || url.startsWith("/gallery?")) {
          response.statusCode = 307;
          response.setHeader("location", `/gallery/${url.slice("/gallery".length)}`);
          response.end();
          return;
        }
        next();
      });
    },
  };
}

// The pages built into the site that wrangler.jsonc serves (Foreman's ADR 0118 appendix E item 3):
// the app at `/` (index.html, src/app/main.tsx; Cloudflare serves it for every page navigation that
// matches no file, so `/add`, `/days` and `/signin/` load it too) and the component gallery at
// `/gallery` (gallery/index.html). The backend at `/api` is the Worker (src/worker/index.ts).
export default defineConfig({
  plugins: [react(), galleryTrailingSlash()],
  build: {
    outDir: "dist/site",
    emptyOutDir: true,
    rollupOptions: {
      input: {
        index: resolve(root, "index.html"),
        gallery: resolve(root, "gallery/index.html"),
        // The service worker (src/app/sw.ts) must sit at the site's root, under a fixed name, to
        // control every page; it is never long-cached, so a new version is picked up.
        sw: resolve(root, "src/app/sw.ts"),
      },
      output: {
        entryFileNames: (chunk) =>
          chunk.name === "sw" ? "sw.js" : "assets/[name]-[hash].js",
      },
    },
  },
  server: {
    port: 5173,
    strictPort: true,
  },
});
