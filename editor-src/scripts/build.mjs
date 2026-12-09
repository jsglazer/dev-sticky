// Builds the editor bundle and copies KaTeX's stylesheet and fonts into the app's resources.
// Run with `npm run build` after `npm ci`; the output is committed, and Xcode never runs npm.
import { build } from "esbuild";
import { cpSync, mkdirSync, readdirSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const out = join(root, "..", "Sources", "StickyApp", "Resources", "Editor");

mkdirSync(out, { recursive: true });

await build({
  entryPoints: [join(root, "src", "editor.js")],
  bundle: true,
  minify: true,
  format: "iife",
  target: "safari17",
  legalComments: "none",
  outfile: join(out, "editor.bundle.js"),
  logLevel: "info",
});

// KaTeX: stylesheet plus the woff2 fonts it names (`fonts/…`, relative to the stylesheet)
const katexDist = join(root, "node_modules", "katex", "dist");
const katexOut = join(out, "katex");
rmSync(katexOut, { recursive: true, force: true });
mkdirSync(join(katexOut, "fonts"), { recursive: true });
cpSync(join(katexDist, "katex.min.css"), join(katexOut, "katex.min.css"));
for (const font of readdirSync(join(katexDist, "fonts"))) {
  if (font.endsWith(".woff2")) cpSync(join(katexDist, "fonts", font), join(katexOut, "fonts", font));
}
console.log(`wrote ${out}`);
