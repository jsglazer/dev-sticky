// Raw HTML in a note must never reach the page as live HTML (decision D11). CodeMirror shows the
// document as text; the only HTML the editor builds is KaTeX output, so both are checked here.
import { test } from "node:test";
import assert from "node:assert/strict";
import { planDecorations } from "../src/plan.js";
import { stickyParser } from "../src/syntax.js";
import { renderMathToString } from "../src/mathRender.js";

const plan = (doc) => planDecorations(doc, stickyParser.parse(doc), [{ from: doc.length, to: doc.length }]);

test("raw HTML blocks and tags produce no decoration (they stay as source text)", () => {
  const doc = '<script>alert(1)</script>\n\n<img src="https://tracker.example/p.gif" onerror="x()">\n\ntext <b>bold</b> <iframe src="https://e.x"></iframe>\n';
  const items = plan(doc);
  for (const item of items) {
    assert.ok(["line", "mark", "hide"].includes(item.kind), `unexpected ${item.kind}`);
    // nothing covering an HTML tag
    const covered = doc.slice(item.from, item.to ?? item.from);
    assert.doesNotMatch(covered, /<\/?(script|img|iframe|b)\b/);
  }
});

test("Markdown images are not rendered, so no remote fetch is planned", () => {
  const items = plan("![x](https://tracker.example/p.gif)\n");
  assert.deepEqual(items, []);
});

test("KaTeX output never contains live HTML from the TeX source", () => {
  const html = renderMathToString("<script>alert(1)</script>");
  assert.doesNotMatch(html, /<script/i);
});

test("KaTeX trust is off: \\href and \\url do not produce links", () => {
  for (const tex of ["\\href{javascript:alert(1)}{x}", "\\url{https://e.x}", "\\includegraphics{https://e.x/a.png}", "\\htmlId{a}{x}"]) {
    const html = renderMathToString(tex);
    // the source survives only as inert text in the MathML annotation, never as an attribute
    assert.doesNotMatch(html, /<a\s|<img\s|href=|src=|id="a"/i, tex);
  }
});
