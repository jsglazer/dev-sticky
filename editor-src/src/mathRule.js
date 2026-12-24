// The inline-math `$` rule (decision D3). Pure: no DOM, no CodeMirror. Documented in README.md.
//
// - An opening `$` must be followed by a non-space character and must not be followed by a digit.
// - A closing `$` must be preceded by a non-space character and must not be followed by a digit.
// - `\$` is a literal dollar (never opens or closes).
// - `$$` is always literal: there is no display math.
// - A span may run over several lines of one paragraph. A blank line ends it.
// - An unclosed `$` is literal.

const DOLLAR = 36; // $
const BACKSLASH = 92; // \
const NEWLINE = 10; // \n

function isSpace(code) {
  return code === 32 || code === 9 || code === NEWLINE || code === 13 || Number.isNaN(code);
}

function isDigit(code) {
  return code >= 48 && code <= 57;
}

/** True when the character at `pos` is escaped by an odd run of backslashes before it. */
function isEscaped(text, pos, lowerBound = 0) {
  let count = 0;
  for (let i = pos - 1; i >= lowerBound && text.charCodeAt(i) === BACKSLASH; i--) count++;
  return count % 2 === 1;
}

/** True when the line that starts at `pos` holds only spaces and tabs, or the text ends there. */
function isBlankLine(text, pos) {
  let i = pos;
  while (text.charCodeAt(i) === 32 || text.charCodeAt(i) === 9 || text.charCodeAt(i) === 13) i++;
  return i >= text.length || text.charCodeAt(i) === NEWLINE;
}

/**
 * If a math span opens at `pos` (which must hold a `$`), returns the index just past its closing
 * `$`; otherwise -1. `lowerBound` is where escape look-behind stops (the start of the inline text).
 * Callers skip a `$$` pair as a unit before calling this, so `pos` is never its second `$`.
 */
export function matchInlineMath(text, pos, lowerBound = 0) {
  if (text.charCodeAt(pos) !== DOLLAR) return -1;
  if (isEscaped(text, pos, lowerBound)) return -1;
  const next = text.charCodeAt(pos + 1);
  if (next === DOLLAR) return -1; // `$$` is literal
  if (isSpace(next) || isDigit(next)) return -1;
  for (let i = pos + 1; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code === NEWLINE && isBlankLine(text, i + 1)) return -1; // no span crosses a blank line
    if (code === BACKSLASH) {
      // skip the escaped character (`\$` inside math is TeX's own literal dollar), but not a line break
      if (text.charCodeAt(i + 1) !== NEWLINE) i++;
      continue;
    }
    if (code !== DOLLAR) continue;
    const before = text.charCodeAt(i - 1);
    const after = text.charCodeAt(i + 1);
    if (i === pos + 1) return -1; // empty span (only reachable via `$$`, guarded above)
    if (isSpace(before)) continue; // not a valid closer; keep looking
    if (isDigit(after)) continue;
    return i + 1;
  }
  return -1; // unclosed: literal
}

/** Every math span in `text`, as `{from, to, tex}` (from/to include the dollars). */
export function findInlineMath(text) {
  const spans = [];
  let pos = 0;
  while (pos < text.length) {
    const code = text.charCodeAt(pos);
    if (code === BACKSLASH) {
      pos += 2;
      continue;
    }
    if (code !== DOLLAR) {
      pos++;
      continue;
    }
    if (text.charCodeAt(pos + 1) === DOLLAR) {
      pos += 2; // `$$` literal
      continue;
    }
    const end = matchInlineMath(text, pos);
    if (end < 0) {
      pos++;
      continue;
    }
    spans.push({ from: pos, to: end, tex: text.slice(pos + 1, end - 1) });
    pos = end;
  }
  return spans;
}

/** A @lezer/markdown extension that parses the rule above into `InlineMath` nodes. */
export const InlineMath = {
  defineNodes: [
    { name: "InlineMath" },
    { name: "InlineMathMark" },
    { name: "LiteralDollars" },
  ],
  parseInline: [
    {
      name: "InlineMath",
      before: "Escape",
      parse(cx, next, pos) {
        if (next !== DOLLAR) return -1;
        const rel = pos - cx.offset;
        if (cx.text.charCodeAt(rel + 1) === DOLLAR) {
          // `$$` is literal: consume both so the second `$` can never open a span
          return cx.addElement(cx.elt("LiteralDollars", pos, pos + 2));
        }
        const end = matchInlineMath(cx.text, rel, 0);
        if (end < 0) return -1;
        const to = cx.offset + end;
        return cx.addElement(
          cx.elt("InlineMath", pos, to, [cx.elt("InlineMathMark", pos, pos + 1), cx.elt("InlineMathMark", to - 1, to)]),
        );
      },
    },
  ],
};
