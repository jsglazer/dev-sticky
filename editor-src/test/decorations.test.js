// The plan must always turn into a valid CodeMirror decoration set: an invalid one throws, and the
// editor would fall back to plain source. Builds the real set (no DOM needed) for many documents and
// caret positions.
import { test } from "node:test";
import assert from "node:assert/strict";
import { decorationsFor } from "../src/livePreview.js";
import { planDecorations } from "../src/plan.js";
import { stickyParser } from "../src/syntax.js";

const docs = [
  "# Shopping & math\n- [ ] milk costs $5 today\n- [x] **bold** and *italic* and ~~gone~~\n- inline $\\frac{a}{b}$ and `code`\n> a quote with [a link](https://example.com)\n",
  "## Heading ##\n\n1. one\n2. *two*\n\n```\ncode $x$\n```\n\n$a$$b$ $$c$$ \\$d\n",
  "**[nested *link*](https://e.x)** $x$\n- - nested\n  - [ ] task $y$\n",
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
