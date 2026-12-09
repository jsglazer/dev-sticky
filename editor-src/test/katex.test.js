import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { renderMathToString } from "../src/mathRender.js";

const fixture = JSON.parse(readFileSync(new URL("./fixtures/formulas.json", import.meta.url), "utf8"));

for (const tex of fixture.valid) {
  test(`renders without error: ${tex}`, () => {
    let html;
    assert.doesNotThrow(() => {
      html = renderMathToString(tex);
    });
    assert.match(html, /class="katex"/);
    assert.doesNotMatch(html, /katex-error/);
  });
}

for (const tex of fixture.invalid) {
  test(`invalid TeX becomes a visible error span: ${tex}`, () => {
    let html;
    assert.doesNotThrow(() => {
      html = renderMathToString(tex);
    });
    // a parse error becomes a `katex-error` span; an unknown macro is drawn in the error colour
    assert.match(html, /class="katex-error"|color:var\(--ds-error|mathcolor="var\(--ds-error/);
  });
}
