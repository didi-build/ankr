// The app's entry: index.html loads it at every path (Cloudflare serves index.html for any page
// navigation that matches no file, wrangler.jsonc `not_found_handling`).

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { BrowserRouter } from "react-router-dom";
import { App } from "./App.tsx";

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <BrowserRouter>
      <App />
    </BrowserRouter>
  </StrictMode>,
);
