import { test } from "node:test";
import assert from "node:assert/strict";
import { planDecorations, toggledTaskMarker, isOpenableURL } from "../src/plan.js";
import { stickyParser } from "../src/syntax.js";

const caret = (pos) => [{ from: pos, to: pos }];
const plan = (doc, sel) => planDecorations(doc, stickyParser.parse(doc), sel);
const kinds = (items, kind) => items.filter((i) => i.kind === kind).map(({ from, to }) => [from, to]);

test("inline math renders as a widget when the caret is elsewhere", () => {
  const doc = "a $x$ b\nline two";
  const items = plan(doc, caret(doc.length));
  assert.deepEqual(items.filter((i) => i.kind === "math"), [{ kind: "math", from: 2, to: 5, tex: "x" }]);
});

test("caret inside a math span reveals its source", () => {
  const items = plan("a $x$ b", caret(3));
  assert.equal(items.some((i) => i.kind === "math"), false);
  assert.deepEqual(kinds(items, "mark"), [[2, 5]]);
});

test("caret directly before or after a math span reveals its source", () => {
  for (const pos of [2, 5]) {
    const items = plan("a $x$ b", caret(pos));
    assert.equal(items.some((i) => i.kind === "math"), false, `caret at ${pos}`);
  }
  assert.equal(plan("a $x$ b", caret(6)).some((i) => i.kind === "math"), true);
});

test("a selection overlapping a span reveals it", () => {
  const items = plan("abc $x$ def", [{ from: 0, to: 5 }]);
  assert.equal(items.some((i) => i.kind === "math"), false);
});

test("heading marks hide off the line and show on it", () => {
  const doc = "# Title\nbody";
  const off = plan(doc, caret(doc.length));
  assert.deepEqual(kinds(off, "hide"), [[0, 2]]);
  assert.deepEqual(off.filter((i) => i.kind === "line").map((i) => i.cls), ["cm-sticky-h cm-sticky-h1"]);
  const on = plan(doc, caret(4));
  assert.deepEqual(kinds(on, "hide"), []);
  assert.equal(on.some((i) => i.kind === "line"), true, "heading stays styled while its source shows");
});

test("emphasis, strong, strike and code hide their marks when untouched", () => {
  const doc = "*a* **b** ~~c~~ `d`\n";
  const items = plan(doc, caret(doc.length));
  assert.deepEqual(kinds(items, "hide"), [[0, 1], [2, 3], [4, 6], [7, 9], [10, 12], [13, 15], [16, 17], [18, 19]]);
  assert.deepEqual(items.filter((i) => i.kind === "mark").map((i) => i.cls), ["cm-sticky-em", "cm-sticky-strong", "cm-sticky-strike", "cm-sticky-code"]);
});

test("caret inside emphasis reveals only that emphasis", () => {
  const doc = "*a* *b*";
  assert.deepEqual(kinds(plan(doc, caret(1)), "hide"), [[4, 5], [6, 7]]);
});

test("a link shows its text and hides the target when untouched", () => {
  const doc = "see [site](https://example.com) now\n";
  const items = plan(doc, caret(doc.length));
  assert.deepEqual(kinds(items, "hide"), [[4, 5], [9, 31]]);
  assert.deepEqual(items.filter((i) => i.kind === "link"), [{ kind: "link", from: 5, to: 9, url: "https://example.com" }]);
  assert.deepEqual(kinds(plan(doc, caret(6)), "hide"), []);
});

test("bullets and task boxes render; ordered numbers stay text", () => {
  const doc = "- one\n- [ ] todo\n- [x] done\n1. first\n\nend";
  const items = plan(doc, caret(doc.length));
  assert.equal(items.filter((i) => i.kind === "bullet").length, 3);
  assert.deepEqual(items.filter((i) => i.kind === "checkbox").map((i) => i.checked), [false, true]);
  assert.equal(items.some((i) => i.kind === "mark" && i.cls === "cm-sticky-listmark"), true);
});

test("blockquote marks hide off the line", () => {
  const doc = "> quoted\n\nafter";
  const items = plan(doc, caret(doc.length));
  assert.deepEqual(kinds(items, "hide"), [[0, 2]]);
  assert.equal(items.some((i) => i.kind === "line" && i.cls === "cm-sticky-quote"), true);
});

test("fenced code is styled only, and math inside it is not rendered", () => {
  const doc = "```\n$x$ *y*\n```\n\nafter";
  const items = plan(doc, caret(doc.length));
  assert.equal(items.filter((i) => i.kind === "line" && i.cls === "cm-sticky-codeblock").length, 3);
  assert.equal(items.some((i) => i.kind === "math" || i.kind === "hide"), false);
});

test("tables, images and display math stay source", () => {
  const doc = "| a | b |\n|---|---|\n| $x$ | 2 |\n\n![alt](img.png)\n\n$$x$$\n\nend";
  const items = plan(doc, caret(doc.length));
  assert.equal(items.some((i) => i.kind === "math" || i.kind === "hide" || i.kind === "link"), false);
});

test("plan items are sorted by position", () => {
  const doc = "# H $a$\n- *b* [c](d) $e$\n";
  const items = plan(doc, caret(doc.length));
  for (let i = 1; i < items.length; i++) assert.ok(items[i - 1].from <= items[i].from);
});

test("task marker toggles", () => {
  assert.equal(toggledTaskMarker("[ ]"), "[x]");
  assert.equal(toggledTaskMarker("[X]"), "[ ]");
});

test("only web and mail links are openable", () => {
  assert.equal(isOpenableURL("https://a.b"), true);
  assert.equal(isOpenableURL("mailto:x@y.z"), true);
  assert.equal(isOpenableURL("javascript:alert(1)"), false);
  assert.equal(isOpenableURL("file:///etc/passwd"), false);
});
