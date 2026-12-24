import { test } from "node:test";
import assert from "node:assert/strict";
import { findInlineMath } from "../src/mathRule.js";
import { stickyParser } from "../src/syntax.js";

const texts = (s) => findInlineMath(s).map((m) => m.tex);

function parsedMath(doc) {
  const out = [];
  stickyParser.parse(doc).iterate({
    enter(n) {
      if (n.name === "InlineMath") out.push(doc.slice(n.from + 1, n.to - 1));
    },
  });
  return out;
}

const cases = [
  ["simple span", "a $x^2$ b", ["x^2"]],
  ["prices are not math", "It cost $5 and $10 today", []],
  ["price after a closed span", "$a$ costs $5", ["a"]],
  ["closing $ followed by a digit is not a closer", "$x$5 more$", ["x$5 more"]],
  ["escaped dollar is literal", "pay \\$5 or \\$x\\$", []],
  ["escaped dollar inside a span", "$a\\$b$", ["a\\$b"]],
  ["adjacent spans", "$a$$b$", ["a", "b"]],
  ["$$ is literal", "$$x$$", []],
  ["$$ in prose", "cost $$ here", []],
  ["unclosed $ is literal", "an $unclosed span", []],
  ["opening $ followed by a space", "$ x$", []],
  ["closing $ preceded by a space", "$x $", []],
  ["closing $ preceded by a space, later closer valid", "$x $y$", ["x $y"]],
  ["span can cross a line break", "$a\nb$", ["a\nb"]],
  ["span can cross a line break after a row break", "$a \\\\\nb$", ["a \\\\\nb"]],
  ["span cannot cross a blank line", "$a\n\nb$", []],
  ["span cannot cross a line of spaces", "$a\n  \nb$", []],
  ["closing dollar cannot start a line", "$PATH and\n$HOME", []],
  ["amounts on two lines stay text", "$5 today\nand $10 later", []],
  ["two spans on one line", "$a$ and $b$", ["a", "b"]],
];

for (const [name, input, expected] of cases) {
  test(`tokenizer: ${name}`, () => {
    assert.deepEqual(texts(input), expected);
  });
  test(`lezer grammar agrees: ${name}`, () => {
    assert.deepEqual(parsedMath(input), expected);
  });
}

test("a long inline formula is one span", () => {
  const tex = Array.from({ length: 60 }, (_, i) => `x_{${i}}`).join(" + ") + " = \\sum_{i=0}^{59} x_i";
  const spans = findInlineMath(`Total: $${tex}$ done`);
  assert.equal(spans.length, 1);
  assert.equal(spans[0].tex, tex);
});

test("math inside inline code is not parsed", () => {
  assert.deepEqual(parsedMath("`$x$` and $y$"), ["y"]);
});

test("offsets include both dollars", () => {
  assert.deepEqual(findInlineMath("ab $c$"), [{ from: 3, to: 6, tex: "c" }]);
});
