// Entry point bundled into Resources/Editor/editor.bundle.js. Wires CodeMirror to the native shell
// through `window.webkit.messageHandlers.sticky` (JS -> Swift) and `window.stickyEditor` (Swift -> JS).
//
// Swift owns the text (decision D5): every change is posted within ~150 ms and on blur, and a remote
// edit from Swift is applied as a minimal change that keeps the selection, only when the editor still
// holds the text Swift computed it against.
import { EditorState, Compartment, Transaction } from "@codemirror/state";
import { EditorView, keymap, drawSelection, highlightActiveLine } from "@codemirror/view";
import { defaultKeymap, history, historyKeymap, indentWithTab } from "@codemirror/commands";
import { syntaxHighlighting } from "@codemirror/language";
import { classHighlighter } from "@lezer/highlight";
import { commonmarkLanguage, markdown, markdownKeymap } from "@codemirror/lang-markdown";
import { codeLanguage } from "./languages.js";
import { stickyExtensions } from "./syntax.js";
import { livePreview, inheritFontTheme, reportError } from "./livePreview.js";
import { createChangeReporter, canApplyRemote } from "./reporter.js";

window.addEventListener("error", (event) => reportError("page", event.error || event.message));
window.addEventListener("unhandledrejection", (event) => reportError("promise", event.reason));

function post(message) {
  const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.sticky;
  if (handler) handler.postMessage(message);
}

const reporter = createChangeReporter({
  delay: 150,
  post: (text) => post({ type: "change", text }),
  setTimer: (fn, ms) => setTimeout(fn, ms),
  clearTimer: (id) => clearTimeout(id),
});

const editable = new Compartment();
let applyingRemote = false;

const view = new EditorView({
  parent: document.getElementById("editor"),
  state: EditorState.create({
    doc: "",
    extensions: [
      history(),
      drawSelection(),
      highlightActiveLine(),
      EditorView.lineWrapping,
      markdown({ base: commonmarkLanguage, extensions: stickyExtensions, codeLanguages: codeLanguage, completeHTMLTags: false }),
      syntaxHighlighting(classHighlighter),
      keymap.of([...markdownKeymap, ...defaultKeymap, ...historyKeymap, indentWithTab]),
      livePreview,
      inheritFontTheme,
      editable.of(EditorView.editable.of(true)),
      EditorView.contentAttributes.of({ spellcheck: "true", autocorrect: "on", autocapitalize: "sentences" }),
      EditorView.updateListener.of((update) => {
        if (update.docChanged && !applyingRemote) reporter.changed(update.state.doc.toString());
        if (update.focusChanged && !update.view.hasFocus) reporter.blur();
      }),
    ],
  }),
});

function replaceStyle(id, css) {
  let el = document.getElementById(id);
  if (!el) {
    el = document.createElement("style");
    el.id = id;
    document.head.appendChild(el);
  }
  // textContent, never innerHTML: the sheet is CSS text and cannot add elements
  el.textContent = css;
}

window.stickyEditor = {
  /** Replace the whole document (opening a note). Not undoable. */
  load({ text, editable: canEdit = true }) {
    applyingRemote = true;
    view.dispatch({
      changes: { from: 0, to: view.state.doc.length, insert: text },
      selection: { anchor: 0 },
      annotations: Transaction.addToHistory.of(false),
    });
    applyingRemote = false;
    view.dispatch({ effects: editable.reconfigure(EditorView.editable.of(canEdit)) });
    return true;
  },
  /** Apply a remote change computed by Swift against `baseText`. */
  applyRemote(edit) {
    const current = view.state.doc.toString();
    if (!canApplyRemote(current, edit)) {
      reporter.flush();
      post({ type: "change", text: current });
      post({ type: "remoteRejected" });
      return false;
    }
    applyingRemote = true;
    // the selection maps through the change, so the caret stays where the user left it
    view.dispatch({
      changes: { from: edit.from, to: edit.to, insert: edit.insert },
      userEvent: "remote",
      annotations: Transaction.addToHistory.of(false),
    });
    applyingRemote = false;
    return true;
  },
  /** Each sheet goes in its own <style>, so one broken sheet cannot stop another (decision D10). */
  setStyles({ sheets }) {
    for (const sheet of sheets) replaceStyle(`sticky-style-${sheet.id}`, sheet.css);
    return true;
  },
  setNoteColor({ color }) {
    document.documentElement.setAttribute("data-note-color", color);
    return true;
  },
  /** Post any unsent text now (used on blur by the shell; saves never wait on this). */
  flush() {
    reporter.flush();
    return true;
  },
  focus() {
    view.focus();
    return true;
  },
};

post({ type: "ready" });
