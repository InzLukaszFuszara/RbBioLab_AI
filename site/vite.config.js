// SPDX-License-Identifier: GPL-3.0-or-later
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// The site is served from https://<owner>.github.io/RbBioLab_AI/ by the Pages
// workflow, so every asset path has to carry that prefix. BASE_PATH lets a
// local preview run from the root instead.
export default defineConfig({
  base: process.env.BASE_PATH ?? "/RbBioLab_AI/",
  plugins: [react()],
  build: { outDir: "dist", emptyOutDir: true }
});
