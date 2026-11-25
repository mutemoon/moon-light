import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { App } from "./app.tsx";
import "./palette.css";
import "./site.css";

const root = document.getElementById("root");
if (root === null) throw new Error("root");
createRoot(root).render(
  <StrictMode>
    <App />
  </StrictMode>,
);
