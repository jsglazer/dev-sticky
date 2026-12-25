// Live Preview planning (decisions D1, D2). Pure: given the document text, its Markdown syntax tree
// and the selection, returns the decorations to draw as plain data. No DOM and no CodeMirror view,
// so it runs under `node --test`. `livePreview.js` turns the plan into CodeMirror decorations.
//
// Reveal rules:
// - Inline constructs (emphasis, strikethrough, inline code, links, inline math) show their source
//   when any selection range touches them, including a caret directly before or after them.
// - Line-level markers (heading `#`, blockquote `>`) show when the selection touches the line.
// - List bullets and task boxes show their source when the selection touches the marker itself.
// - Fenced code is styled; its syntax colours come from the language the fence names. Tables, HTML, images and `$$` stay source.

import { codeLanguage } from "./languages.js";

/** @typedef {{from: number, to: number}} Range */

function touches(ranges, from, to) {
  for (const r of ranges) if (r.from <= to && r.to >= from) return true;
  return false;
}

function lineStarts(doc) {
  const starts = [0];
  for (let i = 0; i < doc.length; i++) if (doc.charCodeAt(i) === 10) starts.push(i + 1);
  return starts;
}

function lineAt(starts, docLength, pos) {
  let lo = 0;
  let hi = starts.length - 1;
  while (lo < hi) {
    const mid = (lo + hi + 1) >> 1;
    if (starts[mid] <= pos) lo = mid;
    else hi = mid - 1;
  }
  const from = starts[lo];
  const to = lo + 1 < starts.length ? starts[lo + 1] - 1 : docLength;
  return { number: lo + 1, from, to };
}

/** Extends `to` past one following space or tab, so a hidden `#` or `>` takes its gap with it. */
function withTrailingSpace(doc, to) {
  const c = doc.charCodeAt(to);
  return c === 32 || c === 9 ? to + 1 : to;
}

/** The TeX of a math span, without the `>` marks of a quote that it runs through. */
function mathSource(doc, node) {
  let tex = "";
  let pos = node.from + 1;
  for (const mark of node.getChildren("QuoteMark")) {
    tex += doc.slice(pos, mark.from);
    pos = mark.to;
  }
  return tex + doc.slice(pos, node.to - 1);
}

/**
 * @param {string} doc
 * @param {import("@lezer/common").Tree} tree
 * @param {Range[]} selection
 * @returns {Array<object>} plan items sorted by `from`, then by kind order
 */
