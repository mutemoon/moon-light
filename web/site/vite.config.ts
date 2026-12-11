import tailwindcss from "@tailwindcss/vite";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

export default defineConfig({
  base: process.env["SITE_BASE"] ?? "/",
  plugins: [react(), tailwindcss()],
  server: { port: 5391, strictPort: true, proxy: { "/v1": { target: "http://127.0.0.1:8790", ws: true } } },
});
