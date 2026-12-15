// The prototype build (demo/): the real app on in-memory data, for a shareable artifact page.
// `npx vite build -c vite.demo.config.ts` writes dist/demo with relative paths.
import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

const root = fileURLToPath(new URL("./demo", import.meta.url));

export default defineConfig({
  root,
  base: "./",
  plugins: [react()],
  build: {
    outDir: fileURLToPath(new URL("./dist/demo", import.meta.url)),
    emptyOutDir: true,
  },
});
