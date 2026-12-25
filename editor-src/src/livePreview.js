// The CodeMirror view side of Live Preview: turns the pure plan (plan.js) into decorations and
// widgets. Kept thin; the decisions live in plan.js, which is tested headlessly.
import { StateField } from "@codemirror/state";
import { Decoration, EditorView, WidgetType } from "@codemirror/view";
import { syntaxTree } from "@codemirror/language";
import { planDecorations, toggledTaskMarker, isOpenableURL } from "./plan.js";
import { renderMathToString } from "./mathRender.js";

class MathWidget extends WidgetType {
  constructor(tex) {
    super();
    this.tex = tex;
  }
  eq(other) {
    return other.tex === this.tex;
  }
  toDOM() {
    const span = document.createElement("span");
    span.className = "cm-sticky-math";
    // KaTeX output only (trust:false, no raw HTML from the note); see mathRender.js
    span.innerHTML = renderMathToString(this.tex);
    return span;
  }
  ignoreEvent() {
    return false; // a click places the caret, which reveals the source
  }
}

class BulletWidget extends WidgetType {
  eq() {
    return true;
  }
  toDOM() {
    const span = document.createElement("span");
    span.className = "cm-sticky-bullet";
    span.textContent = "•";
    return span;
  }
}

class CheckboxWidget extends WidgetType {
  constructor(checked) {
    super();
    this.checked = checked;
  }
  eq(other) {
    return other.checked === this.checked;
  }
  toDOM(view) {
    const box = document.createElement("input");
    box.type = "checkbox";
    box.className = "cm-sticky-task";
    box.checked = this.checked;
    box.addEventListener("mousedown", (event) => {
      event.preventDefault();
      const from = view.posAtDOM(box);
      const to = from + 3;
      const marker = view.state.doc.sliceString(from, to);
      view.dispatch({ changes: { from, to, insert: toggledTaskMarker(marker) }, userEvent: "input.toggle" });
    });
    return box;
  }
  ignoreEvent() {
    return true;
  }
}

const bullet = Decoration.replace({ widget: new BulletWidget() });
const hidden = Decoration.replace({});

function build(state) {
  const selection = state.selection.ranges.map((r) => ({ from: r.from, to: r.to }));
  return decorationsFor(state.doc.toString(), syntaxTree(state), selection);
}

/** The CodeMirror decoration set for a plan. No view needed, so it is tested in Node. */
export function decorationsFor(doc, tree, selection) {
  const items = planDecorations(doc, tree, selection);
  const ranges = [];
  const add = (from, to, deco) => ranges.push(deco.range(from, to));
  for (const item of items) {
    switch (item.kind) {
      case "line":
        add(item.from, item.from, Decoration.line({ class: item.cls }));
        break;
      case "mark":
        add(item.from, item.to, Decoration.mark({ class: item.cls }));
        break;
      case "link":
        add(item.from, item.to, Decoration.mark({ class: "cm-sticky-link", attributes: { "data-url": item.url } }));
        break;
      case "hide":
        if (item.to > item.from) add(item.from, item.to, hidden);
        break;
      case "math":
        add(item.from, item.to, Decoration.replace({ widget: new MathWidget(item.tex) }));
        break;
      case "bullet":
        add(item.from, item.to, bullet);
        break;
      case "checkbox":
        add(item.from, item.to, Decoration.replace({ widget: new CheckboxWidget(item.checked) }));
        break;
      default:
        break;
    }
  }
  // sort: line, mark and replace decorations can start at the same position
  return Decoration.set(ranges, true);
}

/** A state field, not a view plugin: CodeMirror lets only a field replace text across a line break (math over several lines). */
const previewDecorations = StateField.define({
  create: (state) => safeBuild(state, Decoration.none),
  update(decorations, transaction) {
    const { startState, state } = transaction;
    if (!transaction.docChanged && !transaction.selection && syntaxTree(startState) === syntaxTree(state)) return decorations;
    return safeBuild(state, decorations.map(transaction.changes));
  },
  provide: (field) => EditorView.decorations.from(field),
});

const openLinks = EditorView.domEventHandlers({
  mousedown(event) {
    const target = event.target instanceof Element ? event.target.closest(".cm-sticky-link") : null;
    if (!target) return false;
    const url = target.getAttribute("data-url");
    if (!url || !isOpenableURL(url)) return false;
    event.preventDefault();
    // The native navigation delegate cancels this navigation and opens the URL in the
    // default browser (decision D11); the page itself never leaves the editor.
    window.location.assign(url);
    return true;
  },
});

export const livePreview = [previewDecorations, openLinks];

/** A planning error must never blank the note: fall back to the previous decorations. */
function safeBuild(state, previous) {
  try {
    return build(state);
  } catch (error) {
    reportError("live preview", error);
    return previous;
  }
}

/** Errors go to the native log (the page has no console in the app). */
export function reportError(where, error) {
  const handler = typeof window !== "undefined" && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.sticky;
  if (handler) handler.postMessage({ type: "log", message: `${where}: ${error && error.stack ? error.stack : error}` });
}

/**
 * CodeMirror's own styles are unlayered, so they beat every cascade layer. This theme hands the
 * font, size, line height, cursor and active-line colour back to the page (body, in @layer app-base), where the DevStyle
 * profile, global CSS and per-note CSS can set them.
 */
export const inheritFontTheme = EditorView.theme({
  "&": { fontSize: "inherit", color: "inherit", backgroundColor: "transparent" },
  ".cm-scroller": { fontFamily: "inherit", lineHeight: "inherit" },
  ".cm-content": { fontFamily: "inherit" },
  ".cm-cursor, .cm-dropCursor": { borderLeftColor: "var(--ds-cursor, currentColor)" },
  ".cm-activeLine": { backgroundColor: "revert-layer" },
});