export function planDecorations(doc, tree, selection) {
  const items = [];
  const starts = lineStarts(doc);
  const line = (pos) => lineAt(starts, doc.length, pos);
  const lineTouched = (pos) => {
    const l = line(pos);
    return touches(selection, l.from, l.to);
  };

  tree.iterate({
    enter(ref) {
      const { name, from, to } = ref;
      const node = ref.node;

      const heading = /^ATXHeading([1-6])$/.exec(name) || /^SetextHeading([12])$/.exec(name);
      if (heading) {
        const level = Number(heading[1]);
        for (let pos = from; pos <= to; ) {
          const l = line(pos);
          items.push({ kind: "line", from: l.from, cls: `cm-sticky-h cm-sticky-h${level}` });
          pos = l.to + 1;
        }
        if (name.startsWith("ATX") && !lineTouched(from)) {
          node.getChildren("HeaderMark").forEach((mark, index) => {
            // the opening run takes its space; a closing `##` run takes the space before it
            if (index === 0) {
              items.push({ kind: "hide", from: mark.from, to: withTrailingSpace(doc, mark.to) });
            } else {
              let start = mark.from;
              while (start > from && (doc.charCodeAt(start - 1) === 32 || doc.charCodeAt(start - 1) === 9)) start--;
              items.push({ kind: "hide", from: start, to: mark.to });
            }
          });
        }
        return;
      }

      switch (name) {
        case "Emphasis":
        case "StrongEmphasis":
        case "Strikethrough": {
          const cls = name === "Emphasis" ? "cm-sticky-em" : name === "StrongEmphasis" ? "cm-sticky-strong" : "cm-sticky-strike";
          items.push({ kind: "mark", from, to, cls });
          if (!touches(selection, from, to)) {
            const markName = name === "Strikethrough" ? "StrikethroughMark" : "EmphasisMark";
            for (const mark of node.getChildren(markName)) items.push({ kind: "hide", from: mark.from, to: mark.to });
          }
          return;
        }
        case "InlineCode": {
          items.push({ kind: "mark", from, to, cls: "cm-sticky-code" });
          if (!touches(selection, from, to)) {
            for (const mark of node.getChildren("CodeMark")) items.push({ kind: "hide", from: mark.from, to: mark.to });
          }
          return false; // nothing renders inside code
        }
        case "Link": {
          const marks = node.getChildren("LinkMark");
          const url = node.getChild("URL");
          const href = url ? doc.slice(url.from, url.to) : null;
          const textFrom = marks[0] ? marks[0].to : from;
          const textTo = marks[1] ? marks[1].from : to;
          if (!touches(selection, from, to) && href !== null && marks.length >= 2) {
            items.push({ kind: "hide", from: marks[0].from, to: marks[0].to });
            items.push({ kind: "link", from: textFrom, to: textTo, url: href });
            items.push({ kind: "hide", from: marks[1].from, to });
          } else {
            items.push({ kind: "mark", from, to, cls: "cm-sticky-link-src" });
          }
          return;
        }
        case "URL": {
          // a bare autolink (GFM) or `<https://…>`; link URLs inside Link are handled above
          const parent = node.parent;
          if (parent && parent.name === "Link") return;
          items.push({ kind: "link", from, to, url: doc.slice(from, to) });
          return;
        }
        case "Image":
        case "HTMLTag":
        case "HTMLBlock":
        case "Table":
        case "LiteralDollars":
          return false; // shown as plain source
        case "InlineMath": {
          if (touches(selection, from, to)) {
            items.push({ kind: "mark", from, to, cls: "cm-sticky-math-src" });
          } else {
            items.push({ kind: "math", from, to, tex: mathSource(doc, node) });
          }
          return false;
        }
        case "Blockquote": {
          for (let pos = from; pos <= to; ) {
            const l = line(pos);
            items.push({ kind: "line", from: l.from, cls: "cm-sticky-quote" });
            pos = l.to + 1;
          }
          return;
        }
        case "QuoteMark": {
          if (!lineTouched(from)) items.push({ kind: "hide", from, to: withTrailingSpace(doc, to) });
          return;
        }
        case "ListMark": {
          const list = node.parent && node.parent.parent;
          const ordered = list && list.name === "OrderedList";
          if (ordered) {
            items.push({ kind: "mark", from, to, cls: "cm-sticky-listmark" });
          } else if (!touches(selection, from, to)) {
            items.push({ kind: "bullet", from, to });
          } else {
            items.push({ kind: "mark", from, to, cls: "cm-sticky-listmark" });
          }
          return;
        }
        case "TaskMarker": {
          const checked = /\[[xX]\]/.test(doc.slice(from, to));
          if (touches(selection, from, to)) {
            items.push({ kind: "mark", from, to, cls: "cm-sticky-taskmark" });
          } else {
            items.push({ kind: "checkbox", from, to, checked });
          }
          return;
        }
        case "FencedCode":
        case "CodeBlock": {
          const info = node.getChild("CodeInfo");
          const cls = info && codeLanguage(doc.slice(info.from, info.to)) ? "cm-sticky-codeblock cm-sticky-highlighted" : "cm-sticky-codeblock";
          for (let pos = from; pos <= to; ) {
            const l = line(pos);
            items.push({ kind: "line", from: l.from, cls });
            pos = l.to + 1;
          }
          return false;
        }
        default:
          return;
      }
    },
  });

  const order = { line: 0, mark: 1, link: 1, hide: 2, math: 2, bullet: 2, checkbox: 2 };
  items.sort((a, b) => a.from - b.from || order[a.kind] - order[b.kind] || (a.to ?? a.from) - (b.to ?? b.from));
  return items;
}

/** The text that replaces a task marker when its box is clicked: `[ ]` <-> `[x]`. */
export function toggledTaskMarker(markerText) {
  return /\[[xX]\]/.test(markerText) ? "[ ]" : "[x]";
}

/** Only these link targets are handed to the system browser; anything else (javascript:, file:) is ignored. */
export function isOpenableURL(url) {
  return /^(https?:|mailto:)/i.test(String(url).trim());
}
