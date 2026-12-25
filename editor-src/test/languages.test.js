// Every language of a code block parses, colours something, and is found under its names.
import { test } from "node:test";
import assert from "node:assert/strict";
import { classHighlighter, highlightTree } from "@lezer/highlight";
import { commonmarkLanguage, markdown } from "@codemirror/lang-markdown";
import { codeLanguage } from "../src/languages.js";
import { planDecorations } from "../src/plan.js";
import { stickyExtensions } from "../src/syntax.js";

const { language } = markdown({ base: commonmarkLanguage, extensions: stickyExtensions, codeLanguages: codeLanguage });

/** Text -> classes inside the code of a fenced block. */
function colours(info, code) {
  const doc = "```" + info + "\n" + code + "\n```\n";
  const from = info.length + 4, found = {};
  highlightTree(language.parser.parse(doc), classHighlighter, (a, b, cls) => {
    if (a >= from && b <= from + code.length) found[doc.slice(a, b)] = cls;
  });
  return found;
}

const samples = {
  js: "const a = 'x' // n", jsx: "const a = <b>1</b>", ts: "let a: number = 1", tsx: "let a: number = 1", css: "a { color: #fff }", html: "<b class='x'>t</b>",
  c: "int a = 1; // n", cpp: "int a = 1;", csharp: "int a = 1;", java: "int a = 1;", kotlin: "val a = 1", diff: "+a\n-b", go: "var a = 1",
  json: '{"a": 1}', julia: "function f() 1 end", python: "def f(): return 'x' # n", r: "f <- function(x) x + 1 # n", ruby: "def f; 1; end", rust: "let a = 1;",
  sh: "echo 'x' # n", sql: "SELECT a FROM b", latex: "\\frac{1}{2} % n", stata: "regress y x // n", swift: "let a = 1", toml: "a = 1", xml: "<a b='c'/>", yaml: "a: 1 # n",
};
for (const [name, code] of Object.entries(samples)) {
  test(`${name} code is coloured`, () => assert.ok(Object.keys(colours(name, code)).length > 0));
}

test("R", () => {
  const c = colours("{r, echo=FALSE}", 'x <- c(1.5, "a") # note\nif (TRUE) NULL');
  assert.match(c["# note"], /tok-comment/);
  assert.match(c['"a"'], /tok-string/);
  assert.match(c["1.5"], /tok-number/);
  assert.match(c["if"], /tok-keyword/);
});

test("Stata", () => {
  const c = colours("stata", '* first\nregress y x1 if year > 1990, robust // note\nlocal a "text"\ndisplay `"q "in" it"\' $path `x`i\'\'\n/* one\ntwo */ gen z = log(x)\nuse http://a.b/c');
  assert.match(c["* first"], /tok-comment/);
  assert.match(c["regress"], /tok-keyword/);
  assert.match(c["1990"], /tok-number/);
  assert.match(c["// note"], /tok-comment/);
  assert.match(c['"text"'], /tok-string/);
  assert.match(c['`"q "in" it"\''], /tok-string/);
  assert.match(c["$path"], /tok-atom/);
  assert.match(c["`x`i''"], /tok-atom/);
  assert.match(c["two */"], /tok-comment/);
  assert.match(c["gen"], /tok-keyword/);
  assert.equal(Object.keys(c).some((text) => text.startsWith("//a")), false);
});

test("only a star at the start of a line is a Stata comment", () => {
  assert.equal(Object.values(colours("stata", "gen z = a * b")).some((cls) => /comment/.test(cls)), false);
});

test("an unknown or missing language stays plain, and the block says which it is", () => {
  assert.equal(codeLanguage("nothing"), null);
  assert.equal(codeLanguage(""), null);
  assert.equal(codeLanguage("constructor"), null);
  const lines = (doc) => planDecorations(doc, language.parser.parse(doc), []).filter((i) => i.kind === "line").map((i) => i.cls);
  assert.deepEqual(new Set(lines("```\nif\n```")), new Set(["cm-sticky-codeblock"]));
  assert.deepEqual(new Set(lines("```Python\n$x$ *y*\n```")), new Set(["cm-sticky-codeblock cm-sticky-highlighted"]));
});
