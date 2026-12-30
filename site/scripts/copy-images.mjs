// SPDX-License-Identifier: GPL-3.0-or-later
//
// Copies the tutorial screenshots into the site's public directory. They live
// under docs/tutorials/images so that the Markdown reads correctly on GitHub
// as well as here, and a copy is cheaper than teaching the bundler to follow
// paths out of its own root.
import { cp, rm, mkdir } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const from = resolve(here, "../../docs/tutorials/images");
const to = resolve(here, "../public/images");

await rm(to, { recursive: true, force: true });
await mkdir(dirname(to), { recursive: true });
await cp(from, to, { recursive: true });
console.log(`copied screenshots from ${from}`);
