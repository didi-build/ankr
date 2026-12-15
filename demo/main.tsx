// The prototype: the real app from src/app, with the real API on in-memory data (./fake-server.ts).
// MemoryRouter, because an artifact page cannot own the address bar. `?start=add` opens Log food,
// as the home-screen shortcut does.

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { MemoryRouter } from "react-router-dom";
import { App } from "../src/app/App.tsx";
import { startFakeServer } from "./fake-server.ts";

const start = new URLSearchParams(location.search).get("start");
void startFakeServer().then(() => {
  createRoot(document.getElementById("root")!).render(
    <StrictMode>
      <MemoryRouter initialEntries={[start === "add" ? "/add" : "/"]}>
        <App />
      </MemoryRouter>
    </StrictMode>,
  );
});
