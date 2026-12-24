// The plan must always turn into a valid CodeMirror decoration set: an invalid one throws, and the
// editor would fall back to plain source. Builds the real set (no DOM needed) for many documents and
// caret positions.
import { test } from "node:test";
import assert from "node:assert/strict";
import { EditorState } from "@codemirror/state";
import { EditorView } from "@codemirror/view";
import { markdown, commonmarkLanguage } from "@codemirror/lang-markdown";
import { decorationsFor, livePreview } from "../src/livePreview.js";
import { planDecorations } from "../src/plan.js";
import { stickyExtensions, stickyParser } from "../src/syntax.js";

const docs = [
  "# Shopping & math\n- [ ] milk costs $5 today\n- [x] **bold** and *italic* and ~~gone~~\n- inline $\\frac{a}{b}$ and `code`\n> a quote with [a link](https://example.com)\n",
  "## Heading ##\n\n1. one\n2. *two*\n\n```\ncode $x$\n```\n\n$a$$b$ $$c$$ \\$d\n",
  "**[nested *link*](https://e.x)** $x$\n- - nested\n  - [ ] task $y$\n",
  "F\n\n$U = X^{\\alpha} \\text{ and }\nMRS = \\frac{\\alpha}{\\beta}$\n",
  "> a $x\n> + y$ b\n\n- $c\n  d$ **e**\n",
  "",
  "$",
  "#",
];

for (const doc of docs) {
  test(`valid decoration set for ${JSON.stringify(doc.slice(0, 30))}`, () => {
    const tree = stickyParser.parse(doc);
    for (let pos = 0; pos <= doc.length; pos++) {
      const selection = [{ from: pos, to: pos }];
      let set;
      assert.doesNotThrow(() => {
        set = decorationsFor(doc, tree, selection);
      }, `caret at ${pos}`);
      const planned = planDecorations(doc, tree, selection).filter((i) => !(i.kind === "hide" && i.to <= i.from)).length;
      assert.equal(set.size, planned, `caret at ${pos}`);
    }
  });
}

// CodeMirror refuses a replacement across a line break unless it comes straight from the state.
test("math over several lines is one widget from the state, and shows its source at the caret", () => {
  const doc = "F\n\n$U = X^{\\alpha} \\text{ and }\nMRS = \\frac{Y}{X}$\n";
  const from = doc.indexOf("$"), to = doc.lastIndexOf("$") + 1;
  let state = EditorState.create({ doc, extensions: [markdown({ base: commonmarkLanguage, extensions: stickyExtensions }), livePreview] });
  const replaced = () => {
    const found = [];
    for (const source of state.facet(EditorView.decorations)) {
      assert.notEqual(typeof source, "function");
      source.between(0, state.doc.length, (a, b, deco) => { if (deco.spec.widget) found.push([a, b]); });
    }
    return found;
  };
  assert.deepEqual(replaced(), [[from, to]]);
  state = state.update({ selection: { anchor: from + 3 } }).state;
  assert.deepEqual(replaced(), []);
  state = state.update({ selection: { anchor: doc.length } }).state;
  assert.deepEqual(replaced(), [[from, to]]);
  state = state.update({ changes: { from: 0, insert: "ab" } }).state;
  assert.deepEqual(replaced(), [[from + 2, to + 2]]);
});

test("math in a quote leaves out the quote marks of its later lines", () => {
  const doc = "> a $x\n> = y$ b\n";
  const math = planDecorations(doc, stickyParser.parse(doc), []).filter((i) => i.kind === "math");
  assert.equal(math.length, 1);
  assert.equal(math[0].tex.replace(/\s+/g, " "), "x = y");
});
